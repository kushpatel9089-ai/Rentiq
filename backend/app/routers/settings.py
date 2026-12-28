from typing import Any, Dict
from fastapi import APIRouter, Body, Depends, HTTPException

from app.core.config import get_settings
from app.core.firebase import get_messaging
from app.core.security import require_roles, verify_admin_token
from app.models.schemas import AdminInviteRequest, BroadcastRequest, PlatformControlsUpdate, PromoCreate
from app.services.notifications_service import (
    DEFAULT_NOTIFICATION_TEMPLATES,
    load_notification_templates,
)
from app.services.store import now_iso, store

router = APIRouter(tags=["Settings, Roles, Promos & Broadcast"])


@router.get("/settings/notification-templates")
def get_notification_templates(_admin: Dict = Depends(verify_admin_token)):
    """Return merged notification templates (`app_config/notificationTemplates` over defaults)."""
    return {
        "templates": load_notification_templates(),
        "defaults": DEFAULT_NOTIFICATION_TEMPLATES,
    }


@router.put("/settings/notification-templates")
def update_notification_templates(
    payload: Dict[str, Any] = Body(...),
    admin: Dict = Depends(require_roles(["super_admin"])),
):
    templates = payload.get("templates")
    if not isinstance(templates, dict):
        raise HTTPException(status_code=400, detail="'templates' object is required")
    sanitized: Dict[str, Dict[str, str]] = {}
    for key, val in templates.items():
        if not isinstance(val, dict):
            continue
        title = str(val.get("title") or "").strip()[:120]
        body = str(val.get("body") or "").strip()[:240]
        channel = str(val.get("channel") or "orders").strip().lower()
        if channel not in ("orders", "chat", "account", "promotions"):
            channel = "orders"
        if title or body:
            sanitized[str(key).strip()] = {
                "title": title,
                "body": body,
                "channel": channel,
                "category": str(val.get("category") or "booking").strip(),
            }
    saved = store.set_doc(
        "app_config",
        "notificationTemplates",
        {
            "templates": sanitized,
            "updatedBy": admin.get("name", "Admin"),
            "updatedAt": now_iso(),
        },
        merge=True,
    )
    store.add_audit("Updated notification templates")
    return {"templates": load_notification_templates(), "raw": saved}


@router.get("/settings/public-flags")
def get_public_feature_flags(_admin: Dict = Depends(verify_admin_token)):
    pub = store.get_doc("app_config", "public") or {}
    return {
        "showDemoReviews": bool(pub.get("showDemoReviews", False)),
        "notificationNavigationEnabled": bool(pub.get("notificationNavigationEnabled", False)),
        "returnPolicy": pub.get("returnPolicy") or {
            "earlyReturnAllowed": True,
            "earlyReturnRefundPercent": 0,
            "lateFeePercentOfDailyRate": 50,
            "maxReturnWindowDays": 15,
            "handoverModes": ["provider_pickup", "self_handover"],
        },
    }


@router.put("/settings/public-flags")
def update_public_feature_flags(
    payload: Dict[str, Any] = Body(...),
    _admin: Dict = Depends(require_roles(["super_admin"])),
):
    patch: Dict[str, Any] = {"updatedAt": now_iso()}
    if "showDemoReviews" in payload:
        patch["showDemoReviews"] = bool(payload["showDemoReviews"])
    if "notificationNavigationEnabled" in payload:
        patch["notificationNavigationEnabled"] = bool(payload["notificationNavigationEnabled"])
    if isinstance(payload.get("returnPolicy"), dict):
        rp = payload["returnPolicy"]
        patch["returnPolicy"] = {
            "earlyReturnAllowed": bool(rp.get("earlyReturnAllowed", True)),
            "earlyReturnRefundPercent": max(0, min(100, int(rp.get("earlyReturnRefundPercent", 0) or 0))),
            "lateFeePercentOfDailyRate": max(0, min(500, int(rp.get("lateFeePercentOfDailyRate", 50) or 50))),
            "maxReturnWindowDays": max(1, min(90, int(rp.get("maxReturnWindowDays", 15) or 15))),
            "handoverModes": [
                str(m) for m in (rp.get("handoverModes") or ["provider_pickup", "self_handover"])
                if str(m) in ("provider_pickup", "self_handover")
            ] or ["provider_pickup", "self_handover"],
        }
    store.set_doc("app_config", "public", patch, merge=True)
    store.add_audit("Updated public feature flags & return policy")
    return get_public_feature_flags(_admin)


@router.get("/notifications")
def list_notifications(_admin: Dict = Depends(verify_admin_token)):
    items = store.list_collection("notifications", limit=50, order_by_desc="createdAt")
    items.sort(key=lambda x: str(x.get("createdAt", "")), reverse=True)
    unread = sum(1 for n in items if not n.get("read"))
    return {"items": items, "unreadCount": unread}


@router.patch("/notifications/{notif_id}/read")
def mark_notification_read(notif_id: str, _admin: Dict = Depends(verify_admin_token)):
    updated = store.update_doc("notifications", notif_id, {"read": True})
    if not updated:
        raise HTTPException(status_code=404, detail="Notification not found")
    return updated


@router.post("/notifications/read-all")
def mark_all_notifications_read(_admin: Dict = Depends(verify_admin_token)):
    items = store.list_collection("notifications", limit=100, order_by_desc="createdAt")
    count = 0
    for n in items:
        if not n.get("read"):
            store.update_doc("notifications", n["id"], {"read": True})
            count += 1
    return {"markedRead": count}


@router.get("/settings")
def get_global_settings(_admin: Dict = Depends(verify_admin_token)):
    settings_doc = store.get_doc("settings", "global") or {}
    cols = store.list_collections_parallel(["admins", "promos"])
    logs = store.list_collection("audit_logs", limit=20, order_by_desc="createdAt")
    logs.sort(key=lambda x: str(x.get("createdAt", "")), reverse=True)
    return {
        "settings": settings_doc,
        "admins": cols["admins"],
        "promos": cols["promos"],
        "auditLogs": logs[:20],
    }


@router.patch("/settings/controls")
def update_platform_controls(payload: PlatformControlsUpdate, admin: Dict = Depends(require_roles(["super_admin"]))):
    current = store.get_doc("settings", "global") or {}
    controls = dict(current.get("platformControls", {}))
    updates = {k: v for k, v in payload.model_dump().items() if v is not None}

    doc_patch: Dict = {
        "platformControls": controls,
        "lastModifiedBy": admin.get("name", "Admin"),
        "lastModifiedText": "just now",
    }
    if "heroBanner" in updates:
        incoming_hero = updates.pop("heroBanner") or {}
        merged_hero = dict(current.get("heroBanner") or {})
        merged_hero.update(incoming_hero)
        doc_patch["heroBanner"] = merged_hero
    if "autoHideBelowRating" in updates:
        controls["autoHideBelowRating"] = updates.pop("autoHideBelowRating")

    controls.update(updates)
    result = store.set_doc("settings", "global", doc_patch, merge=True)
    store.sync_public_config()
    store.add_audit("Updated Global Platform Controls")
    return result


@router.post("/admins/invite")
def invite_admin(payload: AdminInviteRequest, _admin: Dict = Depends(require_roles(["super_admin"]))):
    role_labels = {
        "super_admin": "Super Admin",
        "kyc_officer": "KYC Officer",
        "finance_ops": "Finance Ops",
        "support_lead": "Support Lead",
    }
    entry = store.create_doc("admins", {
        "name": payload.name,
        "email": payload.email,
        "role": role_labels[payload.role],
        "userControl": payload.role in ("super_admin", "kyc_officer", "support_lead"),
        "providerKyc": payload.role in ("super_admin", "kyc_officer"),
        "payouts": payload.role in ("super_admin", "finance_ops"),
        "disputes": payload.role in ("super_admin", "finance_ops", "support_lead"),
        "systemSettings": payload.role == "super_admin",
        "status": "Full Access" if payload.role == "super_admin" else "Restricted",
    })
    store.add_audit(f"Invited {payload.name} as {role_labels[payload.role]}")
    return entry


@router.post("/promos")
def create_promo(payload: PromoCreate, _admin: Dict = Depends(require_roles(["super_admin"]))):
    promo = store.create_doc("promos", {
        "code": payload.code.upper(),
        "discountText": payload.discountText,
        "discountType": payload.discountType,
        "discountValue": payload.discountValue,
        "maxDiscount": payload.maxDiscount,
        "usesCount": 0,
        "status": "active",
    })
    store.add_audit(f"Created promo code {promo['code']}")
    return promo


@router.delete("/promos/{promo_id}")
def delete_promo(promo_id: str, admin: Dict = Depends(require_roles(["super_admin"]))):
    if not store.delete_doc("promos", promo_id):
        raise HTTPException(status_code=404, detail="Promo code not found")
    store.add_audit(f"{admin.get('email', 'admin')} removed promo code {promo_id}")
    return {"deleted": True, "id": promo_id}


@router.post("/notifications/broadcast")
def send_broadcast(payload: BroadcastRequest, _admin: Dict = Depends(require_roles(["support_lead", "kyc_officer"]))):
    settings = get_settings()
    notif = store.create_doc("notifications", {
        **payload.model_dump(),
        "type": "broadcast",
        "read": False,
        "status": "scheduled" if payload.scheduleAt else "sent",
    })

    # Send FCM topic push (and device tokens if stored) when running with live Firebase
    if not settings.demo_mode and payload.channels.get("push") and not payload.scheduleAt:
        messaging = get_messaging()
        topics = (
            ["all_users", "all_providers"]
            if payload.audience == "both"
            else (["all_providers"] if payload.audience == "all_providers" else ["all_users"])
        )
        for topic in topics:
            try:
                msg = messaging.Message(
                    notification=messaging.Notification(title=payload.title, body=payload.body),
                    data={"type": "broadcast", "audience": payload.audience, "notifId": notif["id"]},
                    topic=topic,
                )
                messaging.send(msg)
            except Exception:
                pass

        # Also send to stored fcmToken fields on users/providers for apps not subscribed to topics
        try:
            tokens = []
            if payload.audience in ("all_users", "both", "city"):
                for u in store.list_collection("users"):
                    if payload.audience == "city" and payload.city and payload.city.lower() not in str(u.get("city", "")).lower():
                        continue
                    fcm_list = u.get("fcmTokens") or []
                    if isinstance(fcm_list, list):
                        tokens.extend([t for t in fcm_list if isinstance(t, str) and t])
                    tok = u.get("fcmToken") or u.get("deviceToken")
                    if tok:
                        tokens.append(tok)
            if payload.audience in ("all_providers", "both"):
                for p in store.list_collection("providers"):
                    fcm_list = p.get("fcmTokens") or []
                    if isinstance(fcm_list, list):
                        tokens.extend([t for t in fcm_list if isinstance(t, str) and t])
                    tok = p.get("fcmToken") or p.get("deviceToken")
                    if tok:
                        tokens.append(tok)
            unique_tokens = list(dict.fromkeys(tokens))[:500]
            if unique_tokens:
                multi = messaging.MulticastMessage(
                    notification=messaging.Notification(title=payload.title, body=payload.body),
                    data={"type": "broadcast", "audience": payload.audience, "notifId": notif["id"]},
                    tokens=unique_tokens,
                )
                messaging.send_each_for_multicast(multi)
        except Exception:
            pass

    store.add_audit(f"Broadcast '{payload.title}' ({notif['status']})")
    return notif


@router.get("/config/admin-meta")
def get_admin_meta(_admin: Dict = Depends(verify_admin_token)):
    """Shared dynamic option lists for the Admin Panel (single source of truth)."""
    return {
        "productStatuses": [
            {"value": "live", "label": "Live"},
            {"value": "pending_review", "label": "Pending Review"},
            {"value": "draft", "label": "Draft"},
            {"value": "paused", "label": "Paused"},
            {"value": "taken_down", "label": "Taken Down"},
        ],
        "legacyStatusLabels": {
            "flagged": "Under Review",
        },
        "sortRules": {
            "categories": "active first, then name A–Z",
            "banners": "active first, then createdAt desc",
            "faqs": "question A–Z",
            "products": "createdAt desc",
            "bookings": "createdAt desc",
        },
    }


@router.get("/banners")
def list_banners(_admin: Dict = Depends(verify_admin_token)):
    items = store.list_collection("banners")
    items.sort(key=lambda x: str(x.get("createdAt", "")), reverse=True)
    items.sort(key=lambda x: 0 if x.get("active", True) else 1)
    return {"items": items}


@router.post("/banners")
def create_banner(payload: Dict, admin: Dict = Depends(require_roles(["super_admin"]))):
    data = dict(payload)
    data.pop("sortOrder", None)
    bid = data.get("id") or None
    banner = store.create_doc("banners", data, doc_id=bid)
    store.add_audit(f"{admin.get('email', 'admin')} created carousel banner {banner.get('title', banner['id'])}")
    return banner


@router.patch("/banners/{banner_id}")
def update_banner(banner_id: str, payload: Dict, admin: Dict = Depends(require_roles(["super_admin"]))):
    updated = store.update_doc("banners", banner_id, payload)
    if not updated:
        raise HTTPException(status_code=404, detail="Banner not found")
    store.add_audit(f"{admin.get('email', 'admin')} updated carousel banner {banner_id}")
    return updated


@router.delete("/banners/{banner_id}")
def delete_banner(banner_id: str, admin: Dict = Depends(require_roles(["super_admin"]))):
    if not store.delete_doc("banners", banner_id):
        raise HTTPException(status_code=404, detail="Banner not found")
    store.add_audit(f"{admin.get('email', 'admin')} deleted carousel banner {banner_id}")
    return {"deleted": True, "id": banner_id}
