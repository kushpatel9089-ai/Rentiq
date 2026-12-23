from typing import Dict

from fastapi import APIRouter, Depends, HTTPException

from app.core.security import require_roles, verify_admin_token
from app.models.schemas import (
    AppConfigUpdate,
    BannerPayload,
    FaqPayload,
    SaleCampaignPayload,
    TargetedNotificationRequest,
)
from app.services.notifications_service import create_and_push_notification
from app.services.store import now_iso, store

router = APIRouter(tags=["Admin CMS & Notifications"])


# --- Banners / Carousel ---

@router.get("/admin/banners")
def list_banners(_admin: Dict = Depends(verify_admin_token)):
    items = store.list_collection("banners")
    items.sort(key=lambda b: int(b.get("sortOrder", 0)))
    return {"items": items}


@router.post("/admin/banners")
def create_banner(payload: BannerPayload, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    existing = store.list_collection("banners")
    data = payload.model_dump()
    if not data.get("sortOrder"):
        data["sortOrder"] = max((int(b.get("sortOrder", 0)) for b in existing), default=0) + 1
    item = store.create_doc("banners", {**data, "createdAt": now_iso()})
    store.add_audit(f"Created home banner '{item['title']}'")
    return item


@router.patch("/admin/banners/{banner_id}")
def update_banner(banner_id: str, payload: BannerPayload, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    updated = store.update_doc("banners", banner_id, {**payload.model_dump(), "updatedAt": now_iso()})
    if not updated:
        raise HTTPException(status_code=404, detail="Banner not found")
    return updated


@router.delete("/admin/banners/{banner_id}")
def delete_banner(banner_id: str, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    if not store.delete_doc("banners", banner_id):
        raise HTTPException(status_code=404, detail="Banner not found")
    return {"deleted": True, "id": banner_id}


# --- Flash Sales & Top Value Deals ---

@router.get("/admin/sales")
def list_sales(_admin: Dict = Depends(verify_admin_token)):
    items = store.list_collection("sales")
    items.sort(key=lambda s: str(s.get("createdAt", "")), reverse=True)
    return {"items": items}


@router.post("/admin/sales")
def create_sale_campaign(payload: SaleCampaignPayload, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    data = payload.model_dump()
    data["startsAt"] = now_iso()
    sale = store.create_doc("sales", data)
    _sync_product_sale_flags(sale)
    store.add_audit(f"Created {sale['type']} campaign '{sale['title']}'")
    return sale


@router.patch("/admin/sales/{sale_id}")
def update_sale_campaign(sale_id: str, payload: SaleCampaignPayload, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    updated = store.update_doc("sales", sale_id, {**payload.model_dump(), "updatedAt": now_iso()})
    if not updated:
        raise HTTPException(status_code=404, detail="Sale campaign not found")
    _sync_product_sale_flags(updated)
    return updated


@router.delete("/admin/sales/{sale_id}")
def delete_sale_campaign(sale_id: str, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    if not store.delete_doc("sales", sale_id):
        raise HTTPException(status_code=404, detail="Sale campaign not found")
    return {"deleted": True, "id": sale_id}


def _sync_product_sale_flags(sale: Dict) -> None:
    if not sale.get("active"):
        return
    is_flash = sale.get("type") == "flash_sale"
    pct = int(sale.get("discountPercent", 0))
    for pid in sale.get("productIds") or []:
        prod = store.get_doc("products", pid)
        if not prod:
            continue
        daily = int(prod.get("pricePerDay", 0))
        if is_flash and pct > 0:
            orig = int(prod.get("originalDailyPrice") or round(daily / max(0.1, (1 - pct / 100.0))))
            store.update_doc(
                "products",
                pid,
                {
                    "isFlashSale": True,
                    "originalDailyPrice": orig,
                    "saleBadgeLabel": sale.get("badgeLabel", f"{pct}% OFF"),
                },
            )
        elif not is_flash:
            store.update_doc(
                "products",
                pid,
                {
                    "isTopValueDeal": True,
                    "valueBadgeLabel": sale.get("badgeLabel", "TOP VALUE"),
                },
            )


# --- FAQs & App Config ---

@router.get("/admin/faqs")
def list_faqs(_admin: Dict = Depends(verify_admin_token)):
    items = store.list_collection("faqs")
    items.sort(key=lambda f: int(f.get("sortOrder", 0)))
    return {"items": items}


@router.post("/admin/faqs")
def create_faq(payload: FaqPayload, _admin: Dict = Depends(require_roles(["support_lead"]))):
    existing = store.list_collection("faqs")
    data = payload.model_dump()
    if not data.get("sortOrder"):
        data["sortOrder"] = max((int(f.get("sortOrder", 0)) for f in existing), default=0) + 1
    faq = store.create_doc("faqs", {**data, "updatedAt": now_iso()})
    return faq


@router.patch("/admin/faqs/{faq_id}")
def update_faq(faq_id: str, payload: FaqPayload, _admin: Dict = Depends(require_roles(["support_lead"]))):
    updated = store.update_doc("faqs", faq_id, {**payload.model_dump(), "updatedAt": now_iso()})
    if not updated:
        raise HTTPException(status_code=404, detail="FAQ not found")
    return updated


@router.delete("/admin/faqs/{faq_id}")
def delete_faq(faq_id: str, _admin: Dict = Depends(require_roles(["support_lead"]))):
    if not store.delete_doc("faqs", faq_id):
        raise HTTPException(status_code=404, detail="FAQ not found")
    return {"deleted": True, "id": faq_id}


@router.patch("/admin/app-config")
def update_app_config(payload: AppConfigUpdate, _admin: Dict = Depends(require_roles(["super_admin"]))):
    global_doc = store.get_doc("settings", "global") or {}
    app_cfg = dict(global_doc.get("appConfig") or {})
    updates = {k: v for k, v in payload.model_dump().items() if v is not None}
    app_cfg.update(updates)
    store.update_doc("settings", "global", {"appConfig": app_cfg, "lastModifiedText": "just now"})
    public_cfg = store.sync_public_config()
    store.add_audit("Updated runtime app_config settings")
    return {"appConfig": app_cfg, "public": public_cfg}


# --- Promo Delete & Notification Send ---

@router.delete("/promos/{promo_id}")
def delete_promo(promo_id: str, _admin: Dict = Depends(require_roles(["super_admin"]))):
    if not store.delete_doc("promos", promo_id):
        raise HTTPException(status_code=404, detail="Promo not found")
    store.add_audit(f"Deleted promo {promo_id}")
    return {"deleted": True, "id": promo_id}


@router.post("/notifications/send")
def send_targeted_notification(
    payload: TargetedNotificationRequest,
    _admin: Dict = Depends(verify_admin_token),
):
    """Send targeted notification to a user UID or audience cohort with optional FCM push."""
    if payload.recipientUid:
        doc = create_and_push_notification(
            recipient_uid=payload.recipientUid,
            target_role="user",
            category=payload.category,
            title=payload.title,
            body=payload.body,
            target_route=payload.targetRoute,
            ref_id=payload.refId,
            send_push=payload.sendPush,
        )
        return {"sent": 1, "notification": doc}

    users = store.list_collection("users")
    audience = payload.audience or "all_users"
    city_filter = (payload.city or "").strip().lower()
    targets = []
    for u in users:
        role = u.get("role", "user")
        if audience == "all_users" and role != "user":
            continue
        if audience == "all_providers" and role != "provider":
            continue
        if audience == "city" and city_filter and city_filter not in str(u.get("city", "")).lower():
            continue
        targets.append(u)

    for u in targets:
        create_and_push_notification(
            recipient_uid=u["id"],
            target_role=u.get("role", "user"),
            category=payload.category,
            title=payload.title,
            body=payload.body,
            target_route=payload.targetRoute,
            ref_id=payload.refId,
            send_push=payload.sendPush,
        )
    store.add_audit(f"Sent targeted notification '{payload.title}' to {len(targets)} recipients")
    return {"sent": len(targets), "audience": audience}
