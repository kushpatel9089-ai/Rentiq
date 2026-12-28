from datetime import datetime, timezone
from typing import Any, Dict

from firebase_admin import firestore as fb_firestore

from app.core.config import get_settings
from app.core.firebase import get_db
from app.services.store import now_iso, store

_DEMO_INVOICE_SEQ = 100


def _next_invoice_number() -> str:
    global _DEMO_INVOICE_SEQ
    year = datetime.now(timezone.utc).year
    if get_settings().demo_mode:
        _DEMO_INVOICE_SEQ += 1
        return f"INV-{year}-{_DEMO_INVOICE_SEQ:04d}"

    db = get_db()
    counter_ref = db.collection("counters").document("invoices")
    transaction = db.transaction()

    @fb_firestore.transactional
    def _inc(tx):
        snap = counter_ref.get(transaction=tx)
        current = int((snap.to_dict() or {}).get("lastSeq", 1000)) if snap.exists else 1000
        nxt = current + 1
        tx.set(counter_ref, {"lastSeq": nxt, "updatedAt": now_iso()}, merge=True)
        return nxt

    seq = _inc(transaction)
    return f"INV-{year}-{seq:04d}"


def get_or_create_invoice(booking: Dict[str, Any]) -> Dict[str, Any]:
    """Return existing invoice for bookingId or generate a sequential invoice record atomically."""
    booking_id = str(booking.get("id", ""))
    existing = store.get_doc("invoices", booking_id)
    if existing:
        return existing

    settings_doc = store.get_doc("settings", "global") or {}
    gst_rate = float(settings_doc.get("financialRules", {}).get("gstRate", 18))
    escrow = int(booking.get("escrowAmount", 0))
    late_fee = max(0, int(booking.get("lateFeeAmount", 0)))
    late_days = max(0, int(booking.get("lateDays", 0)))
    total_paid = int(booking.get("totalAmount", 0)) + late_fee
    rental_subtotal = int(booking.get("subtotal") or max(0, total_paid - escrow))
    base_rent = int(booking.get("baseSubtotal") or round(rental_subtotal / (1.0 + gst_rate / 100.0)))
    tax_amount = int(booking.get("taxAmount") or max(0, rental_subtotal - base_rent))

    user_doc = store.get_doc("users", str(booking.get("userId", ""))) or {}
    provider_doc = store.get_doc("providers", str(booking.get("providerId", ""))) or {}

    addr = booking.get("addressSnapshot") or {}
    addr_line = (
        f"{addr.get('houseFlat', '')}, {addr.get('street', '')}, {addr.get('area', '')}, "
        f"{addr.get('city', '')}, {addr.get('stateName', '')} - {addr.get('pincode', '')}"
    ).strip(" ,-")

    invoice = store.create_doc(
        "invoices",
        {
            "invoiceNumber": _next_invoice_number(),
            "bookingId": booking_id,
            "orderCode": booking.get("orderCode", f"#{booking_id}"),
            "renterId": booking.get("userId", ""),
            "providerId": booking.get("providerId", ""),
            "issuedAt": now_iso(),
            "renterSnapshot": {
                "name": booking.get("userName") or user_doc.get("name", "Renter"),
                "email": user_doc.get("email", ""),
                "phone": user_doc.get("phone", ""),
                "address": addr_line or booking.get("userLocation", ""),
            },
            "providerSnapshot": {
                "businessName": booking.get("providerName") or provider_doc.get("businessName", "Rentiq Provider"),
                "gstin": provider_doc.get("gstin", ""),
                "ownerName": provider_doc.get("ownerName", ""),
            },
            "productTitle": booking.get("productTitle", ""),
            "productImage": booking.get("productImage", ""),
            "periodLabel": f"{booking.get('startDate', '')} – {booking.get('endDate', '')}",
            "planType": booking.get("planType", "days"),
            "durationUnits": int(booking.get("durationUnits") or booking.get("days") or 1),
            "quantity": int(booking.get("quantity", 1)),
            "baseRent": base_rent,
            "gstRate": gst_rate,
            "gstAmount": tax_amount,
            "discountAmount": int(booking.get("discountAmount", 0)),
            "rentalSubtotal": rental_subtotal,
            "lateDays": late_days,
            "lateFeeAmount": late_fee,
            "securityDeposit": escrow,
            "totalPaid": total_paid,
            "paymentMethod": booking.get("paymentMethod", "upi"),
            "paymentStatus": booking.get("paymentStatus")
            or ("refunded" if booking.get("stage") == "cancelled" else "paid"),
        },
        doc_id=booking_id,
    )
    store.update_doc("bookings", booking_id, {"invoiceId": invoice["invoiceNumber"]})
    return invoice
