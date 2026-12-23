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


def _build_dynamic_chart(bookings: List[Dict[str, Any]], rng: str, month: str, commission_pct: float) -> Dict[str, Any]:
    """Compute chart bars/lines directly from Firestore bookings in IST."""
    now = datetime.now(IST)
    if month != "all":
        labels = ["Week 1", "Week 2", "Week 3", "Week 4"]
        buckets = [[0, 0, 0] for _ in range(4)]
        for b in bookings:
            dt = _parse_dt(b.get("createdAt", ""))
            w = min(3, max(0, (dt.day - 1) // 7))
            tot = int(b.get("totalAmount", 0))
            esc = int(b.get("escrowAmount", 0))
            buckets[w][0] += tot
            buckets[w][1] += int(tot * (1.0 - commission_pct / 100.0))
            buckets[w][2] += esc
        return {
            "labels": labels,
            "userRevenue": [x[0] for x in buckets],
            "providerPayouts": [x[1] for x in buckets],
            "escrowHeld": [x[2] for x in buckets],
        }

    if rng == "7d":
        days = [(now - timedelta(days=i)).date() for i in range(6, -1, -1)]
        labels = [d.strftime("%a") for d in days]
        buckets = {d: [0, 0, 0] for d in days}
        for b in bookings:
            d = _parse_dt(b.get("createdAt", "")).date()
            if d in buckets:
                tot = int(b.get("totalAmount", 0))
                esc = int(b.get("escrowAmount", 0))
                buckets[d][0] += tot
                buckets[d][1] += int(tot * (1.0 - commission_pct / 100.0))
                buckets[d][2] += esc
        return {
            "labels": labels,
            "userRevenue": [buckets[d][0] for d in days],
            "providerPayouts": [buckets[d][1] for d in days],
            "escrowHeld": [buckets[d][2] for d in days],
        }

    if rng == "1y":
        labels = ["Q1", "Q2", "Q3", "Q4"]
        buckets = [[0, 0, 0] for _ in range(4)]
        for b in bookings:
            dt = _parse_dt(b.get("createdAt", ""))
            q = (dt.month - 1) // 3
            tot = int(b.get("totalAmount", 0))
            esc = int(b.get("escrowAmount", 0))
            buckets[q][0] += tot
            buckets[q][1] += int(tot * (1.0 - commission_pct / 100.0))
            buckets[q][2] += esc
        return {
            "labels": labels,
            "userRevenue": [x[0] for x in buckets],
            "providerPayouts": [x[1] for x in buckets],
            "escrowHeld": [x[2] for x in buckets],
        }

    # Default 30d / 12-month view
    month_names = ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
    buckets = [[0, 0, 0] for _ in range(12)]
    for b in bookings:
        dt = _parse_dt(b.get("createdAt", ""))
        m_idx = dt.month - 1
        tot = int(b.get("totalAmount", 0))
        esc = int(b.get("escrowAmount", 0))
        buckets[m_idx][0] += tot
        buckets[m_idx][1] += int(tot * (1.0 - commission_pct / 100.0))
        buckets[m_idx][2] += esc
    return {
        "labels": month_names,
        "userRevenue": [x[0] for x in buckets],
        "providerPayouts": [x[1] for x in buckets],
        "escrowHeld": [x[2] for x in buckets],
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
    pending_kyc_providers = sum(1 for p in providers if p.get("kycStatus") in ("kyc_pending", "under_review", "pending"))
    review_listings = sum(1 for p in products if p.get("status") in ("pending_review", "flagged"))
    open_disputes = sum(1 for d in disputes if d.get("status") != "resolved")
    payout_source = payouts if payouts else [t for t in txs if t.get("type") == "provider_payout"]
    payout_batch_total = sum(int(t.get("netAmount", t.get("amount", 0)) or 0) for t in payout_source if t.get("status") in ("ready", "pending"))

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
            {"id": "act_kyc", "label": f"{pending_kyc_providers} Provider KYC Applications", "cta": "Review", "route": "providers.html", "variant": "dark"},
            {"id": "act_flag", "label": f"{review_listings} Listings Under Review", "cta": "Inspect", "route": "listings.html", "variant": "outline"},
            {"id": "act_disp", "label": f"{open_disputes} Open Disputes", "cta": "Resolve", "route": "disputes.html", "variant": "outline"},
            {"id": "act_pay", "label": f"₹{payout_batch_total:,} Payout Batch", "cta": "Approve", "route": "finance.html", "variant": "dark"},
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
