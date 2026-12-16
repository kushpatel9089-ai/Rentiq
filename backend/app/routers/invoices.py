from typing import Dict

from fastapi import APIRouter, Depends, HTTPException

from app.core.security import ALLOWED_ADMIN_ROLES, verify_user_token
from app.services.invoice_service import get_or_create_invoice
from app.services.store import store

router = APIRouter(prefix="/invoices", tags=["Invoices"])


@router.get("/{booking_id}")
def get_booking_invoice(booking_id: str, caller: Dict = Depends(verify_user_token)):
    """Fetch or generate sequential GST invoice for a booking (renter, provider, or admin)."""
    booking = store.get_doc("bookings", booking_id)
    if not booking:
        raise HTTPException(status_code=404, detail="Booking not found")

    uid = caller.get("uid", "")
    is_admin = caller.get("admin") is True or caller.get("role") in ALLOWED_ADMIN_ROLES
    if not is_admin and uid not in {booking.get("userId"), booking.get("providerId")}:
        raise HTTPException(status_code=403, detail="Not authorized to view this invoice")

    return get_or_create_invoice(booking)
