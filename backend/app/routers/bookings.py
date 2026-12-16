from typing import Dict
from fastapi import APIRouter, Depends, HTTPException, Query

from app.core.security import require_roles, verify_admin_token
from app.models.schemas import BookingOverrideRequest, BookingStageUpdate
from app.services.store import filter_by_month, paginate_items, store

router = APIRouter(prefix="/bookings", tags=["Live Orders"])


@router.get("")
def list_bookings(
    tab: str = Query(default="all"),
    search: str = Query(default=""),
    month: str = Query(default="all"),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=10, ge=1, le=50),
    _admin: Dict = Depends(verify_admin_token),
):
    all_bookings = filter_by_month(store.list_collection("bookings"), month)
    items = list(all_bookings)
    if tab == "pending_handover":
        items = [b for b in items if b.get("stage") in ("pending_handover", "qr_verified")]
    elif tab == "in_transit":
        items = [b for b in items if b.get("stage") in ("in_transit", "out_for_delivery")]
    elif tab == "in_use":
        items = [b for b in items if b.get("stage") == "in_use"]
    elif tab == "return_check":
        items = [b for b in items if b.get("stage") == "return_inspection"]
    elif tab == "overdue":
        items = [b for b in items if b.get("stage") == "overdue"]

    if search:
        q = search.lower()
        items = [
            b for b in items
            if q in b.get("orderCode", "").lower()
            or q in b.get("userName", "").lower()
            or q in b.get("providerName", "").lower()
            or q in b.get("courierName", "").lower()
            or q in b.get("productTitle", "").lower()
        ]

    paged = paginate_items(items, page=page, limit=limit)
    return {
        **paged,
        "kpis": {
            "activeRentals": sum(1 for b in all_bookings if b.get("stage") in ("in_use", "out_for_delivery", "qr_verified", "overdue")),
            "outForDelivery": sum(1 for b in all_bookings if b.get("stage") in ("out_for_delivery", "in_transit")),
            "returnInspections": sum(1 for b in all_bookings if b.get("stage") == "return_inspection"),
            "overdueAlerts": sum(1 for b in all_bookings if b.get("stage") == "overdue"),
        },
    }


@router.patch("/{booking_id}/stage")
def update_booking_stage(
    booking_id: str,
    payload: BookingStageUpdate,
    _admin: Dict = Depends(require_roles(["support_lead", "finance_ops"])),
):
    booking = store.get_doc("bookings", booking_id)
    if not booking:
        raise HTTPException(status_code=404, detail="Booking not found")
    timeline = list(booking.get("timeline", []))
    if payload.stage not in timeline:
        timeline.append(payload.stage)
    updated = store.update_doc("bookings", booking_id, {
        "stage": payload.stage,
        "timeline": timeline,
        "updatedAt": "just now",
    })
    store.add_audit(f"Order {booking['orderCode']} moved to {payload.stage}")
    return updated


@router.post("/{booking_id}/override")
def override_booking(
    booking_id: str,
    payload: BookingOverrideRequest,
    _admin: Dict = Depends(require_roles(["support_lead", "finance_ops"])),
):
    booking = store.get_doc("bookings", booking_id)
    if not booking:
        raise HTTPException(status_code=404, detail="Booking not found")

    updates: Dict = {"updatedAt": "just now"}
    timeline = list(booking.get("timeline", []))

    if payload.action == "override_qr":
        if "qr_verified" not in timeline:
            timeline.append("qr_verified")
        if "delivered" not in timeline:
            timeline.append("delivered")
        updates.update({"stage": "in_use", "timeline": timeline})
        store.add_audit(f"Admin overrode QR handover for {booking['orderCode']}")
    elif payload.action == "reassign_courier":
        updates["courierName"] = payload.courierName or "Vikram Singh"
        store.add_audit(f"Reassigned courier for {booking['orderCode']} to {updates['courierName']}")
    elif payload.action == "extend_dates":
        extra = payload.extendDays or 2
        updates["days"] = int(booking.get("days", 1)) + extra
        store.add_audit(f"Extended {booking['orderCode']} by {extra} days")
    elif payload.action == "force_cancel":
        if "cancelled" not in timeline:
            timeline.append("cancelled")
        updates.update({"stage": "cancelled", "timeline": timeline})
        store.add_audit(f"Force cancelled & refunded {booking['orderCode']}")

    return store.update_doc("bookings", booking_id, updates)
