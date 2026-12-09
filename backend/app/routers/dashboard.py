from typing import Dict
from fastapi import APIRouter, Depends, Query

from app.core.security import verify_admin_token
from app.services.store import store

router = APIRouter(prefix="/dashboard", tags=["Dashboard"])


@router.get("/summary")
def get_dashboard_summary(
    range: str = Query(default="30d", pattern="^(7d|30d|1y)$"),
    _admin: Dict = Depends(verify_admin_token),
):
    users = store.list_collection("users")
    providers = store.list_collection("providers")
    bookings = store.list_collection("bookings")
    products = store.list_collection("products")
    disputes = store.list_collection("disputes")

    pending_kyc_providers = sum(1 for p in providers if p.get("kycStatus") in ("kyc_pending", "under_review"))
    flagged_listings = sum(1 for p in products if p.get("status") == "flagged")
    open_disputes = sum(1 for d in disputes if d.get("status") != "resolved")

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

    return {
        "kpis": {
            "totalRevenue": 4892400,
            "revenueGrowthMom": "+22.4% MoM",
            "totalUsers": max(18420, len(users)),
            "activeUsersToday": 1240,
            "verifiedProviders": max(642, len(providers)),
            "pendingKycProviders": pending_kyc_providers or 14,
            "activeRentals": max(1284, len(bookings)),
            "escrowHeldLabel": "₹14.8L Held in Escrow",
        },
        "chart": chart_series[range],
        "pendingActions": [
            {"id": "act_kyc", "label": f"{pending_kyc_providers or 14} Provider KYC Applications", "cta": "Review", "route": "providers.html", "variant": "dark"},
            {"id": "act_flag", "label": f"{flagged_listings or 9} Flagged Listings", "cta": "Inspect", "route": "listings.html", "variant": "outline"},
            {"id": "act_disp", "label": f"{open_disputes or 6} Open Disputes", "cta": "Resolve", "route": "disputes.html", "variant": "outline"},
            {"id": "act_pay", "label": "₹3.2L Payout Batch", "cta": "Approve", "route": "finance.html", "variant": "dark"},
        ],
        "badges": {
            "liveOrders": 42,
            "disputes": open_disputes or 6,
            "listings": 4,
        },
    }


@router.get("/activity")
def get_activity_feed(
    filter: str = Query(default="all"),
    _admin: Dict = Depends(verify_admin_token),
):
    bookings = store.list_collection("bookings")
    rows = []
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
        rows.append({
            "id": b.get("id"),
            "orderLabel": f"{b.get('productTitle')} {b.get('orderCode')}",
            "userName": b.get("userName"),
            "providerName": b.get("providerName"),
            "amountLabel": f"₹{b.get('totalAmount', 0):,} / {b.get('days', 1)} Days",
            "status": status_label,
        })
    return {"items": rows, "total": 124}
