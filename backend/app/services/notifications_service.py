import hashlib
import logging
import re
from typing import Any, Dict, List, Optional

from app.core.config import get_settings
from app.core.firebase import get_messaging
from app.services.store import now_iso, store

logger = logging.getLogger("rentiq.notifications")

# Safe default templates (editable in Firestore `app_config/notificationTemplates`).
# Lock-screen safe: NO addresses, NO phone numbers, NO bank transfer amounts.
DEFAULT_NOTIFICATION_TEMPLATES: Dict[str, Dict[str, str]] = {
    # --- Renter events ---
    "order_placed": {
        "channel": "orders",
        "category": "booking",
        "title": "Order Placed",
        "body": "Your request for {productTitle} ({orderCode}) has been placed.",
    },
    "booking_confirmed": {
        "channel": "orders",
        "category": "booking",
        "title": "Booking Confirmed",
        "body": "{productTitle} ({orderCode}) is confirmed and being prepared.",
    },
    "payment_success": {
        "channel": "orders",
        "category": "booking",
        "title": "Payment Received",
        "body": "Payment confirmed for order {orderCode}.",
    },
    "payment_failed": {
        "channel": "orders",
        "category": "booking",
        "title": "Payment Failed",
        "body": "Payment could not be completed for order {orderCode}. Please retry.",
    },
    "provider_accepted": {
        "channel": "orders",
        "category": "booking",
        "title": "Order Accepted",
        "body": "Your rental {orderCode} has been accepted by the provider.",
    },
    "provider_rejected": {
        "channel": "orders",
        "category": "booking",
        "title": "Order Declined",
        "body": "Your request for {productTitle} could not be accepted. Any hold will be refunded.",
    },
    "quality_check_completed": {
        "channel": "orders",
        "category": "delivery",
        "title": "Quality Check Passed",
        "body": "Order {orderCode} passed quality inspection.",
    },
    "out_for_delivery": {
        "channel": "orders",
        "category": "delivery",
        "title": "Out for Delivery",
        "body": "Order {orderCode} is on its way!",
    },
    "delivered": {
        "channel": "orders",
        "category": "delivery",
        "title": "Delivered",
        "body": "Order {orderCode} has been delivered. Enjoy your rental!",
    },
    "return_due_in_1_day": {
        "channel": "orders",
        "category": "delivery",
        "title": "Return Reminder",
        "body": "Reminder: {productTitle} ({orderCode}) is due back tomorrow ({date}).",
    },
    "return_due_today": {
        "channel": "orders",
        "category": "delivery",
        "title": "Return Due Today",
        "body": "Please arrange return for {productTitle} ({orderCode}) today.",
    },
    "return_overdue": {
        "channel": "orders",
        "category": "delivery",
        "title": "Return Overdue",
        "body": "Your rental {orderCode} is overdue. Please request return to avoid extra fees.",
    },
    "return_requested": {
        "channel": "orders",
        "category": "delivery",
        "title": "Return Requested",
        "body": "Return request submitted for order {orderCode}.",
    },
    "return_pickup_scheduled": {
        "channel": "orders",
        "category": "delivery",
        "title": "Return Scheduled",
        "body": "Return handover for order {orderCode} is scheduled for {date}.",
    },
    "return_picked_up": {
        "channel": "orders",
        "category": "delivery",
        "title": "Item Received for Inspection",
        "body": "Order {orderCode} has been received and is being inspected.",
    },
    "returned": {
        "channel": "orders",
        "category": "delivery",
        "title": "Return Completed",
        "body": "Return for order {orderCode} is complete. Thank you for renting with Rentiq!",
    },
    "deposit_refunded": {
        "channel": "orders",
        "category": "refund",
        "title": "Deposit Refund Update",
        "body": "Security deposit refund for order {orderCode} has been initiated.",
    },
    "order_cancelled": {
        "channel": "orders",
        "category": "refund",
        "title": "Order Cancelled",
        "body": "Order {orderCode} has been cancelled.",
    },
    "order_cancelled_by_provider": {
        "channel": "orders",
        "category": "refund",
        "title": "Order Cancelled by Provider",
        "body": "Order {orderCode} was cancelled by the provider. Any eligible refund will be processed.",
    },
    "order_cancelled_by_system": {
        "channel": "orders",
        "category": "refund",
        "title": "Order Cancelled",
        "body": "Order {orderCode} was automatically cancelled.",
    },
    "refund_initiated": {
        "channel": "orders",
        "category": "refund",
        "title": "Refund Initiated",
        "body": "Your refund for order {orderCode} has been initiated.",
    },
    "refund_completed": {
        "channel": "orders",
        "category": "refund",
        "title": "Refund Completed",
        "body": "Your refund for order {orderCode} is complete.",
    },
    "rental_extended": {
        "channel": "orders",
        "category": "booking",
        "title": "Rental Extended",
        "body": "Order {orderCode} is now extended until {date}.",
    },
    "kyc_status_changed": {
        "channel": "account",
        "category": "booking",
        "title": "KYC Status Update",
        "body": "Your verification status is now: {status}.",
    },
    "ticket_updated": {
        "channel": "account",
        "category": "booking",
        "title": "Support Ticket Update",
        "body": "Your support ticket {orderCode} has a new update.",
    },
    "new_chat_message": {
        "channel": "chat",
        "category": "booking",
        "title": "New Message",
        "body": "You have a new message about {productTitle}.",
    },
    "wallet_refund_update": {
        "channel": "account",
        "category": "refund",
        "title": "Refund Update",
        "body": "There is a new update on your Rentiq refund status.",
    },
    # --- Provider events ---
    "provider_new_booking": {
        "channel": "orders",
        "category": "bookingRequest",
        "title": "New Booking Request",
        "body": "New rental request received for {productTitle} ({orderCode}).",
    },
    "provider_booking_cancelled": {
        "channel": "orders",
        "category": "bookingRequest",
        "title": "Booking Cancelled",
        "body": "Order {orderCode} was cancelled by the renter.",
    },
    "provider_payment_received": {
        "channel": "orders",
        "category": "paymentReceived",
        "title": "Payment Received",
        "body": "Payment confirmed for rental order {orderCode}.",
    },
    "provider_stage_changed": {
        "channel": "orders",
        "category": "bookingRequest",
        "title": "Order Stage Updated",
        "body": "Order {orderCode} moved to {status}.",
    },
    "provider_return_requested": {
        "channel": "orders",
        "category": "bookingRequest",
        "title": "Return Requested",
        "body": "Renter requested return for {productTitle} ({orderCode}).",
    },
    "provider_return_received": {
        "channel": "orders",
        "category": "bookingRequest",
        "title": "Return Received",
        "body": "Order {orderCode} return has been received for inspection.",
    },
    "provider_return_overdue": {
        "channel": "orders",
        "category": "bookingRequest",
        "title": "Return Overdue",
        "body": "Order {orderCode} is past its return date.",
    },
    "provider_new_review": {
        "channel": "account",
        "category": "reviewReceived",
        "title": "New Review Received",
        "body": "A renter reviewed {productTitle}.",
    },
    "provider_withdrawal_update": {
        "channel": "account",
        "category": "withdrawalUpdate",
        "title": "Withdrawal Update",
        "body": "Your payout request status is now: {status}.",
    },
    "provider_product_status": {
        "channel": "account",
        "category": "productApproved",
        "title": "Listing Update",
        "body": "Your listing {productTitle} status is now: {status}.",
    },
    "provider_stock_alert": {
        "channel": "account",
        "category": "bookingRequest",
        "title": "High demand expected",
        "body": "High demand expected for {productTitle} in {date}. Consider adding more units.",
    },
}

CHANNEL_IDS = {
    "orders": "rentiq_orders",
    "chat": "rentiq_chat",
    "account": "rentiq_account",
    "promotions": "rentiq_promotions",
}

PREF_KEY_BY_CHANNEL = {
    "orders": "orders",
    "chat": "chat",
    "account": "account",
    "promotions": "promotions",
}

_PHONE_RE = re.compile(r"(?:\+?91[\s-]?)?[6-9]\d{9}")
_EMAIL_RE = re.compile(r"[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}")


def sanitize_push_text(text: str) -> str:
    """Strip sensitive PII (phone numbers, emails) before sending lock-screen push text."""
    cleaned = _PHONE_RE.sub("[number]", str(text or ""))
    cleaned = _EMAIL_RE.sub("[email]", cleaned)
    return cleaned.strip()[:220]


def make_dedupe_key(booking_id: str, event_type: str, recipient_uid: str) -> str:
    base = (booking_id or "global").strip()
    ev = (event_type or "generic").strip().lower()
    uid = (recipient_uid or "").strip()
    return f"{base}:{ev}:{uid}"


def _dedupe_doc_id(dedupe_key: str) -> str:
    digest = hashlib.sha256(dedupe_key.encode("utf-8")).hexdigest()[:24]
    return f"evt_{digest}"


def load_notification_templates() -> Dict[str, Dict[str, str]]:
    """Merge Firestore `app_config/notificationTemplates` overrides over safe defaults."""
    merged = {k: dict(v) for k, v in DEFAULT_NOTIFICATION_TEMPLATES.items()}
    try:
        doc = store.get_doc("app_config", "notificationTemplates") or {}
        raw_templates = doc.get("templates") if isinstance(doc.get("templates"), dict) else doc
        for key, val in (raw_templates or {}).items():
            if not isinstance(val, dict):
                continue
            base = dict(merged.get(key, {"channel": "orders", "category": "booking", "title": "", "body": ""}))
            if val.get("title"):
                base["title"] = str(val["title"])
            if val.get("body"):
                base["body"] = str(val["body"])
            if val.get("channel") in CHANNEL_IDS:
                base["channel"] = str(val["channel"])
            if val.get("category"):
                base["category"] = str(val["category"])
            merged[key] = base
    except Exception:
        pass
    return merged


def render_template(template: str, data: Dict[str, Any]) -> str:
    """Safe placeholder renderer that never raises on missing keys."""
    def _replace(match: re.Match[str]) -> str:
        key = match.group(1)
        val = data.get(key)
        return str(val).strip() if val is not None and str(val).strip() else ""

    rendered = re.sub(r"\{([a-zA-Z0-9_]+)\}", _replace, str(template or ""))
    return re.sub(r"\s{2,}", " ", rendered).strip()


def is_user_opted_in(user_doc: Dict[str, Any], channel: str) -> bool:
    """Respect per-category notification toggles on `users/{uid}` (no SMS option)."""
    prefs = user_doc.get("notificationPrefs") or user_doc.get("notificationSettings") or {}
    if not isinstance(prefs, dict):
        return True
    if prefs.get("pushEnabled") is False:
        return False
    mapping = {
        "orders": ("orderUpdates", "orders", "bookingUpdates", "deliveryUpdates"),
        "chat": ("chatMessages", "chat", "messages"),
        "account": ("accountUpdates", "account", "securityAlerts"),
        "promotions": ("offersPromotions", "promotions", "offers"),
    }
    for key in mapping.get(channel, (channel,)):
        if key in prefs and prefs[key] is False:
            return False
    return True


def _is_permanent_fcm_error(err: Any) -> bool:
    name = type(err).__name__ if err is not None else ""
    text = str(err or "").lower()
    return (
        "unregistered" in name.lower()
        or "senderidmismatch" in name.lower()
        or "invalidargument" in name.lower()
        or "not found" in text
        or "registration token is not a valid" in text
        or "requested entity was not found" in text
    )


def notify(
    user_id: str,
    event_type: str,
    data: Optional[Dict[str, Any]] = None,
    *,
    target_role: str = "user",
    booking_id: Optional[str] = None,
    target_route: str = "",
    dedupe_key: Optional[str] = None,
    send_push: bool = True,
    title_override: Optional[str] = None,
    body_override: Optional[str] = None,
) -> Dict[str, Any]:
    """Canonical idempotent server notification service.

    Writes an in-app notification document and sends an FCM push honoring
    dedupe keys, templates from `app_config/notificationTemplates`, PII safety,
    Android notification channels, and user preference toggles.
    """
    payload = dict(data or {})
    b_id = str(booking_id or payload.get("bookingId") or payload.get("refId") or "").strip()
    d_key = dedupe_key or (make_dedupe_key(b_id, event_type, user_id) if b_id else "")
    doc_id = _dedupe_doc_id(d_key) if d_key else None

    if doc_id:
        existing = store.get_doc("notifications", doc_id)
        if existing:
            logger.info("Skipped duplicate notification dedupeKey=%s", d_key)
            return {**existing, "deduplicated": True}

    templates = load_notification_templates()
    tpl = templates.get(event_type) or {
        "channel": "orders",
        "category": "booking",
        "title": "Rentiq Update",
        "body": "There is a new update on your Rentiq account.",
    }
    channel = str(tpl.get("channel") or "orders")
    category = str(tpl.get("category") or "booking")
    title = sanitize_push_text(title_override or render_template(tpl.get("title", ""), payload) or "Rentiq Update")
    body = sanitize_push_text(body_override or render_template(tpl.get("body", ""), payload))

    user_doc = store.get_doc("users", user_id) or {}
    opted_in = is_user_opted_in(user_doc, channel)
    push_status = "skipped_opt_out" if not opted_in else "pending"

    doc = store.create_doc(
        "notifications",
        {
            "recipientUid": user_id,
            "targetRole": target_role,
            "eventType": event_type,
            "channel": channel,
            "category": category,
            "title": title,
            "body": body,
            "targetRoute": target_route,
            "refId": b_id,
            "bookingId": b_id,
            "dedupeKey": d_key,
            "read": False,
            "dismissed": False,
            "status": "sent",
            "pushStatus": push_status,
            "data": {k: str(v) for k, v in payload.items() if k in ("orderCode", "status", "date", "productTitle", "bookingId")},
            "createdAt": now_iso(),
        },
        doc_id=doc_id,
    )

    if send_push and opted_in and not get_settings().demo_mode:
        push_ok, push_meta = _push_to_uid(
            user_id,
            title=title,
            body=body,
            channel=channel,
            event_type=event_type,
            ref_id=b_id,
        )
        if doc.get("id"):
            store.update_doc(
                "notifications",
                str(doc["id"]),
                {"pushStatus": "sent" if push_ok else push_meta},
            )
            doc["pushStatus"] = "sent" if push_ok else push_meta

    return doc


def create_and_push_notification(
    *,
    recipient_uid: str,
    target_role: str,
    category: str,
    title: str,
    body: str,
    target_route: str,
    ref_id: Optional[str] = None,
    send_push: bool = True,
    event_type: str = "legacy_update",
    dedupe_key: Optional[str] = None,
) -> Dict[str, Any]:
    """Backward-compatible wrapper routing all callers through `notify()`."""
    return notify(
        recipient_uid,
        event_type,
        data={"bookingId": ref_id or ""},
        target_role=target_role,
        booking_id=ref_id,
        target_route=target_route,
        dedupe_key=dedupe_key,
        send_push=send_push,
        title_override=title,
        body_override=body,
    )


def _push_to_uid(
    uid: str,
    *,
    title: str,
    body: str,
    channel: str = "orders",
    event_type: str = "",
    ref_id: Optional[str] = None,
) -> tuple[bool, str]:
    try:
        user = store.get_doc("users", uid) or {}
        tokens: List[str] = [str(t).strip() for t in (user.get("fcmTokens") or []) if str(t).strip()]
        if not tokens:
            return False, "no_tokens"

        channel_id = CHANNEL_IDS.get(channel, "rentiq_orders")
        messaging = get_messaging()
        msg = messaging.MulticastMessage(
            notification=messaging.Notification(
                title=sanitize_push_text(title),
                body=sanitize_push_text(body),
            ),
            # No deep link route in push payload so taps always open normal start screen.
            data={
                "eventType": str(event_type or ""),
                "refId": str(ref_id or ""),
                "channel": channel,
            },
            android=messaging.AndroidConfig(
                priority="high",
                notification=messaging.AndroidNotification(
                    channel_id=channel_id,
                    color="#1844E8",
                    icon="ic_launcher",
                ),
            ),
            apns=messaging.APNSConfig(
                payload=messaging.APNSPayload(
                    aps=messaging.Aps(sound="default", badge=1),
                ),
            ),
            tokens=tokens[:500],
        )
        batch_res = messaging.send_each_for_multicast(msg)
        if batch_res.failure_count > 0:
            cleaned_tokens: List[str] = []
            removed = 0
            for tok, resp in zip(tokens, batch_res.responses):
                if resp.success or not _is_permanent_fcm_error(resp.exception):
                    cleaned_tokens.append(tok)
                else:
                    removed += 1
            if removed > 0:
                store.update_doc("users", uid, {"fcmTokens": cleaned_tokens})
                logger.info("Removed %d invalid FCM token(s) for uid=%s", removed, uid)
        return batch_res.success_count > 0, f"sent:{batch_res.success_count},failed:{batch_res.failure_count}"
    except Exception as exc:
        logger.warning("FCM push failed for uid=%s: %s", uid, exc)
        return False, "error"
