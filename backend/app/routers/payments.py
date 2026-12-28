import hashlib
import hmac
import json
from typing import Dict

import httpx
from fastapi import APIRouter, Depends, Header, HTTPException, Request, status

from app.core.config import get_settings
from app.core.security import verify_user_token
from app.models.schemas import PaymentOrderRequest, PaymentVerifyRequest
from app.services.invoice_service import get_or_create_invoice
from app.services.notifications_service import create_and_push_notification
from app.services.store import now_iso, store

router = APIRouter(prefix="/payments", tags=["Payments"])


@router.post("/create-order")
def create_razorpay_order(payload: PaymentOrderRequest, user: Dict = Depends(verify_user_token)):
    """Create a Razorpay order on server using env keys (never expose key_secret to clients)."""
    store.assert_not_in_maintenance()
    booking = store.get_doc("bookings", payload.bookingId)
    if not booking:
        raise HTTPException(status_code=404, detail="Booking not found")
    if booking.get("userId") != user["uid"]:
        raise HTTPException(status_code=403, detail="Not authorized for this booking")

    settings = get_settings()
    amount_paise = int(booking.get("totalAmount", 0)) * 100

    # --- RAZORPAY INTEGRATION POINT ---
    # When RAZORPAY_KEY_ID and RAZORPAY_KEY_SECRET are present in Render env,
    # creates a live Razorpay Order via https://api.razorpay.com/v1/orders.
    if not settings.razorpay_configured:
        raise HTTPException(
            status_code=status.HTTP_503_SERVICE_UNAVAILABLE,
            detail="Payment gateway keys (RAZORPAY_KEY_ID / RAZORPAY_KEY_SECRET) are not configured on the server.",
        )

    resp = httpx.post(
        "https://api.razorpay.com/v1/orders",
        auth=(settings.razorpay_key_id.strip(), settings.razorpay_key_secret.strip()),
        json={
            "amount": amount_paise,
            "currency": "INR",
            "receipt": booking.get("orderCode", payload.bookingId),
            "notes": {"bookingId": payload.bookingId, "userId": user["uid"]},
        },
        timeout=15.0,
    )
    if resp.status_code >= 400:
        raise HTTPException(status_code=502, detail=f"Razorpay order creation failed: {resp.text}")

    order_data = resp.json()
    store.update_doc(
        "bookings",
        payload.bookingId,
        {"paymentGatewayOrderId": order_data["id"], "updatedAt": now_iso()},
    )
    return {
        "orderId": order_data["id"],
        "amountPaise": amount_paise,
        "currency": "INR",
        "keyId": settings.razorpay_key_id.strip(),
        "bookingId": payload.bookingId,
    }


@router.post("/verify")
def verify_razorpay_payment(payload: PaymentVerifyRequest, user: Dict = Depends(verify_user_token)):
    """Verify Razorpay checkout HMAC-SHA256 signature and confirm booking payment."""
    booking = store.get_doc("bookings", payload.bookingId)
    if not booking:
        raise HTTPException(status_code=404, detail="Booking not found")
    if booking.get("userId") != user["uid"]:
        raise HTTPException(status_code=403, detail="Not authorized for this booking")

    settings = get_settings()
    if not settings.razorpay_configured:
        raise HTTPException(status_code=503, detail="Razorpay secret is not configured on the server.")

    msg = f"{payload.razorpayOrderId}|{payload.razorpayPaymentId}".encode("utf-8")
    expected_sig = hmac.new(
        settings.razorpay_key_secret.strip().encode("utf-8"),
        msg,
        hashlib.sha256,
    ).hexdigest()
    if not hmac.compare_digest(expected_sig, payload.razorpaySignature):
        raise HTTPException(status_code=400, detail="Invalid Razorpay payment signature")

    return _mark_booking_paid(booking, payload.razorpayOrderId, payload.razorpayPaymentId)


@router.post("/webhook")
async def razorpay_webhook(
    request: Request,
    x_razorpay_signature: str = Header(default=""),
):
    """Handle signed Razorpay webhooks idempotently."""
    settings = get_settings()
    secret = settings.razorpay_webhook_secret.strip()
    if not secret:
        raise HTTPException(status_code=503, detail="RAZORPAY_WEBHOOK_SECRET not configured.")

    raw_body = await request.body()
    expected = hmac.new(secret.encode("utf-8"), raw_body, hashlib.sha256).hexdigest()
    if not hmac.compare_digest(expected, x_razorpay_signature):
        raise HTTPException(status_code=400, detail="Invalid webhook signature")

    event = json.loads(raw_body.decode("utf-8"))
    if event.get("event") == "payment.captured":
        entity = ((event.get("payload") or {}).get("payment") or {}).get("entity") or {}
        notes = entity.get("notes") or {}
        booking_id = notes.get("bookingId")
        if booking_id:
            booking = store.get_doc("bookings", booking_id)
            if booking and booking.get("paymentStatus") != "paid":
                _mark_booking_paid(booking, entity.get("order_id", ""), entity.get("id", ""))

    return {"received": True}


def _mark_booking_paid(booking: Dict, order_id: str, payment_id: str) -> Dict:
    booking_id = booking["id"]
    timeline = list(booking.get("timeline") or [])
    if "booked" not in timeline:
        timeline.append("booked")

    updated = store.update_doc(
        "bookings",
        booking_id,
        {
            "paymentStatus": "paid",
            "paymentGatewayOrderId": order_id,
            "paymentGatewayPaymentId": payment_id,
            "timeline": timeline,
            "updatedAt": now_iso(),
        },
    ) or booking
    invoice = get_or_create_invoice(updated)
    create_and_push_notification(
        recipient_uid=str(updated.get("userId", "")),
        target_role="user",
        category="booking",
        title="Payment Confirmed",
        body=f"Payment received for {updated.get('productTitle')} ({invoice['invoiceNumber']}).",
        target_route=f"/confirmation/{booking_id}",
        ref_id=booking_id,
    )
    return {"verified": True, "booking": updated, "invoice": invoice}
