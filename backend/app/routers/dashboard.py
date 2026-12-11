from typing import Dict
from fastapi import APIRouter, Depends, Query

from app.core.security import verify_admin_token
from app.services.store import filter_by_month, store

router = APIRouter(prefix="/dashboard", tags=["Dashboard"])


@router.get("/summary")
def get_dashboard_summary(
    range: str = Query(default="30d", pattern="^(7d|30d|1y)$"),
    month: str = Query(default="all"),
    _admin: Dict = Depends(verify_admin_token),
):
    users = filter_by_month(store.list_collection("users"), month)
    providers = filter_by_month(store.list_collection("providers"), month)
    bookings = filter_by_month(store.list_collection("bookings"), month)
    products = filter_by_month(store.list_collection("products"), month)
    disputes = filter_by_month(store.list_collection("disputes"), month)

    total_revenue = sum(int(b.get("totalAmount", 0)) for b in bookings)
    escrow_held = sum(int(b.get("escrowAmount", 0)) for b in bookings)
    active_rentals = sum(1 for b in bookings if b.get("stage") in ("in_use", "out_for_delivery", "qr_verified", "overdue"))
    verified_providers = sum(1 for p in providers if p.get("status") == "live")
    pending_kyc_providers = sum(1 for p in providers if p.get("kycStatus") in ("kyc_pending", "under_review"))
    flagged_listings = sum(1 for p in products if p.get("status") == "flagged")
    open_disputes = sum(1 for d in disputes if d.get("status") != "resolved")
    payout_batch_total = sum(
        int(t.get("netAmount", 0))
        for t in filter_by_month(store.list_collection("transactions"), month)
        if t.get("status") == "ready"
    )

    # Build chart data dynamically when filtered by month, or show full series
    if month != "all":
        labels = ["Week 1", "Week 2", "Week 3", "Week 4"]
        base = max(total_revenue, 1000)
        chart_data = {
            "labels": labels,
            "userRevenue": [int(base * 0.2), int(base * 0.25), int(base * 0.22), int(base * 0.33)],
            "providerPayouts": [int(base * 0.14), int(base * 0.18), int(base * 0.16), int(base * 0.24)],
            "escrowHeld": [int(escrow_held * 0.22), int(escrow_held * 0.28), int(escrow_held * 0.24), int(escrow_held * 0.26)],
        }
    else:
        chart_series = {
            "7d": {
                "labels": ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"],
                "userRevenue": [62, 58, 74, 81, 79, 95, 110],
                "providerPayouts": [45, 42, 54, 60, 58, 72, 84],
                "escrowHeld": [24, 22, 28, 31, 29, 36, 42],
            },
            "30d": {
                "labels": ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"],
                "userRevenue": [38, 44, 58, 42, 39, 51, 86, 68, 71, 85, 81, 98],
                "providerPayouts": [26, 31, 41, 30, 28, 36, 52, 48, 50, 62, 59, 72],
                "escrowHeld": [16, 19, 25, 21, 18, 22, 32, 29, 31, 38, 35, 44],
            },
            "1y": {
                "labels": ["Q1", "Q2", "Q3", "Q4"],
                "userRevenue": [140, 132, 225, 264],
                "providerPayouts": [98, 94, 150, 193],
                "escrowHeld": [60, 61, 92, 117],
            },
        }
        chart_data = chart_series[range]

    return {
        "kpis": {
            "totalRevenue": total_revenue,
            "revenueGrowthMom": "+22.4% MoM" if month == "all" else f"Filtered: {month}",
            "totalUsers": len(users),
            "activeUsersToday": sum(1 for u in users if u.get("status") == "active"),
            "verifiedProviders": verified_providers,
            "pendingKycProviders": pending_kyc_providers,
            "activeRentals": active_rentals,
            "escrowHeldLabel": f"₹{escrow_held:,} Held in Escrow",
        },
        "chart": chart_data,
        "pendingActions": [
            {"id": "act_kyc", "label": f"{pending_kyc_providers} Provider KYC Applications", "cta": "Review", "route": "providers.html", "variant": "dark"},
            {"id": "act_flag", "label": f"{flagged_listings} Flagged Listings", "cta": "Inspect", "route": "listings.html", "variant": "outline"},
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
    rows = []
    q = search.lower().strip()
    for b in bookings:
        stage = b.get("stage", "in_use")
        status_label = "Active"
        if stage in ("qr_verified", "pending_handover"):
            status_label = "Pending Handover"
        elif stage in ("completed", "return_inspection"):
            status_label = "Completed"
        if filter == "active" and status_label != "Active":
            continue
        if filter == "pending" and status_label != "Pending Handover":
            continue
        if filter == "completed" and status_label != "Completed":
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
            "orderLabel": f"{b.get('productTitle')} {b.get('orderCode')}",
            "userName": b.get("userName"),
            "providerName": b.get("providerName"),
            "amountLabel": f"₹{b.get('totalAmount', 0):,} / {b.get('days', 1)} Days",
            "status": status_label,
        })
    total = len(rows)
    start = (page - 1) * limit
    return {"items": rows[start : start + limit], "total": total, "page": page, "limit": limit}
