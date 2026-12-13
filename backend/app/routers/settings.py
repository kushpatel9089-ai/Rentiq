from typing import Dict
from fastapi import APIRouter, Depends, HTTPException

from app.core.config import get_settings
from app.core.firebase import get_messaging
from app.core.security import require_roles, verify_admin_token
from app.models.schemas import AdminInviteRequest, BroadcastRequest, PlatformControlsUpdate, PromoCreate
from app.services.store import store

router = APIRouter(tags=["Settings, Roles, Promos & Broadcast"])


@router.get("/notifications")
def list_notifications(_admin: Dict = Depends(verify_admin_token)):
    items = store.list_collection("notifications")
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
    items = store.list_collection("notifications")
    count = 0
    for n in items:
        if not n.get("read"):
            store.update_doc("notifications", n["id"], {"read": True})
            count += 1
    return {"markedRead": count}


@router.get("/settings")
def get_global_settings(_admin: Dict = Depends(verify_admin_token)):
    settings_doc = store.get_doc("settings", "global") or {}
    cols = store.list_collections_parallel(["admins", "promos", "audit_logs"])
    logs = sorted(cols["audit_logs"], key=lambda x: str(x.get("createdAt", "")), reverse=True)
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

    if "heroBanner" in updates:
        store.update_doc("settings", "global", {"heroBanner": updates.pop("heroBanner")})
    if "autoHideBelowRating" in updates:
        controls["autoHideBelowRating"] = updates.pop("autoHideBelowRating")

    controls.update(updates)
    result = store.update_doc("settings", "global", {
        "platformControls": controls,
        "lastModifiedBy": admin.get("name", "Aarav Shah"),
        "lastModifiedText": "just now",
    })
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


@router.post("/notifications/broadcast")
def send_broadcast(payload: BroadcastRequest, _admin: Dict = Depends(verify_admin_token)):
    settings = get_settings()
    notif = store.create_doc("notifications", {
        **payload.model_dump(),
        "status": "scheduled" if payload.scheduleAt else "sent",
        "sentCount": 42150,
    })

    # Send FCM topic push when running with live Firebase
    if not settings.demo_mode and payload.channels.get("push") and not payload.scheduleAt:
        try:
            topic = "all_users" if payload.audience == "all_users" else "all_providers"
            msg = get_messaging().Message(
                notification=get_messaging().Notification(title=payload.title, body=payload.body),
                topic=topic,
            )
            get_messaging().send(msg)
        except Exception:
            pass

    store.add_audit(f"Broadcast '{payload.title}' ({notif['status']})")
    return notif
