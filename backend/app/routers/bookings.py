import hmac
import secrets
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Optional

import httpx
from fastapi import APIRouter, Depends, Header, HTTPException, Query, status
from pydantic import BaseModel, Field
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
from app.services.delivery_service import (
    compute_delivery_estimate,
    compute_route,
    mask_pickup_location,
)
from app.services.invoice_service import get_or_create_invoice
from app.services.analytics_service import safe_sync_booking_analytics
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

CANCELLABLE_STAGES = {
    "requested",
    "confirmed",
    "qr_verified",
    "pending_handover",
    "out_for_delivery",
    "in_transit",
}


class BookingExtendRequest(BaseModel):
    newEndDate: str = Field(..., pattern="^\\d{4}-\\d{2}-\\d{2}$")


def _initiate_cancel_refund(booking: Dict[str, Any], reason: str) -> Dict[str, Any]:
    """Initiate Razorpay refund when configured, else queue manual user_refund."""
    payment_status = str(booking.get("paymentStatus") or "").lower()
    payment_id = str(booking.get("paymentGatewayPaymentId") or "").strip()
    total_amount = max(0, int(booking.get("totalAmount") or booking.get("subtotal") or 0))
    now = now_iso()

    if payment_status != "paid" and not payment_id:
        return {"refundStatus": "not_applicable", "refundAmount": 0, "refundId": ""}
    if total_amount <= 0:
        return {"refundStatus": "not_applicable", "refundAmount": 0, "refundId": ""}

    settings = get_settings()
    refund_id = ""
    refund_status = "refund_pending"
    if settings.razorpay_configured and payment_id:
        try:
            resp = httpx.post(
                f"https://api.razorpay.com/v1/payments/{payment_id}/refund",
                auth=(settings.razorpay_key_id.strip(), settings.razorpay_key_secret.strip()),
                json={
                    "amount": total_amount * 100,
                    "notes": {
                        "bookingId": booking.get("id", ""),
                        "reason": reason[:200],
                    },
                },
                timeout=15.0,
            )
            if resp.status_code in (200, 201):
                refund_id = str(resp.json().get("id") or "")
                refund_status = "refund_initiated"
        except Exception:
            refund_status = "refund_pending"

    store.create_doc(
        "transactions",
        {
            "refCode": f"#REF-{str(booking.get('id', '')).replace('RLX-', '')}",
            "type": "user_refund",
            "recipientName": booking.get("userName", "Renter"),
            "recipientRole": "User Cancellation Refund",
            "userId": booking.get("userId", ""),
            "orderCode": f"Order {booking.get('orderCode', booking.get('id', ''))}",
            "breakdown": ["Cancellation Refund (₹0 fee)", reason[:120]],
            "netAmount": total_amount,
            "status": "approved" if refund_status == "refund_initiated" else "pending",
            "refundId": refund_id,
            "createdAt": now,
        },
    )
    return {
        "refundStatus": refund_status,
        "refundAmount": total_amount,
        "refundId": refund_id,
    }


def _find_promo(promo_code: str | None) -> Dict[str, Any] | None:
    if not promo_code:
        return None
    target = promo_code.strip().upper()
    for p in store.list_collection("promos"):
        if str(p.get("code", "")).upper() == target:
            return p
    return None


def _get_pricing_rules(provider_id: str) -> tuple[float, float, float]:
    settings_doc = store.get_doc("settings", "global") or {}
    rules = settings_doc.get("financialRules") or {}
    gst_rate = float(rules.get("gstRate", 18))
    user_service_fee = float(rules.get("userServiceFee", 0) or 0)
    provider_doc = store.get_doc("providers", provider_id) or {}
    commission_pct = float(provider_doc.get("commissionRate") or rules.get("defaultCommission", 12))
    return gst_rate, commission_pct, user_service_fee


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
    gst_rate, commission_pct, user_service_fee = _get_pricing_rules(str(product.get("providerId", "")))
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
            user_service_fee_pct=user_service_fee,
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

    store.assert_not_in_maintenance()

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
        gst_rate, commission_pct, user_service_fee = _get_pricing_rules(provider_id)
        quote = calculate_booking_quote(
            product=product,
            plan_type=payload.planType,
            start_date_iso=payload.startDate,
            end_date_iso=payload.endDate,
            quantity=payload.quantity,
            gst_rate_pct=gst_rate,
            commission_pct=commission_pct,
            user_service_fee_pct=user_service_fee,
            promo=promo,
        )

        instant = bool(product.get("instantBooking", True)) and (
            (user_doc.get("permissions") or {}).get("instantCheckout", True) is not False
        )
        stage = "confirmed" if instant else "requested"
        addr = payload.addressSnapshot or {}
        location_label = str(addr.get("area") or addr.get("city") or user_doc.get("city") or "India")
        now_dt = datetime.now(timezone.utc)
        delay_mins = choose_delivery_delay_minutes(booking_id)

        # Additive distance-based deliveryEstimate when both pickup & drop pins exist
        delivery_estimate = None
        delivery_fee = int(quote["deliveryFee"])
        total_amount = int(quote["totalAmount"])
        p_loc = product.get("pickupLocation")
        if not (isinstance(p_loc, dict) and p_loc.get("lat") is not None):
            prov_doc = store.get_doc("providers", provider_id) or {}
            p_loc = prov_doc.get("pickupLocation")
        if (
            isinstance(p_loc, dict)
            and p_loc.get("lat") is not None
            and p_loc.get("lng") is not None
            and addr.get("lat") is not None
            and addr.get("lng") is not None
        ):
            route = compute_route(
                float(p_loc["lat"]),
                float(p_loc["lng"]),
                float(addr["lat"]),
                float(addr["lng"]),
            )
            delivery_estimate = compute_delivery_estimate(
                distance_km=route["distanceKm"],
                route_duration_min=route["durationMin"],
                route_polyline=route["routePolyline"],
                source=route["source"],
                confirmed_at=now_dt,
                rental_start_iso=payload.startDate,
                rental_subtotal=int(quote["subtotal"]),
            )
            if not delivery_estimate["serviceable"]:
                raise HTTPException(
                    status_code=400,
                    detail=f"Delivery not available to this location (max {int(delivery_estimate['maxKm'])} km).",
                )
            if delivery_estimate["startDateConflict"]:
                raise HTTPException(
                    status_code=409,
                    detail="Estimated delivery is later than your rental start date. Please choose a later start date.",
                )
            delivery_estimate["pickupAreaApprox"] = mask_pickup_location(
                float(p_loc["lat"]), float(p_loc["lng"])
            )
            delivery_fee = int(delivery_estimate["deliveryFee"])
            total_amount = (
                int(quote["subtotal"])
                + int(quote.get("serviceFee", 0))
                + int(quote["escrowAmount"])
                + delivery_fee
            )

        status_timeline = {"confirmed": now_dt.isoformat()} if instant else {"requested": now_dt.isoformat()}
        if delivery_estimate and isinstance(delivery_estimate.get("stageTimestamps"), dict):
            st = delivery_estimate["stageTimestamps"]
            schedule = {
                "confirmed": now_dt,
                "quality_check": datetime.fromisoformat(st["quality_check"]),
                "out_for_delivery": datetime.fromisoformat(st["out_for_delivery"]),
                "delivered": datetime.fromisoformat(st["delivered"]),
            }
        else:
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
            "bookedEndDateIso": payload.endDate,
            "days": quote["days"],
            "dailyRate": int(product.get("pricePerDay") or 0),
            "pricePerDay": int(product.get("pricePerDay") or 0),
            "pricePerWeek": int(product.get("pricePerWeek") or (int(product.get("pricePerDay") or 0) * 6)),
            "pricePerMonth": int(product.get("pricePerMonth") or (int(product.get("pricePerDay") or 0) * 22)),
            "subtotal": quote["subtotal"],
            "baseSubtotal": quote["baseRent"],
            "taxAmount": quote["taxAmount"],
            "deliveryFee": delivery_fee,
            "discountAmount": quote["discountAmount"],
            "promoCode": quote["promoCode"],
            "escrowAmount": quote["escrowAmount"],
            "totalAmount": total_amount,
            "priceBreakdown": {
                **quote["priceBreakdown"],
                "delivery": delivery_fee,
                "total": total_amount,
            },
            "deliveryEstimate": delivery_estimate,
            "netRentalPayout": quote["netRentalPayout"],
            "platformCommission": quote["platformCommission"],
            "stage": stage,
            "courierName": "Assigned upon dispatch",
            "courierEtaMins": 30,
            "courierRating": 4.9,
            "timeline": ["booked"] + (["confirmed"] if instant else []),
            "statusTimeline": status_timeline,
            "plannedTimeline": {k: v.isoformat() for k, v in schedule.items()},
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
    safe_sync_booking_analytics(booking_id)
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
        current_stage = str(booking.get("stage") or "")
        if current_stage not in CANCELLABLE_STAGES:
            raise HTTPException(
                status_code=400,
                detail="Booking cannot be cancelled once delivered, completed, or already cancelled.",
            )
        reason = (payload.reason or "Cancelled by renter").strip()

        if not get_settings().demo_mode:
            db = get_db()
            b_ref = db.collection("bookings").document(booking_id)
            tx = db.transaction()

            @fb_firestore.transactional
            def _txn_cancel(transaction):
                snap = b_ref.get(transaction=transaction)
                if not snap.exists:
                    raise HTTPException(status_code=404, detail="Booking not found")
                latest = snap.to_dict() or {}
                stage_now = str(latest.get("stage") or "")
                if stage_now not in CANCELLABLE_STAGES:
                    raise HTTPException(
                        status_code=409,
                        detail=f"Order already moved to '{stage_now}' and can no longer be cancelled.",
                    )
                tl = list(latest.get("timeline") or [])
                if "cancelled" not in tl:
                    tl.append("cancelled")
                stl = dict(latest.get("statusTimeline") or {})
                stl["cancelled"] = now
                tsteps = build_tracking_steps_from_timeline(
                    stage="cancelled",
                    status_timeline=stl,
                    cancellation_reason=reason,
                )
                transaction.update(
                    b_ref,
                    {
                        "stage": "cancelled",
                        "cancellationReason": reason,
                        "cancellationFee": 0,
                        "timeline": tl,
                        "statusTimeline": stl,
                        "trackingSteps": tsteps,
                        "updatedAt": now,
                    },
                )
                return {**latest, "id": booking_id}

            booking = _txn_cancel(tx)
            store.invalidate_cache("col:bookings")
            store.invalidate_cache(f"doc:bookings:{booking_id}")

        status_timeline["cancelled"] = now
        if "cancelled" not in timeline:
            timeline.append("cancelled")
        refund_info = _initiate_cancel_refund(booking, reason)
        updates["stage"] = "cancelled"
        updates["cancellationReason"] = reason
        updates["cancellationFee"] = 0
        updates["statusTimeline"] = status_timeline
        updates["refundStatus"] = refund_info["refundStatus"]
        updates["refundAmount"] = refund_info["refundAmount"]
        if refund_info["refundId"]:
            updates["refundId"] = refund_info["refundId"]
        _release_product_dates(booking)
        create_and_push_notification(
            recipient_uid=str(booking["providerId"]),
            target_role="provider",
            category="bookingRequest",
            title="Booking Cancelled",
            body=f"Order {booking['orderCode']} was cancelled by {booking['userName']}. Reason: {reason}.",
            target_route="/orders",
            ref_id=booking_id,
            event_type="provider_booking_cancelled",
        )
        create_and_push_notification(
            recipient_uid=str(booking["userId"]),
            target_role="user",
            category="refund",
            title="Order Cancelled",
            body=(
                f"Order {booking['orderCode']} cancelled (₹0 fee). "
                + (
                    f"Refund of ₹{refund_info['refundAmount']:,} initiated."
                    if refund_info["refundStatus"] == "refund_initiated"
                    else (
                        f"Refund of ₹{refund_info['refundAmount']:,} queued for processing."
                        if refund_info["refundStatus"] == "refund_pending"
                        else "No payment refund required."
                    )
                )
            ),
            target_route=f"/tracking/{booking_id}",
            ref_id=booking_id,
            event_type="order_cancelled",
        )
        store.add_audit(
            f"Booking {booking.get('orderCode', booking_id)} cancelled ({reason}) • refund: {refund_info['refundStatus']}"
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
                event_type="booking_confirmed",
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
                event_type="provider_rejected",
            )
        elif action in ("quality_check", "out_for_delivery", "handover_verify"):
            start_iso = str(booking.get("startDateIso") or "").strip()[:10]
            if start_iso:
                from datetime import date as _date
                try:
                    start_d = _date.fromisoformat(start_iso)
                    today_d = datetime.now(timezone(timedelta(hours=5, minutes=30))).date()
                    if today_d < start_d:
                        raise HTTPException(
                            status_code=409,
                            detail=f"Delivery is scheduled for {start_iso}. Actions are enabled from the booking start date.",
                        )
                except ValueError:
                    pass

            if action == "quality_check":
                updates["stage"] = "qr_verified"
                updates["deliveryScheduled"] = False
                status_timeline["quality_check"] = now
                if "qr_verified" not in timeline:
                    timeline.append("qr_verified")
            elif action == "out_for_delivery":
                updates["stage"] = "out_for_delivery"
                updates["deliveryScheduled"] = False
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
                    event_type="out_for_delivery",
                )
            elif action == "handover_verify":
                expected_otp = str(booking.get("handoverOtpCode", "")).strip()
                if expected_otp and (not payload.otp or not hmac.compare_digest(payload.otp.strip(), expected_otp)):
                    raise HTTPException(status_code=400, detail="Valid 4-digit handover OTP is required.")
                updates["stage"] = "in_use"
                updates["deliveryScheduled"] = False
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
                    event_type="delivered",
                )
        elif action == "complete_return":
            if str(booking.get("stage", "")).lower() == "completed":
                raise HTTPException(status_code=409, detail="Return has already been completed and settled.")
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
    safe_sync_booking_analytics(booking_id)
    return updated


@router.post("/{booking_id}/extend")
def extend_booking(
    booking_id: str,
    payload: BookingExtendRequest,
    caller: Dict = Depends(verify_user_token),
):
    """Extend an active rental end date after verifying availability and recomputing pricing."""
    booking = store.get_doc("bookings", booking_id)
    if not booking:
        raise HTTPException(status_code=404, detail="Booking not found")
    uid = caller["uid"]
    is_admin = caller.get("admin") is True or caller.get("role") in ALLOWED_ADMIN_ROLES
    if not (is_admin or uid == booking.get("userId")):
        raise HTTPException(status_code=403, detail="Only the renter or admin can extend this booking")
    if not is_admin:
        store.assert_not_in_maintenance()
    if booking.get("stage") in ("cancelled", "completed", "returned"):
        raise HTTPException(status_code=400, detail="Cannot extend a cancelled or completed booking.")

    current_end_iso = str(booking.get("endDateIso") or "")[:10]
    start_iso = str(booking.get("startDateIso") or "")[:10]
    if not current_end_iso or not start_iso:
        raise HTTPException(status_code=400, detail="Booking dates are missing.")
    if payload.newEndDate <= current_end_iso:
        raise HTTPException(status_code=400, detail="New end date must be after the current end date.")

    product_id = str(booking.get("productId") or "")
    product = store.get_doc("products", product_id)
    if not product:
        raise HTTPException(status_code=404, detail="Product not found")

    next_day = (datetime.strptime(current_end_iso, "%Y-%m-%d") + timedelta(days=1)).strftime("%Y-%m-%d")
    extra_dates = enumerate_dates_iso(next_day, payload.newEndDate)
    blocked = set(product.get("blockedDates") or [])
    conflict_blocked = [d for d in extra_dates if d in blocked]
    if conflict_blocked:
        raise HTTPException(
            status_code=409,
            detail=f"Product is unavailable on: {', '.join(conflict_blocked[:5])}",
        )

    stock = max(1, int(product.get("stock", 1)))
    qty = max(1, int(booking.get("quantity", 1)))
    for other in store.list_collection("bookings"):
        if other.get("id") == booking_id:
            continue
        if other.get("productId") != product_id or other.get("stage") not in ACTIVE_CONFLICT_STAGES:
            continue
        o_start = str(other.get("startDateIso") or "")
        o_end = str(other.get("endDateIso") or o_start)
        if o_start and dates_overlap(next_day, payload.newEndDate, o_start, o_end):
            if int(other.get("quantity", 1)) + qty > stock:
                raise HTTPException(
                    status_code=409,
                    detail="Selected extra dates are already booked by another renter.",
                )

    gst_rate, commission_pct, user_service_fee = _get_pricing_rules(str(booking.get("providerId", "")))
    quote = calculate_booking_quote(
        product=product,
        plan_type="days",
        start_date_iso=start_iso,
        end_date_iso=payload.newEndDate,
        quantity=qty,
        gst_rate_pct=gst_rate,
        commission_pct=commission_pct,
        user_service_fee_pct=user_service_fee,
        promo=None,
    )
    old_total = int(booking.get("totalAmount") or 0)
    extra_amount = max(0, int(quote["totalAmount"]) - old_total)
    now = now_iso()

    updated = store.update_doc(
        "bookings",
        booking_id,
        {
            "endDateIso": payload.newEndDate,
            "endDate": _format_display_date(payload.newEndDate),
            "days": quote["days"],
            "planType": quote["planType"],
            "durationUnits": quote["durationUnits"],
            "subtotal": quote["subtotal"],
            "baseSubtotal": quote["baseRent"],
            "taxAmount": quote["taxAmount"],
            "totalAmount": quote["totalAmount"],
            "priceBreakdown": quote["priceBreakdown"],
            "extensionExtraAmount": extra_amount,
            "updatedAt": now,
        },
    )
    existing_booked = list(product.get("bookedDates") or [])
    store.update_doc(
        "products",
        product_id,
        {"bookedDates": sorted(set(existing_booked + extra_dates)), "updatedAt": now},
    )
    create_and_push_notification(
        recipient_uid=str(booking.get("providerId", "")),
        target_role="provider",
        category="bookingRequest",
        title="Rental Extended",
        body=f"{booking.get('userName', 'Renter')} extended {booking.get('orderCode', booking_id)} until {_format_display_date(payload.newEndDate)}.",
        target_route="/orders",
        ref_id=booking_id,
    )
    safe_sync_booking_analytics(booking_id)
    return {**(updated or {}), "extraAmount": extra_amount}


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
    late_fee = max(0, int(booking.get("lateFeeAmount", 0)))
    late_days = max(0, int(booking.get("lateDays", 0)))
    total_deductions = deduction + late_fee
    refund_amount = max(0, escrow - total_deductions)
    amount_due = max(0, total_deductions - escrow)
    provider_id = str(booking.get("providerId", ""))
    base_payout = int(booking.get("netRentalPayout") or booking.get("subtotal") or booking.get("totalAmount") or 0)
    net_payout = base_payout + late_fee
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
            "breakdown": [
                booking.get("productTitle", "Rental"),
                *( [f"Late Fee ({late_days}d) +₹{late_fee:,}"] if late_fee > 0 else [] ),
                f"Deduction ₹{deduction:,}",
            ],
            "netAmount": net_payout,
            "lateFeeAmount": late_fee,
            "lateDays": late_days,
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
        "lateFee": late_fee,
        "lateFeeAmount": late_fee,
        "lateDays": late_days,
        "depositRefunded": refund_amount,
        "depositRefundAmount": refund_amount,
        "amountDue": amount_due,
        "invoiceId": invoice["invoiceNumber"],
    }


def _load_return_policy() -> Dict[str, Any]:
    pub = store.get_doc("app_config", "public") or {}
    legacy_raw = pub.get("returnPolicy") if isinstance(pub.get("returnPolicy"), dict) else {}
    returns_raw = pub.get("returns") if isinstance(pub.get("returns"), dict) else {}
    late_pct = returns_raw.get("lateFeePercent", legacy_raw.get("lateFeePercentOfDailyRate", 50))
    max_late = returns_raw.get("maxLateDays", legacy_raw.get("maxReturnWindowDays", 7))
    return {
        "earlyReturnAllowed": bool(legacy_raw.get("earlyReturnAllowed", True)),
        "earlyReturnRefundPercent": 0,
        "lateFeePercentOfDailyRate": max(0, min(500, int(late_pct or 50))),
        "maxReturnWindowDays": max(1, min(90, int(max_late or 7))),
        "maxLateDays": max(1, min(90, int(max_late or 7))),
        "handoverModes": legacy_raw.get("handoverModes") or ["provider_pickup", "self_handover"],
    }


def compute_return_policy_adjustment(
    *,
    end_date_str: str,
    return_date_str: str,
    daily_rate: int,
    policy: Optional[Dict[str, Any]] = None,
) -> Dict[str, Any]:
    """Compute late return fee as % of daily rental rate (default 50%).
    Early returns inside the booked period incur ₹0 fee and ₹0 early refund.
    """
    from datetime import date as _date

    pol = policy or _load_return_policy()
    safe_rate = max(0, int(daily_rate or 0))
    late_pct = int(pol.get("lateFeePercentOfDailyRate", 50))
    try:
        end_d = _date.fromisoformat(str(end_date_str)[:10])
        ret_d = _date.fromisoformat(str(return_date_str)[:10])
    except Exception:
        return {
            "daysDelta": 0,
            "lateDays": 0,
            "isEarly": False,
            "isLate": False,
            "earlyRefundAmount": 0,
            "lateFeeAmount": 0,
            "dailyRate": safe_rate,
            "lateFeePercentOfDailyRate": late_pct,
            "earlyReturnRefundPercent": 0,
        }

    delta = (ret_d - end_d).days
    is_early = delta < 0
    is_late = delta > 0
    late_days = max(0, delta)
    late_fee = int(round(late_days * safe_rate * (late_pct / 100.0))) if is_late else 0

    return {
        "daysDelta": delta,
        "lateDays": late_days,
        "isEarly": is_early,
        "isLate": is_late,
        "earlyRefundAmount": 0,
        "lateFeeAmount": late_fee,
        "dailyRate": safe_rate,
        "lateFeePercentOfDailyRate": late_pct,
        "earlyReturnRefundPercent": 0,
    }


def _booking_daily_rate(booking: Dict[str, Any]) -> int:
    for key in ("dailyPrice", "dailyRate", "pricePerDay"):
        val = booking.get(key)
        if val is not None:
            try:
                num = int(round(float(val)))
                if num > 0:
                    return num
            except Exception:
                pass
    days = max(1, int(booking.get("days") or booking.get("durationUnits") or 1))
    subtotal = int(round(float(booking.get("subtotal") or booking.get("rentalAmount") or booking.get("totalAmount") or 0)))
    return max(0, subtotal // days)


def _contact_phone_visible_for_stage(stage: str, role: str) -> bool:
    s = str(stage or "").lower()
    if s in ("cancelled", "completed", "returned"):
        return False
    if role == "provider":
        # Provider sees renter's phone only after order is confirmed.
        return s not in ("requested", "pending")
    # Renter sees provider's phone while order is active.
    return s in (
        "requested",
        "confirmed",
        "qr_verified",
        "pending_handover",
        "out_for_delivery",
        "in_transit",
        "in_use",
        "overdue",
        "return_requested",
        "return_inspection",
    )


@router.get("/{booking_id}/contact")
def get_booking_contact(
    booking_id: str,
    caller: Dict = Depends(verify_user_token),
):
    """Privacy-scoped order contact card (provider for renter, renter for provider).

    Never exposes the provider's exact address. Phone numbers are returned ONLY
    to participants of this booking while active (hidden once cancelled/completed).
    """
    booking = store.get_doc("bookings", booking_id)
    if not booking:
        raise HTTPException(status_code=404, detail="Booking not found")
    uid = caller["uid"]
    is_admin = caller.get("admin") is True or caller.get("role") in ALLOWED_ADMIN_ROLES
    is_renter = uid == booking.get("userId")
    is_provider = uid == booking.get("providerId")
    if not (is_admin or is_renter or is_provider):
        raise HTTPException(status_code=403, detail="Not authorized to access this order's contact info")

    stage = str(booking.get("stage") or "confirmed").lower()
    provider_id = str(booking.get("providerId") or "")
    renter_id = str(booking.get("userId") or "")

    provider_doc = store.get_doc("providers", provider_id) if provider_id else None
    provider_user = store.get_doc("users", provider_id) if provider_id else None
    renter_user = store.get_doc("users", renter_id) if renter_id else None

    provider_name = str(
        (provider_doc or {}).get("businessName")
        or (provider_doc or {}).get("ownerName")
        or booking.get("providerName")
        or "Rentiq Provider"
    ).strip()
    provider_avatar = str(
        (provider_doc or {}).get("avatarUrl")
        or (provider_user or {}).get("avatar")
        or ""
    ).strip()
    raw_rating = (provider_doc or {}).get("rating") or booking.get("providerRating")
    provider_rating = float(raw_rating) if raw_rating not in (None, "", 0, 0.0) else None

    show_provider_phone = is_admin or (
        is_renter and _contact_phone_visible_for_stage(stage, "renter")
    )
    provider_phone = ""
    if show_provider_phone:
        provider_phone = str(
            (provider_doc or {}).get("phone")
            or (provider_doc or {}).get("contactPhone")
            or (provider_user or {}).get("phone")
            or booking.get("providerPhone")
            or ""
        ).strip()

    show_renter_phone = is_admin or (
        is_provider and _contact_phone_visible_for_stage(stage, "provider")
    )
    renter_phone = ""
    if show_renter_phone:
        renter_phone = str(
            (renter_user or {}).get("phone")
            or booking.get("userPhone")
            or ""
        ).strip()

    return {
        "bookingId": booking_id,
        "stage": stage,
        "providerId": provider_id,
        "providerName": provider_name,
        "providerAvatar": provider_avatar,
        "providerRating": provider_rating,
        "providerPhone": provider_phone,
        "phoneVisible": bool(provider_phone) if is_renter else bool(renter_phone),
        "renterId": renter_id,
        "renterName": str((renter_user or {}).get("name") or booking.get("userName") or "Renter"),
        "renterPhone": renter_phone,
    }


@router.get("/{booking_id}/notifications")
def list_booking_notifications(
    booking_id: str,
    _admin: Dict = Depends(verify_admin_token),
):
    """Admin debugging endpoint listing all notifications sent for an order."""
    all_notifs = store.list_collection("notifications", limit=300, order_by_desc="createdAt")
    matched = [
        n for n in all_notifs
        if str(n.get("bookingId") or n.get("refId") or "") == str(booking_id)
    ]
    matched.sort(key=lambda x: str(x.get("createdAt", "")), reverse=True)
    return {"bookingId": booking_id, "items": matched, "count": len(matched)}


class ReturnRequestPayload(BaseModel):
    returnDate: str = Field(..., pattern="^\\d{4}-\\d{2}-\\d{2}$")
    returnTimeSlot: Optional[str] = "10:00 AM - 02:00 PM"
    returnMode: str = Field(default="provider_pickup", pattern="^(provider_pickup|self_handover)$")
    reason: Optional[str] = ""
    conditionNotes: Optional[str] = ""


class ReturnActionPayload(BaseModel):
    action: str = Field(..., pattern="^(schedule_pickup|start_pickup|mark_received|inspect|complete)$")
    pickupDate: Optional[str] = None
    condition: Optional[str] = Field(default="ok", pattern="^(ok|damaged)$")
    notes: Optional[str] = ""
    damageDeduction: int = Field(default=0, ge=0)
    returnPhotos: Optional[List[str]] = None


@router.post("/{booking_id}/return-request")
def create_return_request(
    booking_id: str,
    payload: ReturnRequestPayload,
    caller: Dict = Depends(verify_user_token),
):
    """Renter requests product return; server enforces policy and calculates early/late adjustment."""
    booking = store.get_doc("bookings", booking_id)
    if not booking:
        raise HTTPException(status_code=404, detail="Booking not found")
    uid = caller["uid"]
    is_admin = caller.get("admin") is True or caller.get("role") in ALLOWED_ADMIN_ROLES
    if not (is_admin or uid == booking.get("userId")):
        raise HTTPException(status_code=403, detail="Only the renter can request a return")

    current_stage = str(booking.get("stage") or "").lower()
    if current_stage not in ("in_use", "overdue"):
        raise HTTPException(
            status_code=409,
            detail=f"Return cannot be requested while order is '{current_stage}'.",
        )

    policy = _load_return_policy()
    start_date_str = str(booking.get("startDateIso") or booking.get("startDate") or "")[:10]
    if start_date_str and payload.returnDate < start_date_str:
        raise HTTPException(
            status_code=400,
            detail=f"Return date cannot be before the delivery date ({start_date_str}).",
        )
    # Always preserve the original booked end date when computing late fees.
    booked_end_date_str = str(
        booking.get("bookedEndDateIso")
        or booking.get("endDateIso")
        or booking.get("endDate")
        or ""
    )[:10]
    max_window_days = int(policy.get("maxReturnWindowDays", 15))
    if booked_end_date_str:
        from datetime import date as _date
        try:
            end_d = _date.fromisoformat(booked_end_date_str)
            ret_d = _date.fromisoformat(payload.returnDate)
            if (ret_d - end_d).days > max_window_days:
                raise HTTPException(
                    status_code=400,
                    detail=f"Return date must be within {max_window_days} days after the booked end date ({booked_end_date_str}).",
                )
        except ValueError:
            pass
    daily_rate = _booking_daily_rate(booking)
    adj = compute_return_policy_adjustment(
        end_date_str=booked_end_date_str,
        return_date_str=payload.returnDate,
        daily_rate=daily_rate,
        policy=policy,
    )

    now = now_iso()
    return_tl = dict(booking.get("returnTimeline") or {})
    return_tl["requested"] = now
    timeline = list(booking.get("timeline") or [])
    if "return_requested" not in timeline:
        timeline.append("return_requested")

    updates = {
        "stage": "return_requested",
        "bookedEndDateIso": booked_end_date_str,
        "returnDate": payload.returnDate,
        "returnTimeSlot": payload.returnTimeSlot or "10:00 AM - 02:00 PM",
        "returnMode": payload.returnMode,
        "returnReason": (payload.reason or "").strip(),
        "returnNotes": (payload.conditionNotes or "").strip(),
        "returnAdjustment": adj,
        "lateDays": adj["lateDays"],
        "lateFeeAmount": adj["lateFeeAmount"],
        "earlyReturnRefundAmount": 0,
        "returnTimeline": return_tl,
        "timeline": timeline,
        "updatedAt": now,
    }
    updated = store.update_doc("bookings", booking_id, updates) or {**booking, **updates}

    from app.services.notifications_service import notify as _notify

    data = {
        "orderCode": str(booking.get("orderCode") or booking_id),
        "productTitle": str(booking.get("productTitle") or "Rental"),
        "date": payload.returnDate,
    }
    _notify(str(booking["userId"]), "return_requested", data=data, target_role="user", booking_id=booking_id)
    _notify(str(booking["providerId"]), "provider_return_requested", data=data, target_role="provider", booking_id=booking_id)
    store.add_audit(f"Return requested for {data['orderCode']} ({payload.returnMode})")
    return updated


@router.post("/{booking_id}/return-action")
def handle_return_action(
    booking_id: str,
    payload: ReturnActionPayload,
    caller: Dict = Depends(verify_user_token),
):
    """Provider/Admin advances return workflow: schedule -> received -> inspect -> complete."""
    booking = store.get_doc("bookings", booking_id)
    if not booking:
        raise HTTPException(status_code=404, detail="Booking not found")
    uid = caller["uid"]
    is_admin = caller.get("admin") is True or caller.get("role") in ALLOWED_ADMIN_ROLES
    if not (is_admin or uid == booking.get("providerId")):
        raise HTTPException(status_code=403, detail="Only provider or admin can update return progress")

    current_stage = str(booking.get("stage") or "").lower()
    if current_stage in ("cancelled", "completed", "returned"):
        raise HTTPException(
            status_code=409,
            detail=f"Order is already '{current_stage}'.",
        )

    from app.services.notifications_service import notify as _notify

    now = now_iso()
    return_tl = dict(booking.get("returnTimeline") or {})
    order_code = str(booking.get("orderCode") or booking_id)
    product_title = str(booking.get("productTitle") or "Rental")
    data = {"orderCode": order_code, "productTitle": product_title, "date": payload.pickupDate or str(booking.get("returnDate") or "")}
    updates: Dict[str, Any] = {"updatedAt": now}

    if payload.action == "schedule_pickup":
        return_tl["pickup_scheduled"] = now
        updates.update({
            "stage": "pickup_scheduled",
            "returnPickupDate": payload.pickupDate or booking.get("returnDate"),
            "returnTimeline": return_tl,
        })
        _notify(str(booking["userId"]), "return_pickup_scheduled", data=data, target_role="user", booking_id=booking_id)
    elif payload.action == "start_pickup":
        if str(booking.get("returnMode") or "provider_pickup") == "self_handover":
            raise HTTPException(
                status_code=400,
                detail="Pickup tracking is only available for Provider pickup returns.",
            )
        return_tl["pickup_started"] = now
        updates.update({
            "stage": "pickup_started",
            "returnTimeline": return_tl,
        })
        _notify(
            str(booking["userId"]),
            "return_pickup_scheduled",
            data=data,
            target_role="user",
            booking_id=booking_id,
            dedupe_key=f"{booking_id}:pickup_started:{booking['userId']}",
            title_override="Return Pickup Started",
            body_override=f"The provider has started pickup for order {order_code}.",
        )
    elif payload.action == "mark_received":
        return_tl["picked_up"] = now
        updates.update({
            "stage": "picked_up",
            "returnTimeline": return_tl,
        })
        _notify(str(booking["userId"]), "return_picked_up", data=data, target_role="user", booking_id=booking_id)
        _notify(str(booking["providerId"]), "provider_return_received", data=data, target_role="provider", booking_id=booking_id)
    elif payload.action == "inspect":
        return_tl["inspected"] = now
        updates.update({
            "stage": "return_inspection",
            "returnCondition": payload.condition or "ok",
            "returnInspectionNotes": (payload.notes or "").strip(),
            "returnPhotos": list(payload.returnPhotos or booking.get("returnPhotos") or []),
            "damageDeduction": max(0, int(payload.damageDeduction or 0)),
            "returnTimeline": return_tl,
        })
    elif payload.action == "complete":
        return_tl["inspected"] = return_tl.get("inspected") or now
        return_tl["completed"] = now
        return_tl["deposit_refunded"] = now
        settlement = _complete_return_settlement(
            booking=booking,
            condition=str(payload.condition or booking.get("returnCondition") or "ok"),
            damage_deduction=max(0, int(payload.damageDeduction or booking.get("damageDeduction") or 0)),
            return_photos=list(payload.returnPhotos or booking.get("returnPhotos") or []),
        )
        updates = {
            **updates,
            **settlement,
            "returnInspectionNotes": (payload.notes or booking.get("returnInspectionNotes") or "").strip(),
            "returnTimeline": return_tl,
        }
        _notify(str(booking["userId"]), "returned", data=data, target_role="user", booking_id=booking_id)
        _notify(str(booking["userId"]), "deposit_refunded", data=data, target_role="user", booking_id=booking_id)

    updated = store.update_doc("bookings", booking_id, updates)
    safe_sync_booking_analytics(booking_id)
    return updated or {**booking, **updates}


@router.post("/internal/advance-tracking")
def cron_advance_tracking(
    x_cron_secret: str | None = Header(default=None),
):
    """Scheduled cron endpoint to advance active order tracking statuses (fail-closed)."""
    expected = get_settings().cron_secret.strip()
    if not expected or not hmac.compare_digest((x_cron_secret or "").strip(), expected):
        raise HTTPException(status_code=403, detail="Invalid or unconfigured cron secret")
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
    user_id: str = Query(default="", alias="userId"),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=10, ge=1, le=50),
    _admin: Dict = Depends(verify_admin_token),
):
    all_bookings = list(filter_by_month(store.list_collection("bookings"), month))
    items = list(all_bookings)
    if user_id.strip():
        target_uid = user_id.strip()
        items = [b for b in items if str(b.get("userId", "")).strip() == target_uid]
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
    safe_sync_booking_analytics(booking_id)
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
        order_label = booking.get("orderCode") or booking.get("orderId") or booking.get("id") or booking_id
        store.add_audit(f"Admin overrode QR handover for {order_label}")
    elif payload.action == "reassign_courier":
        order_label = booking.get("orderCode") or booking.get("orderId") or booking.get("id") or booking_id
        updates["courierName"] = payload.courierName or "Vikram Singh"
        store.add_audit(f"Reassigned courier for {order_label} to {updates['courierName']}")
    elif payload.action == "extend_dates":
        order_label = booking.get("orderCode") or booking.get("orderId") or booking.get("id") or booking_id
        extra = payload.extendDays or 2
        updates["days"] = int(booking.get("days", 1)) + extra
        store.add_audit(f"Extended {order_label} by {extra} days")
    elif payload.action == "force_cancel":
        order_label = booking.get("orderCode") or booking.get("orderId") or booking.get("id") or booking_id
        if "cancelled" not in timeline:
            timeline.append("cancelled")
        updates.update({"stage": "cancelled", "timeline": timeline})
        store.add_audit(f"Force cancelled & refunded {order_label}")

    updated = store.update_doc("bookings", booking_id, updates)
    safe_sync_booking_analytics(booking_id)
    return updated
