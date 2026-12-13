import logging
from typing import Any, Dict, List, Optional

from app.core.config import get_settings
from app.core.firebase import get_messaging
from app.services.store import now_iso, store

logger = logging.getLogger("rentiq.notifications")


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
) -> Dict[str, Any]:
    """Persist a targeted notification doc in Firestore and dispatch FCM push to user's tokens."""
    doc = store.create_doc(
        "notifications",
        {
            "recipientUid": recipient_uid,
            "targetRole": target_role,
            "category": category,
            "title": title,
            "body": body,
            "targetRoute": target_route,
            "refId": ref_id or "",
            "read": False,
            "dismissed": False,
            "status": "sent",
            "createdAt": now_iso(),
        },
    )

    if send_push and not get_settings().demo_mode:
        _push_to_uid(recipient_uid, title=title, body=body, route=target_route, ref_id=ref_id)

    return doc


def _push_to_uid(
    uid: str,
    *,
    title: str,
    body: str,
    route: str,
    ref_id: Optional[str] = None,
) -> None:
    try:
        user = store.get_doc("users", uid) or {}
        tokens: List[str] = [str(t) for t in (user.get("fcmTokens") or []) if str(t).strip()]
        if not tokens:
            return
        messaging = get_messaging()
        msg = messaging.MulticastMessage(
            notification=messaging.Notification(title=title, body=body),
            data={"route": route, "refId": ref_id or ""},
            tokens=tokens[:500],
        )
        batch_res = messaging.send_each_for_multicast(msg)
        if batch_res.failure_count > 0:
            valid_tokens = [
                tok
                for tok, r in zip(tokens, batch_res.responses)
                if r.success
            ]
            if len(valid_tokens) != len(tokens):
                store.update_doc("users", uid, {"fcmTokens": valid_tokens})
    except Exception as exc:
        logger.warning("FCM push failed for uid=%s: %s", uid, exc)
