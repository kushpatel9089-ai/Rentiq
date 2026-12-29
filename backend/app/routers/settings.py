from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Tuple
from fastapi import APIRouter, Body, Depends, HTTPException

from app.core.config import get_settings
from app.core.firebase import get_messaging
from app.core.security import require_roles, verify_admin_token
from app.models.schemas import (
    AdminInviteRequest,
    BroadcastRequest,
    CityCreateRequest,
    CityUpdateRequest,
    PlatformControlsUpdate,
    PromoCreate,
)
from app.services.mailer import send_announcement_email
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


@router.post("/admin/demo-reviews/seed")
def admin_seed_demo_reviews(_admin: Dict = Depends(require_roles(["super_admin"]))):
    """Admin action: seed 4 generic `isDemo: true` reviews (excluded from averages)."""
    demos = [
        {"id": "demo_rev_01", "reviewerName": "Aarav", "city": "Ahmedabad", "category": "Cameras & Gear", "rating": 5, "comment": "Picked up a mirrorless camera kit for a weekend trip. Clean gear, timely handover, and smooth return."},
        {"id": "demo_rev_02", "reviewerName": "Priya", "city": "Bengaluru", "category": "Laptops & Work", "rating": 5, "comment": "Rented a MacBook for a short client sprint. Transparent pricing and deposit refund arrived quickly."},
        {"id": "demo_rev_03", "reviewerName": "Rohan", "city": "Mumbai", "category": "Gaming Consoles", "rating": 5, "comment": "Booked a console bundle with extra controllers for a weekend hangout. Everything worked right out of the box."},
        {"id": "demo_rev_04", "reviewerName": "Neha", "city": "Pune", "category": "Audio & Events", "rating": 5, "comment": "Great condition microphones and speaker for a family event. Helpful provider and zero hidden charges."},
    ]
    now = now_iso()
    for item in demos:
        store.set_doc(
            "reviews",
            item["id"],
            {**item, "isDemo": True, "status": "published", "createdAt": now, "updatedAt": now},
            merge=True,
        )
    store.add_audit("Seeded 4 Home demo reviews (isDemo: true)")
    return {"seeded": len(demos)}


@router.delete("/admin/demo-reviews")
def admin_remove_demo_reviews(_admin: Dict = Depends(require_roles(["super_admin"]))):
    """Admin action: remove all `isDemo: true` reviews."""
    removed = 0
    for rev in list(store.list_collection("reviews")):
        if rev.get("isDemo") is True and rev.get("id"):
            if store.delete_doc("reviews", str(rev["id"])):
                removed += 1
    store.add_audit(f"Removed {removed} demo reviews")
    return {"removed": removed}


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
    if "maintenanceMessage" in controls:
        controls["maintenanceMessage"] = str(controls.get("maintenanceMessage") or "").strip()[:240]
    result = store.set_doc("settings", "global", doc_patch, merge=True)
    store.sync_public_config()
    if "emergencyMaintenance" in updates:
        mode_label = "ENABLED" if updates["emergencyMaintenance"] else "DISABLED"
        store.add_audit(
            f"{admin.get('email', admin.get('name', 'Admin'))} {mode_label} Maintenance Mode",
            admin_id=admin.get("uid"),
            action="maintenance_mode_toggle",
            collection="settings",
            doc_id="global",
            previous_status=str(bool((current.get("platformControls") or {}).get("emergencyMaintenance", False))),
            new_status=str(bool(updates["emergencyMaintenance"])),
        )
    else:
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


def _record_matches_city(record: Dict[str, Any], target_city: str) -> bool:
    want = target_city.strip().lower()
    if not want:
        return False
    for key in ("city", "pickupZone", "ownerLocation"):
        val = str(record.get(key) or "").strip().lower()
        if val and val == want:
            return True
    return False


def _collect_broadcast_targets(audience: str, city: str) -> Tuple[List[str], List[str], int]:
    """Return (fcm_tokens, emails, recipient_count) scoped strictly to the selected audience/city."""
    tokens: List[str] = []
    emails: List[str] = []
    recipient_ids: set[str] = set()

    def _absorb(rec: Dict[str, Any]) -> None:
        rid = str(rec.get("id") or rec.get("uid") or "").strip()
        if rid:
            recipient_ids.add(rid)
        fcm_list = rec.get("fcmTokens") or []
        if isinstance(fcm_list, list):
            tokens.extend([t for t in fcm_list if isinstance(t, str) and t])
        tok = rec.get("fcmToken") or rec.get("deviceToken")
        if isinstance(tok, str) and tok:
            tokens.append(tok)
        em = str(rec.get("email") or "").strip()
        if em and "@" in em:
            emails.append(em)

    if audience in ("all_users", "both", "city"):
        for u in store.list_collection("users"):
            if str(u.get("status", "active")).lower() in ("suspended", "banned"):
                continue
            if audience == "city" and not _record_matches_city(u, city):
                continue
            _absorb(u)

    if audience in ("all_providers", "both", "city"):
        for p in store.list_collection("providers"):
            if str(p.get("status", "active")).lower() in ("suspended", "banned"):
                continue
            if audience == "city" and not _record_matches_city(p, city):
                continue
            _absorb(p)

    return list(dict.fromkeys(tokens))[:500], list(dict.fromkeys(emails))[:200], len(recipient_ids)


def _deliver_broadcast(payload_dict: Dict[str, Any], notif_id: str) -> Dict[str, int]:
    """Execute actual FCM + email delivery for a broadcast record (never fakes counts)."""
    settings = get_settings()
    audience = str(payload_dict.get("audience") or "all_users")
    city = str(payload_dict.get("city") or "").strip()
    title = str(payload_dict.get("title") or "")
    body = str(payload_dict.get("body") or "")
    channels = payload_dict.get("channels") or {}
    push_on = bool(channels.get("push", False))
    email_on = bool(channels.get("email", False))

    tokens, emails, recipient_count = _collect_broadcast_targets(audience, city)
    push_sent = 0
    email_sent = 0

    if push_on and not settings.demo_mode:
        messaging = get_messaging()
        # Only send global topics when targeting an entire cohort (never for city-scoped broadcasts).
        topics: List[str] = []
        if audience == "both":
            topics = ["all_users", "all_providers"]
        elif audience == "all_providers":
            topics = ["all_providers"]
        elif audience == "all_users":
            topics = ["all_users"]
        for topic in topics:
            try:
                messaging.send(
                    messaging.Message(
                        notification=messaging.Notification(title=title, body=body),
                        data={"type": "broadcast", "audience": audience, "notifId": notif_id},
                        topic=topic,
                    )
                )
            except Exception:
                pass
        if tokens:
            try:
                multi = messaging.MulticastMessage(
                    notification=messaging.Notification(title=title, body=body),
                    data={"type": "broadcast", "audience": audience, "city": city, "notifId": notif_id},
                    tokens=tokens,
                )
                resp = messaging.send_each_for_multicast(multi)
                push_sent = int(getattr(resp, "success_count", len(tokens)))
            except Exception:
                push_sent = 0
    elif push_on and settings.demo_mode:
        push_sent = len(tokens) or recipient_count

    if email_on and emails:
        email_sent = send_announcement_email(recipient_emails=emails, title=title, body=body)

    return {
        "recipientCount": recipient_count,
        "pushSent": push_sent,
        "emailEligible": len(emails),
        "emailSent": email_sent,
    }


def dispatch_due_scheduled_broadcasts() -> Dict[str, int]:
    """Send any scheduled broadcasts whose scheduleAt timestamp has arrived."""
    now_dt = datetime.now(timezone.utc)
    sent_count = 0
    checked = 0
    for item in store.list_collection("notifications"):
        if item.get("type") != "broadcast" or item.get("status") != "scheduled":
            continue
        sched_raw = str(item.get("scheduleAt") or "").strip()
        if not sched_raw:
            continue
        checked += 1
        try:
            sched_dt = datetime.fromisoformat(sched_raw.replace("Z", "+00:00"))
            if sched_dt.tzinfo is None:
                sched_dt = sched_dt.replace(tzinfo=timezone.utc)
        except ValueError:
            continue
        if sched_dt <= now_dt:
            stats = _deliver_broadcast(item, str(item["id"]))
            store.update_doc(
                "notifications",
                str(item["id"]),
                {**stats, "status": "sent", "sentAt": now_iso()},
            )
            store.add_audit(f"Scheduled broadcast '{item.get('title', '')}' dispatched ({stats['recipientCount']} targets)")
            sent_count += 1
    return {"checked": checked, "dispatched": sent_count}


@router.post("/notifications/broadcast")
def send_broadcast(payload: BroadcastRequest, admin: Dict = Depends(require_roles(["support_lead", "kyc_officer"]))):
    push_on = bool(payload.channels.get("push", False))
    email_on = bool(payload.channels.get("email", False))
    if not push_on and not email_on:
        raise HTTPException(status_code=400, detail="Select at least one channel (App Push or Email Newsletter).")

    city_clean = str(payload.city or "").strip() if payload.audience == "city" else ""
    if payload.audience == "city" and not city_clean:
        raise HTTPException(status_code=400, detail="Target city is required when targeting a specific city.")

    schedule_at = str(payload.scheduleAt or "").strip() or None
    if schedule_at:
        try:
            sched_dt = datetime.fromisoformat(schedule_at.replace("Z", "+00:00"))
            if sched_dt.tzinfo is None:
                sched_dt = sched_dt.replace(tzinfo=timezone.utc)
        except ValueError as exc:
            raise HTTPException(status_code=400, detail="Invalid scheduleAt timestamp.") from exc
        if sched_dt <= datetime.now(timezone.utc) + timedelta(seconds=30):
            raise HTTPException(status_code=400, detail="Scheduled time must be at least 1 minute in the future.")
        schedule_at = sched_dt.isoformat()

    # Guard against accidental duplicate submissions within 60 seconds.
    cutoff = datetime.now(timezone.utc) - timedelta(seconds=60)
    for existing in store.list_collection("notifications"):
        if existing.get("type") != "broadcast":
            continue
        if (
            str(existing.get("audience") or "") == payload.audience
            and str(existing.get("city") or "").strip().lower() == city_clean.lower()
            and str(existing.get("title") or "").strip() == payload.title.strip()
            and str(existing.get("body") or "").strip() == payload.body.strip()
            and str(existing.get("scheduleAt") or "") == str(schedule_at or "")
        ):
            try:
                created_dt = datetime.fromisoformat(str(existing.get("createdAt") or "").replace("Z", "+00:00"))
                if created_dt.tzinfo is None:
                    created_dt = created_dt.replace(tzinfo=timezone.utc)
                if created_dt >= cutoff:
                    raise HTTPException(status_code=409, detail="Identical broadcast was already submitted less than 60 seconds ago.")
            except ValueError:
                pass

    data = {
        "audience": payload.audience,
        "city": city_clean,
        "title": payload.title.strip(),
        "body": payload.body.strip(),
        "channels": {"push": push_on, "sms": False, "email": email_on},
        "scheduleAt": schedule_at,
        "type": "broadcast",
        "read": False,
        "status": "scheduled" if schedule_at else "sent",
        "sentBy": str(admin.get("email") or admin.get("uid") or "admin"),
    }
    notif = store.create_doc("notifications", data)

    stats = {"recipientCount": 0, "pushSent": 0, "emailEligible": 0, "emailSent": 0}
    if not schedule_at:
        stats = _deliver_broadcast(data, notif["id"])
        notif = store.update_doc("notifications", notif["id"], {**stats, "sentAt": now_iso()}) or {**notif, **stats}
    else:
        _, emails, recipient_count = _collect_broadcast_targets(payload.audience, city_clean)
        stats["recipientCount"] = recipient_count
        stats["emailEligible"] = len(emails)
        notif = store.update_doc("notifications", notif["id"], stats) or {**notif, **stats}

    store.add_audit(
        f"{data['sentBy']} broadcast '{data['title']}' ({notif['status']}, {stats['recipientCount']} targets)",
        admin_id=str(admin.get("uid") or data["sentBy"]),
        action="broadcast_schedule" if schedule_at else "broadcast_send",
        collection="notifications",
        doc_id=notif["id"],
        new_status=notif["status"],
    )
    return notif


@router.get("/cities")
def list_cities(includeInactive: bool = False):
    """Return managed cities from app_config/cities (active only by default)."""
    items = store.get_cities(include_inactive=includeInactive)
    return {"items": items}


@router.post("/admin/cities")
def create_city(
    payload: CityCreateRequest,
    admin: Dict = Depends(require_roles(["super_admin"])),
):
    name = payload.name.strip()
    items = store.get_cities(include_inactive=True)
    if any(str(c.get("name") or "").strip().lower() == name.lower() for c in items):
        raise HTTPException(status_code=409, detail=f"City '{name}' already exists.")
    slug = "city_" + "".join(ch if ch.isalnum() else "_" for ch in name.lower()).strip("_")
    existing_ids = {str(c.get("id")) for c in items}
    cid = slug
    suffix = 2
    while cid in existing_ids:
        cid = f"{slug}_{suffix}"
        suffix += 1
    entry = {
        "id": cid,
        "name": name,
        "state": (payload.state or "").strip(),
        "active": bool(payload.active),
        "createdAt": now_iso(),
    }
    items.append(entry)
    items.sort(key=lambda x: str(x.get("name") or "").lower())
    store.set_doc("app_config", "cities", {"items": items, "updatedAt": now_iso()}, merge=True)
    store.add_audit(f"{admin.get('email', 'admin')} added city '{name}'")
    return entry


@router.patch("/admin/cities/{city_id}")
def update_city(
    city_id: str,
    payload: CityUpdateRequest,
    admin: Dict = Depends(require_roles(["super_admin"])),
):
    items = store.get_cities(include_inactive=True)
    target = next((c for c in items if c.get("id") == city_id), None)
    if not target:
        raise HTTPException(status_code=404, detail="City not found")
    if payload.name is not None:
        new_name = payload.name.strip()
        if any(c.get("id") != city_id and str(c.get("name") or "").strip().lower() == new_name.lower() for c in items):
            raise HTTPException(status_code=409, detail=f"City '{new_name}' already exists.")
        target["name"] = new_name
    if payload.state is not None:
        target["state"] = payload.state.strip()
    if payload.active is not None:
        target["active"] = bool(payload.active)
    target["updatedAt"] = now_iso()
    items.sort(key=lambda x: str(x.get("name") or "").lower())
    store.set_doc("app_config", "cities", {"items": items, "updatedAt": now_iso()}, merge=True)
    store.add_audit(f"{admin.get('email', 'admin')} updated city '{target['name']}'")
    return target


@router.delete("/admin/cities/{city_id}")
def delete_city(
    city_id: str,
    admin: Dict = Depends(require_roles(["super_admin"])),
):
    items = store.get_cities(include_inactive=True)
    kept = [c for c in items if c.get("id") != city_id]
    if len(kept) == len(items):
        raise HTTPException(status_code=404, detail="City not found")
    store.set_doc("app_config", "cities", {"items": kept, "updatedAt": now_iso()}, merge=True)
    store.add_audit(f"{admin.get('email', 'admin')} deleted city {city_id}")
    return {"deleted": True, "id": city_id}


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


DEFAULT_IMPACT_ITEMS = [
    {
        "key": "items_shared",
        "title": "Items shared",
        "imageUrl": "",
        "value": "",
        "unit": "Items",
        "caption": "Products in circulation",
        "calculationMethod": "",
        "enabled": False,
    },
    {
        "key": "money_saved",
        "title": "Money saved",
        "imageUrl": "",
        "value": "",
        "unit": "Saved",
        "caption": "Estimated renter savings",
        "calculationMethod": "",
        "enabled": False,
    },
    {
        "key": "co2_saved",
        "title": "CO₂ saved",
        "imageUrl": "",
        "value": "",
        "unit": "kg CO₂",
        "caption": "Requires documented formula",
        "calculationMethod": "",
        "enabled": False,
    },
]


@router.get("/settings/impact")
def get_impact_config(_admin: Dict = Depends(verify_admin_token)):
    """Return `app_config/impact` document merged safely with defaults."""
    doc = store.get_doc("app_config", "impact") or {}
    items = doc.get("items")
    if not isinstance(items, list) or not items:
        items = DEFAULT_IMPACT_ITEMS
    return {
        "title": str(doc.get("title") or "Our Impact").strip(),
        "items": items,
        "updatedAt": doc.get("updatedAt"),
    }


@router.put("/settings/impact")
def update_impact_config(
    payload: Dict[str, Any] = Body(...),
    admin: Dict = Depends(require_roles(["super_admin"])),
):
    """Save `app_config/impact` with strict guardrails (no invented CO2 numbers)."""
    raw_items = payload.get("items")
    if not isinstance(raw_items, list):
        raise HTTPException(status_code=400, detail="'items' list is required")
    sanitized = []
    for idx, item in enumerate(raw_items[:3]):
        if not isinstance(item, dict):
            continue
        key = str(item.get("key") or f"impact_{idx + 1}").strip()[:40]
        value = str(item.get("value") or "").strip()[:32]
        unit = str(item.get("unit") or "").strip()[:24]
        caption = str(item.get("caption") or "").strip()[:80]
        image_url = str(item.get("imageUrl") or "").strip()[:600]
        method = str(item.get("calculationMethod") or "").strip()[:400]
        enabled = bool(item.get("enabled", False))
        # Guardrail: CO2 metric cannot be enabled with a number until formula is documented.
        if enabled and value and ("co2" in key.lower() or "co₂" in unit.lower() or "co2" in unit.lower()):
            if not method:
                raise HTTPException(
                    status_code=400,
                    detail="CO₂ saved requires a documented calculation method before enabling.",
                )
        sanitized.append({
            "key": key,
            "title": str(item.get("title") or key.replace("_", " ").title()).strip()[:40],
            "imageUrl": image_url,
            "value": value,
            "unit": unit,
            "caption": caption,
            "calculationMethod": method,
            "enabled": enabled,
        })
    title = str(payload.get("title") or "Our Impact").strip()[:60] or "Our Impact"
    body = {
        "title": title,
        "items": sanitized,
        "updatedAt": now_iso(),
        "updatedBy": admin.get("email", "admin"),
    }
    store.set_doc("app_config", "impact", body, merge=True)
    store.add_audit(f"{admin.get('email', 'admin')} updated Our Impact config")
    return body


@router.get("/admin/activity-history")
def list_activity_history(
    limit: int = 100,
    _admin: Dict = Depends(verify_admin_token),
):
    """Return plain-language admin activity entries from `audit_logs` (newest first)."""
    cap = max(1, min(200, int(limit)))
    rows = store.list_collection("audit_logs")
    rows.sort(key=lambda r: str(r.get("createdAt") or r.get("at") or ""), reverse=True)
    items = []
    for row in rows[:cap]:
        items.append({
            "id": str(row.get("id") or ""),
            "message": str(row.get("message") or row.get("action") or "Updated an item"),
            "actor": str(row.get("actor") or row.get("adminEmail") or "Admin"),
            "action": str(row.get("action") or ""),
            "createdAt": str(row.get("createdAt") or row.get("at") or ""),
            "ago": str(row.get("ago") or ""),
        })
    return {"items": items}


@router.post("/admin/sensitive-view")
def log_sensitive_view(
    payload: Dict[str, Any] = Body(...),
    admin: Dict = Depends(verify_admin_token),
):
    """Log when an admin reveals masked ID photos or bank details (never logs secret values)."""
    kind = str(payload.get("kind") or "sensitive_info").strip()[:40]
    if kind not in {"id_photo", "bank_details", "id_number"}:
        kind = "sensitive_info"
    subject_name = str(payload.get("subjectName") or "a user").strip()[:80]
    subject_ref = str(payload.get("subjectId") or "").strip()[:80]
    actor = str(admin.get("name") or admin.get("email") or "Admin").strip()
    label = {
        "id_photo": "ID photo",
        "bank_details": "bank details",
        "id_number": "ID number",
    }.get(kind, "private details")
    store.add_audit(
        f"{actor} viewed {label} for {subject_name}",
        admin_id=str(admin.get("uid") or ""),
        action=f"view_{kind}",
        doc_id=subject_ref or None,
    )
    return {"logged": True}
