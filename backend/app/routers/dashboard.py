from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List
from fastapi import APIRouter, Depends, Query

from app.core.security import verify_admin_token
from app.services.store import IST, filter_by_month, store

router = APIRouter(prefix="/dashboard", tags=["Dashboard"])


def _parse_dt(iso_str: str) -> datetime:
    try:
        dt = datetime.fromisoformat(str(iso_str).replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt.astimezone(IST)
    except Exception:
        return datetime.now(IST)


def _booking_money(b: Dict[str, Any], commission_pct: float):
    tot = int(b.get("totalAmount", 0) or 0)
    esc = int(b.get("escrowAmount", b.get("depositAmount", 0)) or 0)
    if b.get("providerPayout") is not None:
        payout = max(0, int(b.get("providerPayout") or 0))
    elif b.get("platformCommission") is not None:
        payout = max(0, tot - esc - int(b.get("platformCommission") or 0))
    else:
        net_rent = max(0, tot - esc)
        payout = int(net_rent * (1.0 - commission_pct / 100.0))
    return tot, payout, esc


def _build_dynamic_chart(bookings: List[Dict[str, Any]], rng: str, month: str, commission_pct: float) -> Dict[str, Any]:
    """Compute grouped bar chart buckets directly from Firestore bookings in IST."""
    now = datetime.now(IST)
    if month != "all":
        labels = ["Week 1", "Week 2", "Week 3", "Week 4", "Week 5"]
        buckets = [[0, 0, 0] for _ in range(5)]
        for b in bookings:
            dt = _parse_dt(b.get("createdAt", ""))
            w = min(4, max(0, (dt.day - 1) // 7))
            tot, payout, esc = _booking_money(b, commission_pct)
            buckets[w][0] += tot
            buckets[w][1] += payout
            buckets[w][2] += esc
        # Trim empty Week 5 if month has <= 28 days or Week 5 has no entries
        if sum(buckets[4]) == 0:
            labels = labels[:4]
            buckets = buckets[:4]
        return {
            "labels": labels,
            "userRevenue": [x[0] for x in buckets],
            "providerPayouts": [x[1] for x in buckets],
            "escrowHeld": [x[2] for x in buckets],
        }

    if rng == "7d":
        days = [(now - timedelta(days=i)).date() for i in range(6, -1, -1)]
        labels = [d.strftime("%d %b") for d in days]
        buckets = {d: [0, 0, 0] for d in days}
        for b in bookings:
            d = _parse_dt(b.get("createdAt", "")).date()
            if d in buckets:
                tot, payout, esc = _booking_money(b, commission_pct)
                buckets[d][0] += tot
                buckets[d][1] += payout
                buckets[d][2] += esc
        return {
            "labels": labels,
            "userRevenue": [buckets[d][0] for d in days],
            "providerPayouts": [buckets[d][1] for d in days],
            "escrowHeld": [buckets[d][2] for d in days],
        }

    if rng == "1y":
        # Rolling last 12 months ending current IST month
        ym_list = []
        y, m = now.year, now.month
        for _ in range(12):
            ym_list.append((y, m))
            m -= 1
            if m == 0:
                m = 12
                y -= 1
        ym_list.reverse()
        labels = [datetime(yr, mo, 1).strftime("%b %y") for yr, mo in ym_list]
        buckets = {ym: [0, 0, 0] for ym in ym_list}
        for b in bookings:
            dt = _parse_dt(b.get("createdAt", ""))
            key = (dt.year, dt.month)
            if key in buckets:
                tot, payout, esc = _booking_money(b, commission_pct)
                buckets[key][0] += tot
                buckets[key][1] += payout
                buckets[key][2] += esc
        return {
            "labels": labels,
            "userRevenue": [buckets[ym][0] for ym in ym_list],
            "providerPayouts": [buckets[ym][1] for ym in ym_list],
            "escrowHeld": [buckets[ym][2] for ym in ym_list],
        }

    # Default 30d: exact last 30 calendar days ending today (IST)
    days = [(now - timedelta(days=i)).date() for i in range(29, -1, -1)]
    labels = [d.strftime("%d %b") for d in days]
    buckets = {d: [0, 0, 0] for d in days}
    for b in bookings:
        d = _parse_dt(b.get("createdAt", "")).date()
        if d in buckets:
            tot, payout, esc = _booking_money(b, commission_pct)
            buckets[d][0] += tot
            buckets[d][1] += payout
            buckets[d][2] += esc
    return {
        "labels": labels,
        "userRevenue": [buckets[d][0] for d in days],
        "providerPayouts": [buckets[d][1] for d in days],
        "escrowHeld": [buckets[d][2] for d in days],
    }


@router.get("/summary")
def get_dashboard_summary(
    range: str = Query(default="30d", pattern="^(7d|30d|1y)$"),
    month: str = Query(default="all"),
    _admin: Dict = Depends(verify_admin_token),
):
    cols = store.list_collections_parallel(["users", "providers", "bookings", "products", "disputes", "transactions", "payments", "payouts"])
    settings_doc = store.get_doc("settings", "global") or {}
    commission_pct = float(settings_doc.get("financialRules", {}).get("defaultCommission", 12))

    users = filter_by_month(cols["users"], month)
    providers = filter_by_month(cols["providers"], month)
    bookings = filter_by_month(cols["bookings"], month)
    products = filter_by_month(cols["products"], month)
    disputes = filter_by_month(cols["disputes"], month)
    txs = filter_by_month(cols["transactions"], month)
    payments = filter_by_month(cols["payments"], month)
    payouts = filter_by_month(cols["payouts"], month)

    # Compute Revenue from payments if present, else bookings
    total_revenue = sum(int(p.get("amount", p.get("totalAmount", 0)) or 0) for p in payments) if payments else sum(int(b.get("totalAmount", 0) or 0) for b in bookings)
    # Escrow Held = deposits/payments held for bookings not yet completed/cancelled/released
    escrow_held = sum(
        int(b.get("escrowAmount", 0) or 0)
        for b in bookings
        if str(b.get("stage", "")).lower() not in ("completed", "cancelled", "returned")
    )
    active_rentals = sum(1 for b in bookings if b.get("stage") in ("in_use", "out_for_delivery", "qr_verified", "overdue"))
    verified_providers = sum(1 for p in providers if p.get("status") == "live")
    pending_kyc_providers = sum(
        1 for p in providers
        if p.get("kycStatus") in ("kyc_pending", "under_review", "pending") or p.get("status") == "pending"
    )
    review_listings = sum(1 for p in products if str(p.get("status", "")).lower() in ("pending_review", "flagged"))
    open_disputes = sum(1 for d in disputes if d.get("status") != "resolved")
    payout_source = payouts if payouts else [t for t in txs if t.get("type") == "provider_payout"]
    payout_batch_items = [t for t in payout_source if str(t.get("status", "")).lower() in ("ready", "pending")]
    payout_batch_total = sum(int(t.get("netAmount", t.get("amount", 0)) or 0) for t in payout_batch_items)

    return {
        "kpis": {
            "totalRevenue": total_revenue,
            "revenueGrowthMom": "Live Firestore" if month == "all" else f"Period: {month}",
            "totalUsers": len(users),
            "activeUsersToday": sum(1 for u in users if u.get("status") == "active"),
            "verifiedProviders": verified_providers,
            "pendingKycProviders": pending_kyc_providers,
            "activeRentals": active_rentals,
            "escrowHeldLabel": f"₹{escrow_held:,} Held in Escrow",
        },
        "chart": _build_dynamic_chart(bookings, range, month, commission_pct),
        "pendingActions": [
            {
                "id": "act_kyc",
                "label": f"{pending_kyc_providers} Provider KYC {'Application' if pending_kyc_providers == 1 else 'Applications'}",
                "count": pending_kyc_providers,
                "cta": "Review" if pending_kyc_providers > 0 else "View",
                "route": "providers.html?tab=kyc_queue",
                "variant": "dark" if pending_kyc_providers > 0 else "outline",
            },
            {
                "id": "act_flag",
                "label": f"{review_listings} {'Listing' if review_listings == 1 else 'Listings'} Under Review",
                "count": review_listings,
                "cta": "Inspect" if review_listings > 0 else "View",
                "route": "listings.html?status=pending_review",
                "variant": "dark" if review_listings > 0 else "outline",
            },
            {
                "id": "act_disp",
                "label": f"{open_disputes} Open {'Dispute' if open_disputes == 1 else 'Disputes'}",
                "count": open_disputes,
                "cta": "Resolve" if open_disputes > 0 else "View",
                "route": "disputes.html?status=unresolved",
                "variant": "dark" if open_disputes > 0 else "outline",
            },
            {
                "id": "act_pay",
                "label": f"₹{payout_batch_total:,} Payout Batch" if payout_batch_total > 0 else "₹0 Payout Batch (None Pending)",
                "count": len(payout_batch_items),
                "amount": payout_batch_total,
                "cta": "Approve" if len(payout_batch_items) > 0 else "View",
                "route": "finance.html?tab=provider_payouts&openBatch=1",
                "variant": "dark" if len(payout_batch_items) > 0 else "outline",
            },
        ],
        "badges": {
            "liveOrders": len(bookings),
            "disputes": open_disputes,
            "listings": len(products),
        },
    }


@router.get("/activity")
def get_activity_feed(
    filter: str = Query(default="all"),
    search: str = Query(default=""),
    month: str = Query(default="all"),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=10, ge=1, le=50),
    _admin: Dict = Depends(verify_admin_token),
):
    bookings = filter_by_month(store.list_collection("bookings"), month)
    bookings.sort(key=lambda b: str(b.get("createdAt", "")), reverse=True)
    rows = []
    q = search.lower().strip()
    for b in bookings:
        stage = str(b.get("stage", "requested")).strip().lower()
        status_label = {
            "requested": "Requested",
            "confirmed": "Confirmed",
            "qr_verified": "Pending Handover",
            "pending_handover": "Pending Handover",
            "out_for_delivery": "Out for Delivery",
            "in_transit": "In Transit",
            "in_use": "Active",
            "return_inspection": "Return Check",
            "overdue": "Overdue",
            "completed": "Completed",
            "cancelled": "Cancelled",
        }.get(stage, stage.replace("_", " ").title() or "Active")

        if filter == "active" and stage not in ("in_use", "out_for_delivery", "in_transit", "overdue"):
            continue
        if filter == "pending" and stage not in ("requested", "confirmed", "qr_verified", "pending_handover"):
            continue
        if filter == "completed" and stage not in ("completed", "return_inspection"):
            continue
        if q and not (
            q in str(b.get("orderCode", "")).lower()
            or q in str(b.get("productTitle", "")).lower()
            or q in str(b.get("userName", "")).lower()
            or q in str(b.get("providerName", "")).lower()
        ):
            continue
        rows.append({
            "id": b.get("id"),
            "orderCode": b.get("orderCode") or b.get("id"),
            "productTitle": b.get("productTitle") or "Rental Order",
            "orderLabel": f"{b.get('productTitle') or 'Rental Order'} {b.get('orderCode') or b.get('id')}",
            "userName": b.get("userName") or "Customer",
            "providerName": b.get("providerName") or "Provider",
            "amountLabel": f"₹{int(b.get('totalAmount', 0) or 0):,} / {b.get('days', 1)} Days",
            "status": status_label,
            "stage": stage,
            "createdAt": b.get("createdAt", ""),
        })
    total = len(rows)
    start = (page - 1) * limit
    return {"items": rows[start : start + limit], "total": total, "page": page, "limit": limit}
