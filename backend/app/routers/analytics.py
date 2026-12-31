from __future__ import annotations

from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Optional

from fastapi import APIRouter, Depends, HTTPException, Query, Request
from fastapi.responses import StreamingResponse
from pydantic import BaseModel, Field
from slowapi import Limiter
from slowapi.util import get_remote_address

from app.core.security import require_roles, verify_admin_token, verify_user_token
from app.services.analytics_service import (
    build_export_csv_stream,
    clear_analytics_cache,
    get_analytics_config,
    get_city_demand,
    get_product_demand,
    get_provider_product_demand_tip,
    list_stock_alerts,
    refresh_stock_alerts,
    today_ist_date,
    update_analytics_config,
)
from app.services.notifications_service import notify
from app.services.store import now_iso, store

router = APIRouter(tags=["Demand & Stock"])
limiter = Limiter(key_func=get_remote_address)


class StockAlertUpdateRequest(BaseModel):
    action: str = Field(..., pattern="^(seen|done|snoozed|reopen)$")
    snoozeDays: int = Field(default=7, ge=1, le=90)


class AnalyticsSettingsUpdateRequest(BaseModel):
    peakMultiplier: Optional[float] = Field(default=None, ge=1.0, le=10.0)
    peakMinRentals: Optional[int] = Field(default=None, ge=1, le=1000)
    dateBasis: Optional[str] = Field(default=None, pattern="^(start|order)$")
    quarterMode: Optional[str] = Field(default=None, pattern="^(calendar|financial_year)$")
    leadDays: Optional[int] = Field(default=None, ge=1, le=180)
    bookedLookaheadDays: Optional[int] = Field(default=None, ge=7, le=365)
    stockBufferPercent: Optional[int] = Field(default=None, ge=0, le=90)
    growthCapFactor: Optional[float] = Field(default=None, ge=1.0, le=5.0)
    bookedAlertsEnabled: Optional[bool] = None
    forecastAlertsEnabled: Optional[bool] = None
    cityAliases: Optional[Dict[str, str]] = None


class MessageProviderAlertRequest(BaseModel):
    message: Optional[str] = Field(default=None, max_length=320)


@router.get("/admin/analytics/filters")
@limiter.limit("60/minute")
def analytics_filters(
    request: Request,
    _admin: Dict = Depends(verify_admin_token),
):
    """Lightweight dropdown options for the Demand & Stock screen."""
    cols = store.list_collections_parallel(["products", "categories"])
    products = [
        {
            "id": str(p.get("id") or ""),
            "title": str(p.get("title") or p.get("id") or "Product"),
            "categoryId": str(p.get("categoryId") or ""),
            "categoryName": str(p.get("categoryName") or "Other"),
            "providerId": str(p.get("providerId") or ""),
            "stock": int(p.get("stock") if p.get("stock") is not None else (p.get("quantity") if p.get("quantity") is not None else 1)),
            "imageUrl": str(p.get("imageUrl") or ((p.get("images") or [""])[0])),
        }
        for p in cols["products"]
        if p.get("id")
    ]
    products.sort(key=lambda x: x["title"].lower())
    categories = [
        {"id": str(c.get("id") or ""), "name": str(c.get("name") or c.get("id") or "")}
        for c in cols["categories"]
        if c.get("id")
    ]
    categories.sort(key=lambda x: x["name"].lower())
    return {
        "products": products,
        "categories": categories,
        "settings": get_analytics_config(),
    }


@router.get("/admin/analytics/product-demand")
@limiter.limit("60/minute")
def api_product_demand(
    request: Request,
    productId: str = Query(default="all", max_length=120),
    categoryId: str = Query(default="all", max_length=120),
    from_: Optional[str] = Query(default=None, alias="from", max_length=10),
    to: Optional[str] = Query(default=None, max_length=10),
    period: str = Query(default="month", pattern="^(month|quarter|year)$"),
    measure: str = Query(default="rentals", pattern="^(rentals|rentalDays|revenue|maxUnitsAtOnce)$"),
    dateBasis: Optional[str] = Query(default=None, pattern="^(start|order)$"),
    quarterMode: Optional[str] = Query(default=None, pattern="^(calendar|financial_year)$"),
    _admin: Dict = Depends(verify_admin_token),
):
    try:
        return get_product_demand(
            product_id=productId.strip() or "all",
            category_id=categoryId.strip() or "all",
            from_month=from_,
            to_month=to,
            period=period,
            measure=measure,
            date_basis=dateBasis,
            quarter_mode=quarterMode,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc


@router.get("/admin/analytics/city-demand")
@limiter.limit("60/minute")
def api_city_demand(
    request: Request,
    productId: str = Query(default="all", max_length=120),
    categoryId: str = Query(default="all", max_length=120),
    from_: Optional[str] = Query(default=None, alias="from", max_length=10),
    to: Optional[str] = Query(default=None, max_length=10),
    period: str = Query(default="month", pattern="^(month|quarter|year)$"),
    dateBasis: Optional[str] = Query(default=None, pattern="^(start|order)$"),
    quarterMode: Optional[str] = Query(default=None, pattern="^(calendar|financial_year)$"),
    _admin: Dict = Depends(verify_admin_token),
):
    try:
        return get_city_demand(
            product_id=productId.strip() or "all",
            category_id=categoryId.strip() or "all",
            from_month=from_,
            to_month=to,
            period=period,
            date_basis=dateBasis,
            quarter_mode=quarterMode,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc


@router.get("/admin/analytics/export.csv")
@limiter.limit("20/minute")
def api_export_demand_csv(
    request: Request,
    view: str = Query(default="demand", pattern="^(demand|cities|detailed)$"),
    productId: str = Query(default="all", max_length=120),
    categoryId: str = Query(default="all", max_length=120),
    from_: Optional[str] = Query(default=None, alias="from", max_length=10),
    to: Optional[str] = Query(default=None, max_length=10),
    period: str = Query(default="month", pattern="^(month|quarter|year)$"),
    measure: str = Query(default="rentals", pattern="^(rentals|rentalDays|revenue|maxUnitsAtOnce)$"),
    dateBasis: Optional[str] = Query(default=None, pattern="^(start|order)$"),
    quarterMode: Optional[str] = Query(default=None, pattern="^(calendar|financial_year)$"),
    admin: Dict = Depends(verify_admin_token),
):
    try:
        stream_iter, filename, meta = build_export_csv_stream(
            view=view,
            product_id=productId.strip() or "all",
            category_id=categoryId.strip() or "all",
            from_month=from_,
            to_month=to,
            period=period,
            measure=measure,
            date_basis=dateBasis,
            quarter_mode=quarterMode,
        )
    except ValueError as exc:
        raise HTTPException(status_code=400, detail=str(exc)) from exc

    actor = str(admin.get("name") or admin.get("email") or "Admin").strip()
    store.add_audit(
        f"{actor} downloaded CSV report ({meta['view']}: {meta['product']}, {period})",
        admin_id=str(admin.get("uid") or ""),
        action="analytics_csv_export",
        details=meta,
    )
    return StreamingResponse(
        stream_iter,
        media_type="text/csv; charset=utf-8",
        headers={
            "Content-Disposition": f'attachment; filename="{filename}"',
            "X-Content-Type-Options": "nosniff",
        },
    )


@router.get("/admin/analytics/settings")
@limiter.limit("60/minute")
def api_get_analytics_settings(
    request: Request,
    _admin: Dict = Depends(verify_admin_token),
):
    return get_analytics_config()


@router.patch("/admin/analytics/settings")
@limiter.limit("20/minute")
def api_update_analytics_settings(
    request: Request,
    payload: AnalyticsSettingsUpdateRequest,
    admin: Dict = Depends(require_roles(["super_admin"])),
):
    updates = {k: v for k, v in payload.model_dump().items() if v is not None}
    actor = str(admin.get("name") or admin.get("email") or "Admin").strip()
    saved = update_analytics_config(updates, actor=actor)
    return saved


@router.get("/admin/stock-alerts")
@limiter.limit("60/minute")
def api_list_stock_alerts(
    request: Request,
    status: str = Query(default="open", pattern="^(open|new|seen|done|snoozed|all)$"),
    refresh: bool = Query(default=False),
    _admin: Dict = Depends(verify_admin_token),
):
    if refresh:
        refresh_stock_alerts(only_once_per_day=False)
    return list_stock_alerts(status_filter=status)


@router.patch("/admin/stock-alerts/{alert_id}")
@limiter.limit("60/minute")
def api_update_stock_alert(
    request: Request,
    alert_id: str,
    payload: StockAlertUpdateRequest,
    admin: Dict = Depends(verify_admin_token),
):
    existing = store.get_doc("stock_alerts", alert_id)
    if not existing:
        raise HTTPException(status_code=404, detail="Stock alert not found")

    now = now_iso()
    if payload.action == "snoozed":
        until = (today_ist_date() + timedelta(days=payload.snoozeDays)).isoformat()
        next_status = "snoozed"
        updates: Dict[str, Any] = {"status": next_status, "snoozedUntil": until, "updatedAt": now}
    elif payload.action == "reopen":
        next_status = "new"
        updates = {"status": next_status, "snoozedUntil": "", "updatedAt": now}
    else:
        next_status = payload.action
        updates = {"status": next_status, "updatedAt": now}

    updated = store.update_doc("stock_alerts", alert_id, updates)
    actor = str(admin.get("name") or admin.get("email") or "Admin").strip()
    store.add_audit(
        f"{actor} marked stock alert '{existing.get('productTitle', alert_id)}' as {next_status}",
        admin_id=str(admin.get("uid") or ""),
        action="stock_alert_updated",
        doc_id=alert_id,
        previous_status=str(existing.get("status") or ""),
        new_status=next_status,
    )
    return updated


@router.post("/admin/stock-alerts/{alert_id}/message-provider")
@limiter.limit("20/minute")
def api_message_provider_for_alert(
    request: Request,
    alert_id: str,
    payload: MessageProviderAlertRequest,
    admin: Dict = Depends(verify_admin_token),
):
    alert = store.get_doc("stock_alerts", alert_id)
    if not alert:
        raise HTTPException(status_code=404, detail="Stock alert not found")
    provider_id = str(alert.get("providerId") or "").strip()
    if not provider_id:
        raise HTTPException(status_code=400, detail="This alert has no linked provider.")

    product_title = str(alert.get("productTitle") or "your product")
    peak_month = str(alert.get("peakMonthLabel") or "soon")
    current_stock = int(alert.get("currentStock") or 0)
    suggested_stock = int(alert.get("suggestedStock") or (current_stock + 1))
    add_count = max(1, suggested_stock - current_stock)

    default_msg = (
        f"High demand expected for '{product_title}' in {peak_month}. "
        f"You have {current_stock} unit{'s' if current_stock != 1 else ''}. "
        f"Consider adding {add_count} more so you don't miss bookings."
    )
    body_text = (payload.message or "").strip() or default_msg
    dedupe_key = str(alert.get("dedupeKey") or f"stock_alert:{alert.get('productId')}:{alert.get('period')}")

    notif = notify(
        provider_id,
        "provider_stock_alert",
        data={
            "productTitle": product_title,
            "date": peak_month,
            "status": "stock_alert",
        },
        target_role="provider",
        target_route="/listings",
        dedupe_key=dedupe_key,
        send_push=True,
        title_override=f"More stock suggested: {product_title}",
        body_override=body_text,
    )
    now = now_iso()
    if not notif.get("deduplicated"):
        store.update_doc(
            "stock_alerts",
            alert_id,
            {"lastNotifiedAt": now, "status": "seen" if alert.get("status") == "new" else alert.get("status"), "updatedAt": now},
        )
        actor = str(admin.get("name") or admin.get("email") or "Admin").strip()
        store.add_audit(
            f"{actor} messaged {alert.get('providerName', 'provider')} to add stock for '{product_title}'",
            admin_id=str(admin.get("uid") or ""),
            action="stock_alert_message_sent",
            doc_id=alert_id,
        )
    return {
        "sent": not bool(notif.get("deduplicated")),
        "alreadySent": bool(notif.get("deduplicated")),
        "message": body_text,
        "notificationId": notif.get("id", ""),
    }


@router.get("/provider/products/{product_id}/demand-tip")
@limiter.limit("60/minute")
def api_provider_demand_tip(
    request: Request,
    product_id: str,
    user: Dict = Depends(verify_user_token),
):
    """Owner-only demand tip shown gently on the provider's product screen."""
    return get_provider_product_demand_tip(product_id, str(user.get("uid") or ""))
