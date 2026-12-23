import secrets
from datetime import datetime, timezone
from typing import Any, Dict, List

from fastapi import APIRouter, Depends, Header, HTTPException, Query, status
from firebase_admin import firestore as fb_firestore

from app.core.config import get_settings
from app.core.firebase import get_db
from app.core.security import ALLOWED_ADMIN_ROLES, require_roles, verify_admin_token, verify_user_token
from app.models.schemas import (
    BookingClientStatusUpdate,
    BookingCreateRequest,
    BookingOverrideRequest,
    BookingQuoteRequest,
    BookingStageUpdate,
)
from app.services.invoice_service import get_or_create_invoice
from app.services.notifications_service import create_and_push_notification
from app.services.pricing_service import (
    calculate_booking_quote,
    dates_overlap,
    enumerate_dates_iso,
)
from app.services.store import filter_by_month, now_iso, paginate_items, store
from app.services.tracking_service import (
    advance_all_active_bookings,
    apply_lazy_tracking_advance,
    build_tracking_steps_from_timeline,
    choose_delivery_delay_minutes,
    compute_target_schedule,
)

router = APIRouter(prefix="/bookings", tags=["Bookings & Live Orders"])

ACTIVE_CONFLICT_STAGES = {
    "requested",
    "confirmed",
    "qr_verified",
    "out_for_delivery",
    "in_transit",
    "in_use",
    "return_inspection",
    "overdue",
}


def _find_promo(promo_code: str | None) -> Dict[str, Any] | None:
    if not promo_code:
        return None
    target = promo_code.strip().upper()
    for p in store.list_collection("promos"):
        if str(p.get("code", "")).upper() == target:
            return p
    return None


def _get_pricing_rules(provider_id: str) -> tuple[float, float]:
    settings_doc = store.get_doc("settings", "global") or {}
    rules = settings_doc.get("financialRules") or {}
    gst_rate = float(rules.get("gstRate", 18))
    provider_doc = store.get_doc("providers", provider_id) or {}
    commission_pct = float(provider_doc.get("commissionRate") or rules.get("defaultCommission", 12))
    return gst_rate, commission_pct


def _format_display_date(iso_str: str) -> str:
    dt = datetime.strptime(iso_str[:10], "%Y-%m-%d")
    return dt.strftime("%d %b, %Y")


def _build_tracking_steps(stage: str, updated_label: str) -> List[Dict[str, Any]]:
    stages_order = [
        ("confirmed", "Order Confirmed"),
        ("qr_verified", "Quality Checked"),
        ("out_for_delivery", "Out for Delivery"),
        ("in_use", "Delivered"),
    ]
    rank_map = {
        "requested": -1,
        "confirmed": 0,
        "qr_verified": 1,
        "out_for_delivery": 2,
        "in_transit": 2,
        "in_use": 3,
        "return_inspection": 3,
        "completed": 3,
        "overdue": 3,
    }
    current_rank = rank_map.get(stage, 0)
    steps = []
    for idx, (key, title) in enumerate(stages_order):
        done = idx <= current_rank
        is_current = idx == current_rank and stage != "completed"
        steps.append(
            {
                "key": key,
                "title": title,
                "timeLabel": updated_label if done else "Pending",
                "isCompleted": done,
                "isCurrent": is_current,
            }
        )
    return steps


@router.post("/quote")
def preview_booking_quote(payload: BookingQuoteRequest, _user: Dict = Depends(verify_user_token)):
    """Compute authoritative server-side rental quote before checkout."""
    product = store.get_doc("products", payload.productId)
    if not product:
        raise HTTPException(status_code=404, detail="Product not found")
    gst_rate, commission_pct = _get_pricing_rules(str(product.get("providerId", "")))
    promo = _find_promo(payload.promoCode)
    try:
        quote = calculate_booking_quote(
            product=product,
            plan_type=payload.planType,
            start_date_iso=payload.startDate,
            end_date_iso=payload.endDate,
            quantity=payload.quantity,
            gst_rate_pct=gst_rate,
            commission_pct=commission_pct,
            promo=promo,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc
    return quote


@router.post("", status_code=status.HTTP_201_CREATED)
def create_booking(payload: BookingCreateRequest, user: Dict = Depends(verify_user_token)):
    """Create booking inside Firestore transaction checking availability and computing authoritative totals."""
    uid = user["uid"]
    user_doc = store.get_doc("users", uid) or {}
    if user_doc.get("status") == "suspended" or user_doc.get("permissions", {}).get("allowBookings") is False:
        raise HTTPException(status_code=403, detail="Your account is restricted from placing bookings.")

    settings_doc = store.get_doc("settings", "global") or {}
    controls = settings_doc.get("platformControls") or {}
    if controls.get("emergencyMaintenance"):
        raise HTTPException(status_code=503, detail="Bookings are temporarily paused for maintenance.")

    try:
        requested_dates = enumerate_dates_iso(payload.startDate, payload.endDate)
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc

    promo = _find_promo(payload.promoCode)
    booking_id = f"RLX-{secrets.randbelow(9000) + 1000}"
    order_code = f"#{booking_id}"
    handover_otp = f"{secrets.randbelow(10000):04d}"
    now = now_iso()

    def _check_and_build(product: Dict[str, Any], overlapping_qty: int) -> Dict[str, Any]:
        if product.get("status") not in ("live", None) or product.get("available") is False:
            raise HTTPException(status_code=409, detail="Product is currently unavailable for rent.")

        stock = max(1, int(product.get("stock", 1)))
        blocked = set(product.get("blockedDates") or [])
        if any(d in blocked for d in requested_dates):
            raise HTTPException(status_code=409, detail="Selected dates include provider-blocked dates.")
        if overlapping_qty + payload.quantity > stock:
            raise HTTPException(status_code=409, detail="Selected dates are already booked. Please choose other dates.")

        provider_id = str(product.get("providerId", "PRV-001"))
        gst_rate, commission_pct = _get_pricing_rules(provider_id)
        quote = calculate_booking_quote(
            product=product,
            plan_type=payload.planType,
            start_date_iso=payload.startDate,
            end_date_iso=payload.endDate,
            quantity=payload.quantity,
            gst_rate_pct=gst_rate,
            commission_pct=commission_pct,
            promo=promo,
        )

        instant = bool(product.get("instantBooking", True))
        stage = "confirmed" if instant else "requested"
        addr = payload.addressSnapshot or {}
        location_label = str(addr.get("area") or addr.get("city") or user_doc.get("city") or "India")
        now_dt = datetime.now(timezone.utc)
        delay_mins = choose_delivery_delay_minutes(booking_id)
        status_timeline = {"confirmed": now_dt.isoformat()} if instant else {"requested": now_dt.isoformat()}
        schedule = compute_target_schedule(
            confirmed_at=now_dt,
            rental_start_iso=payload.startDate,
            delivery_delay_minutes=delay_mins,
            fast_test_mode=bool(get_settings().tracking_fast_test_mode),
        )
        return {
            "id": booking_id,
            "orderCode": order_code,
            "productId": product["id"],
            "productTitle": product.get("title", "Product"),
            "productImage": product.get("imageUrl") or ((product.get("images") or [""])[0]),
            "userId": uid,
            "userName": user_doc.get("name") or addr.get("name") or user.get("name") or "Customer",
            "userLocation": location_label,
            "providerId": provider_id,
            "providerName": product.get("providerName", "Rentiq Provider"),
            "planType": quote["planType"],
            "durationUnits": quote["durationUnits"],
            "quantity": quote["quantity"],
            "startDate": _format_display_date(payload.startDate),
            "endDate": _format_display_date(payload.endDate),
            "startDateIso": payload.startDate,
            "endDateIso": payload.endDate,
            "days": quote["days"],
            "pricePerDay": int(product.get("pricePerDay") or 0),
            "pricePerWeek": int(product.get("pricePerWeek") or (int(product.get("pricePerDay") or 0) * 6)),
            "pricePerMonth": int(product.get("pricePerMonth") or (int(product.get("pricePerDay") or 0) * 22)),
            "subtotal": quote["subtotal"],
            "baseSubtotal": quote["baseRent"],
            "taxAmount": quote["taxAmount"],
            "deliveryFee": quote["deliveryFee"],
            "discountAmount": quote["discountAmount"],
            "promoCode": quote["promoCode"],
            "escrowAmount": quote["escrowAmount"],
            "totalAmount": quote["totalAmount"],
            "priceBreakdown": quote["priceBreakdown"],
            "netRentalPayout": quote["netRentalPayout"],
            "platformCommission": quote["platformCommission"],
            "stage": stage,
            "courierName": "Assigned upon dispatch",
            "courierEtaMins": 30,
            "courierRating": 4.9,
            "timeline": ["booked"] + (["confirmed"] if instant else []),
            "statusTimeline": status_timeline,
            "deliveryDelayMinutes": delay_mins,
            "trackingSteps": build_tracking_steps_from_timeline(
                stage=stage,
                status_timeline=status_timeline,
                schedule=schedule,
            ),
            "addressSnapshot": addr,
            "paymentMethod": payload.paymentMethod,
            "paymentStatus": "paid" if payload.paymentGatewayPaymentId else "pending",
            "paymentGatewayOrderId": payload.paymentGatewayOrderId or "",
            "paymentGatewayPaymentId": payload.paymentGatewayPaymentId or "",
            "handoverOtpCode": handover_otp,
            "handoverChecklist": [
                {"title": "Device Powered & Tested", "checked": False},
                {"title": "Original Charger Included", "checked": False},
                {"title": "Condition Photos Saved", "checked": False},
            ],
            "hasReviewed": False,
            "updatedAt": now,
            "createdAt": now,
        }

    settings = get_settings()
    if settings.demo_mode:
        product = store.get_doc("products", payload.productId)
        if not product:
            raise HTTPException(status_code=404, detail="Product not found")
        overlapping_qty = 0
        for b in store.list_collection("bookings"):
            if b.get("productId") == payload.productId and b.get("stage") in ACTIVE_CONFLICT_STAGES:
                b_start = b.get("startDateIso") or "2026-12-12"
                b_end = b.get("endDateIso") or b_start
                if dates_overlap(payload.startDate, payload.endDate, b_start, b_end):
                    overlapping_qty += int(b.get("quantity", 1))
        booking_doc = _check_and_build(product, overlapping_qty)
        store.create_doc("bookings", booking_doc, doc_id=booking_id)
        existing_booked = list(product.get("bookedDates") or [])
        store.update_doc(
            "products",
            payload.productId,
            {
                "bookedDates": sorted(set(existing_booked + requested_dates)),
                "bookingCount": int(product.get("bookingCount", 0)) + 1,
            },
        )
    else:
        db = get_db()
        prod_ref = db.collection("products").document(payload.productId)
        booking_ref = db.collection("bookings").document(booking_id)
        tx = db.transaction()

        @fb_firestore.transactional
        def _txn_create(transaction):
            prod_snap = prod_ref.get(transaction=transaction)
            if not prod_snap.exists:
                raise HTTPException(status_code=404, detail="Product not found")
            product = prod_snap.to_dict() or {}
            product.setdefault("id", prod_snap.id)

            active_query = (
                db.collection("bookings")
                .where("productId", "==", payload.productId)
                .stream()
            )
            overlap_qty = 0
            for snap in active_query:
                b = snap.to_dict() or {}
                if b.get("stage") in ACTIVE_CONFLICT_STAGES and b.get("startDateIso") and b.get("endDateIso"):
                    if dates_overlap(payload.startDate, payload.endDate, b["startDateIso"], b["endDateIso"]):
                        overlap_qty += int(b.get("quantity", 1))

            doc = _check_and_build(product, overlap_qty)
            transaction.set(booking_ref, doc)
            existing_booked = list(product.get("bookedDates") or [])
            transaction.update(
                prod_ref,
                {
                    "bookedDates": sorted(set(existing_booked + requested_dates)),
                    "bookingCount": int(product.get("bookingCount", 0)) + 1,
                    "updatedAt": now,
                },
            )
            return doc

        booking_doc = _txn_create(tx)
        store.invalidate_cache("col:bookings")
        store.invalidate_cache("col:products")
        store.invalidate_cache(f"doc:products:{payload.productId}")

    if promo:
        store.update_doc("promos", promo["id"], {"usesCount": int(promo.get("usesCount", 0)) + 1})

    get_or_create_invoice(booking_doc)
    create_and_push_notification(
        recipient_uid=str(booking_doc["providerId"]),
        target_role="provider",
        category="bookingRequest",
        title="New Booking Request" if booking_doc["stage"] == "requested" else "New Confirmed Booking",
        body=f"{booking_doc['userName']} booked {booking_doc['productTitle']} ({booking_doc['startDate']} – {booking_doc['endDate']}).",
        target_route="/requests",
        ref_id=booking_id,
    )
    create_and_push_notification(
        recipient_uid=uid,
        target_role="user",
        category="booking",
        title="Booking Placed",
        body=f"{booking_doc['productTitle']} {booking_doc['orderCode']} is {booking_doc['stage'].replace('_', ' ')}.",
        target_route=f"/confirmation/{booking_id}",
        ref_id=booking_id,
    )
    store.add_audit(f"New booking {order_code} created by {booking_doc['userName']}")
    return booking_doc


@router.patch("/{booking_id}/status")
def update_booking_client_status(
    booking_id: str,
    payload: BookingClientStatusUpdate,
    caller: Dict = Depends(verify_user_token),
):
    """Handle renter cancellation and provider confirm/decline/handover/return transitions."""
    booking = store.get_doc("bookings", booking_id)
    if not booking:
        raise HTTPException(status_code=404, detail="Booking not found")

    uid = caller["uid"]
    is_admin = caller.get("admin") is True or caller.get("role") in ALLOWED_ADMIN_ROLES
    is_renter = uid == booking.get("userId")
    is_provider = uid == booking.get("providerId")
    if not (is_admin or is_renter or is_provider):
        raise HTTPException(status_code=403, detail="Not authorized to modify this booking")

    action = payload.action
    timeline = list(booking.get("timeline") or [])
    now = now_iso()
    updates: Dict[str, Any] = {"updatedAt": now}

    status_timeline = dict(booking.get("statusTimeline") or {})
    if action == "cancel":
        if not (is_renter or is_admin):
            raise HTTPException(status_code=403, detail="Only renter or admin can cancel")
        if booking.get("stage") in ("in_use", "completed", "cancelled"):
            raise HTTPException(status_code=400, detail="Booking cannot be cancelled in its current stage")
        reason = payload.reason or "Cancelled by renter"
        status_timeline["cancelled"] = now
        updates["stage"] = "cancelled"
        updates["cancellationReason"] = reason
        updates["statusTimeline"] = status_timeline
        if "cancelled" not in timeline:
            timeline.append("cancelled")
        _release_product_dates(booking)
        create_and_push_notification(
            recipient_uid=str(booking["providerId"]),
            target_role="provider",
            category="bookingRequest",
            title="Booking Cancelled",
            body=f"Order {booking['orderCode']} was cancelled by {booking['userName']}.",
            target_route="/orders",
            ref_id=booking_id,
        )
    else:
        if not (is_provider or is_admin):
            raise HTTPException(status_code=403, detail="Only provider or admin can advance fulfillment")

        if action == "confirm":
            updates["stage"] = "confirmed"
            status_timeline.setdefault("confirmed", now)
            if "confirmed" not in timeline:
                timeline.append("confirmed")
            create_and_push_notification(
                recipient_uid=str(booking["userId"]),
                target_role="user",
                category="booking",
                title="Booking Confirmed",
                body=f"{booking['productTitle']} {booking['orderCode']} confirmed by {booking['providerName']}.",
                target_route=f"/tracking/{booking_id}",
                ref_id=booking_id,
            )
        elif action == "decline":
            reason = payload.reason or "Declined by provider"
            status_timeline["cancelled"] = now
            updates["stage"] = "cancelled"
            updates["cancellationReason"] = reason
            updates["statusTimeline"] = status_timeline
            if "cancelled" not in timeline:
                timeline.append("cancelled")
            _release_product_dates(booking)
            create_and_push_notification(
                recipient_uid=str(booking["userId"]),
                target_role="user",
                category="booking",
                title="Booking Declined",
                body=f"Your request for {booking['productTitle']} was declined. Any hold will be refunded.",
                target_route="/bookings",
                ref_id=booking_id,
            )
        elif action == "quality_check":
            updates["stage"] = "qr_verified"
            status_timeline["quality_check"] = now
            if "qr_verified" not in timeline:
                timeline.append("qr_verified")
        elif action == "out_for_delivery":
            updates["stage"] = "out_for_delivery"
            status_timeline["out_for_delivery"] = now
            if "in_transit" not in timeline:
                timeline.append("in_transit")
            create_and_push_notification(
                recipient_uid=str(booking["userId"]),
                target_role="user",
                category="delivery",
                title="Out for Delivery",
                body=f"Order {booking['orderCode']} is on its way!",
                target_route=f"/tracking/{booking_id}",
                ref_id=booking_id,
            )
        elif action == "handover_verify":
            expected_otp = str(booking.get("handoverOtpCode", "")).strip()
            if payload.otp and expected_otp and payload.otp.strip() != expected_otp:
                raise HTTPException(status_code=400, detail="Invalid 4-digit handover OTP.")
            updates["stage"] = "in_use"
            status_timeline["delivered"] = now
            for step_key in ("qr_verified", "delivered"):
                if step_key not in timeline:
                    timeline.append(step_key)
            create_and_push_notification(
                recipient_uid=str(booking["userId"]),
                target_role="user",
                category="delivery",
                title="Item Handed Over",
                body=f"Enjoy your {booking['productTitle']}! Rental active until {booking['endDate']}.",
                target_route="/bookings",
                ref_id=booking_id,
            )
        elif action == "complete_return":
            updates = {
                **updates,
                **_complete_return_settlement(
                    booking=booking,
                    condition=payload.returnCondition or "good",
                    return_photos=payload.returnPhotos,
                    damage_deduction=payload.damageDeduction,
                ),
            }
            status_timeline["returned"] = now
            timeline.append("returned")
            _release_product_dates(booking)

    next_stage = updates.get("stage", booking.get("stage", "confirmed"))
    updates["timeline"] = timeline
    updates["statusTimeline"] = status_timeline
    updates["trackingSteps"] = build_tracking_steps_from_timeline(
        stage=next_stage,
        status_timeline=status_timeline,
        cancellation_reason=str(updates.get("cancellationReason") or booking.get("cancellationReason") or ""),
    )
    updated = store.update_doc("bookings", booking_id, updates)
    return updated


def _release_product_dates(booking: Dict[str, Any]) -> None:
    prod_id = str(booking.get("productId", ""))
    if not prod_id or not booking.get("startDateIso") or not booking.get("endDateIso"):
        return
    product = store.get_doc("products", prod_id)
    if not product:
        return
    try:
        dates_to_free = set(enumerate_dates_iso(booking["startDateIso"], booking["endDateIso"]))
    except ValueError:
        return
    remaining = [d for d in (product.get("bookedDates") or []) if d not in dates_to_free]
    store.update_doc("products", prod_id, {"bookedDates": remaining, "updatedAt": now_iso()})


def _complete_return_settlement(
    *,
    booking: Dict[str, Any],
    condition: str,
    return_photos: List[str],
    damage_deduction: int,
) -> Dict[str, Any]:
    escrow = int(booking.get("escrowAmount", 0))
    deduction = min(escrow, max(0, int(damage_deduction)))
    refund_amount = max(0, escrow - deduction)
    provider_id = str(booking.get("providerId", ""))
    net_payout = int(booking.get("netRentalPayout") or booking.get("subtotal") or booking.get("totalAmount") or 0)
    now = now_iso()

    # Atomically credit provider wallet in live Firestore or memory
    wallet = store.get_doc("wallets", provider_id) or {
        "id": provider_id,
        "providerId": provider_id,
        "totalEarned": 0,
        "availableBalance": 0,
        "pendingBalance": 0,
        "thisMonthEarnings": 0,
        "totalWithdrawn": 0,
        "autoPayoutDate": "15th of month",
    }
    new_avail = int(wallet.get("availableBalance", 0)) + net_payout
    new_total = int(wallet.get("totalEarned", 0)) + net_payout
    new_month = int(wallet.get("thisMonthEarnings", 0)) + net_payout
    new_pending = max(0, int(wallet.get("pendingBalance", 0)) - net_payout)
    store.set_doc(
        "wallets",
        provider_id,
        {
            "providerId": provider_id,
            "availableBalance": new_avail,
            "totalEarned": new_total,
            "thisMonthEarnings": new_month,
            "pendingBalance": new_pending,
            "updatedAt": now,
        },
        merge=True,
    )
    if not get_settings().demo_mode:
        get_db().collection("wallets").document(provider_id).collection("ledger").add(
            {
                "bookingId": booking["id"],
                "orderCode": booking["orderCode"],
                "title": f"{booking['orderCode']} {booking['productTitle']}",
                "kind": "earning",
                "amount": net_payout,
                "createdAt": now,
            }
        )

    store.create_doc(
        "transactions",
        {
            "refCode": f"#PAY-{booking['id'].replace('RLX-', '')}",
            "type": "provider_payout",
            "recipientName": booking.get("providerName", "Provider"),
            "recipientRole": "Provider",
            "providerId": provider_id,
            "orderCode": f"Order {booking['orderCode']}",
            "breakdown": [booking.get("productTitle", "Rental"), f"Deduction ₹{deduction:,}"],
            "netAmount": net_payout,
            "status": "released",
            "createdAt": now,
        },
    )
    store.create_doc(
        "transactions",
        {
            "refCode": f"#REF-{booking['id'].replace('RLX-', '')}",
            "type": "user_refund",
            "recipientName": booking.get("userName", "Renter"),
            "recipientRole": "User Deposit",
            "userId": booking.get("userId", ""),
            "orderCode": f"Order {booking['orderCode']}",
            "breakdown": ["Full Refund" if deduction == 0 else f"Partial Refund (-₹{deduction:,})"],
            "netAmount": refund_amount,
            "status": "approved",
            "createdAt": now,
        },
    )

    prov = store.get_doc("providers", provider_id)
    if prov:
        store.update_doc("providers", provider_id, {"totalOrders": int(prov.get("totalOrders", 0)) + 1})

    invoice = get_or_create_invoice({**booking, "stage": "completed", "paymentStatus": "paid"})
    create_and_push_notification(
        recipient_uid=provider_id,
        target_role="provider",
        category="paymentReceived",
        title="Payment Released to Wallet",
        body=f"₹{net_payout:,} credited for order {booking['orderCode']}.",
        target_route="/earnings",
        ref_id=booking["id"],
    )
    create_and_push_notification(
        recipient_uid=str(booking.get("userId", "")),
        target_role="user",
        category="refund",
        title="Return Completed & Deposit Refunded",
        body=f"₹{refund_amount:,} security deposit queued for refund ({invoice['invoiceNumber']}).",
        target_route=f"/review/{booking['id']}",
        ref_id=booking["id"],
    )
    return {
        "stage": "completed",
        "returnCondition": condition,
        "returnPhotos": return_photos,
        "damageDeduction": deduction,
        "depositRefundAmount": refund_amount,
        "invoiceId": invoice["invoiceNumber"],
    }


@router.post("/internal/advance-tracking")
def cron_advance_tracking(
    x_cron_secret: str | None = Header(default=None),
):
    """Scheduled cron endpoint to advance active order tracking statuses."""
    expected = get_settings().cron_secret.strip()
    if expected and (x_cron_secret or "").strip() != expected:
        raise HTTPException(status_code=403, detail="Invalid cron secret")
    return advance_all_active_bookings()


@router.get("/{booking_id}/live")
def get_booking_with_lazy_tracking(
    booking_id: str,
    caller: Dict = Depends(verify_user_token),
):
    """Read a booking after applying lazy server-side tracking progression."""
    booking = store.get_doc("bookings", booking_id)
    if not booking:
        raise HTTPException(status_code=404, detail="Booking not found")
    uid = caller["uid"]
    is_admin = caller.get("admin") is True or caller.get("role") in ALLOWED_ADMIN_ROLES
    if not (is_admin or uid == booking.get("userId") or uid == booking.get("providerId")):
        raise HTTPException(status_code=403, detail="Not authorized to view this booking")
    return apply_lazy_tracking_advance(booking, send_notifications=True)


# --- Existing Admin Panel Live Orders endpoints preserved ---

@router.get("")
def list_bookings(
    tab: str = Query(default="all"),
    search: str = Query(default=""),
    month: str = Query(default="all"),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=10, ge=1, le=50),
    _admin: Dict = Depends(verify_admin_token),
):
    all_bookings = [
        apply_lazy_tracking_advance(b, send_notifications=False)
        for b in filter_by_month(store.list_collection("bookings"), month)
    ]
    items = list(all_bookings)
    if tab == "pending_handover":
        items = [b for b in items if b.get("stage") in ("pending_handover", "qr_verified", "requested", "confirmed")]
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
            "activeRentals": sum(1 for b in all_bookings if b.get("stage") in ("in_use", "out_for_delivery", "qr_verified", "overdue", "confirmed")),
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
        "trackingSteps": _build_tracking_steps(payload.stage, "just now"),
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
        updates.update({
            "stage": "in_use",
            "timeline": timeline,
            "trackingSteps": _build_tracking_steps("in_use", "just now"),
        })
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
