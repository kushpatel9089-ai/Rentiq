"""Geocoding (Nominatim), delivery ETA (OpenRouteService + approx fallback),
and Admin Free-Limits dashboard endpoints.
"""
from __future__ import annotations

from typing import Any, Dict, Optional

from fastapi import APIRouter, Depends, HTTPException
from pydantic import BaseModel, Field

from app.core.security import require_roles, verify_user_token
from app.services.delivery_service import (
    compute_delivery_estimate,
    compute_route,
    mask_pickup_location,
    nominatim_reverse,
    nominatim_search,
)
from app.services.quota_service import get_free_limits_snapshot
from app.services.store import now_iso, store

router = APIRouter(tags=["Geo & Free Limits"])


class GeoSearchRequest(BaseModel):
    query: str = Field(..., min_length=3, max_length=160)
    limit: int = Field(default=5, ge=1, le=6)


class GeoReverseRequest(BaseModel):
    lat: float = Field(..., ge=-90, le=90)
    lng: float = Field(..., ge=-180, le=180)


class DeliveryEstimateRequest(BaseModel):
    productId: Optional[str] = None
    originLat: Optional[float] = Field(default=None, ge=-90, le=90)
    originLng: Optional[float] = Field(default=None, ge=-180, le=180)
    destLat: float = Field(..., ge=-90, le=90)
    destLng: float = Field(..., ge=-180, le=180)
    rentalStartIso: Optional[str] = None
    rentalSubtotal: int = Field(default=0, ge=0)


@router.post("/geo/search")
async def geo_search(payload: GeoSearchRequest):
    """Submit-only address search through Nominatim (no autocomplete)."""
    results = await nominatim_search(payload.query, limit=payload.limit)
    return {
        "results": results,
        "attribution": "© OpenStreetMap contributors (Nominatim)",
    }


@router.post("/geo/reverse")
async def geo_reverse(payload: GeoReverseRequest):
    """Reverse-geocode a stopped pin coordinate via throttled/cached Nominatim."""
    result = await nominatim_reverse(payload.lat, payload.lng)
    if not result:
        return {
            "found": False,
            "result": None,
            "message": "Address lookup unavailable right now. You can enter it manually and still save the pin.",
            "attribution": "© OpenStreetMap contributors",
        }
    return {
        "found": True,
        "result": result,
        "attribution": "© OpenStreetMap contributors (Nominatim)",
    }


@router.post("/geo/delivery-estimate")
def estimate_delivery(payload: DeliveryEstimateRequest, _user: Dict = Depends(verify_user_token)):
    """Compute authoritative distance, ETA, delivery fee, and stage timestamps."""
    origin_lat = payload.originLat
    origin_lng = payload.originLng

    if (origin_lat is None or origin_lng is None) and payload.productId:
        product = store.get_doc("products", payload.productId) or {}
        loc = product.get("pickupLocation")
        if isinstance(loc, dict) and loc.get("lat") is not None and loc.get("lng") is not None:
            origin_lat = float(loc["lat"])
            origin_lng = float(loc["lng"])
        else:
            prov = store.get_doc("providers", str(product.get("providerId") or "")) or {}
            ploc = prov.get("pickupLocation")
            if isinstance(ploc, dict) and ploc.get("lat") is not None and ploc.get("lng") is not None:
                origin_lat = float(ploc["lat"])
                origin_lng = float(ploc["lng"])

    if origin_lat is None or origin_lng is None:
        return {
            "hasOriginLocation": False,
            "serviceable": True,
            "message": "Provider pickup pin not configured yet; standard Rentiq delivery timings apply.",
            "deliveryEstimate": None,
        }

    route = compute_route(origin_lat, origin_lng, payload.destLat, payload.destLng)
    est = compute_delivery_estimate(
        distance_km=route["distanceKm"],
        route_duration_min=route["durationMin"],
        route_polyline=route["routePolyline"],
        source=route["source"],
        rental_start_iso=payload.rentalStartIso,
        rental_subtotal=payload.rentalSubtotal,
    )
    est["pickupAreaApprox"] = mask_pickup_location(origin_lat, origin_lng)
    return {
        "hasOriginLocation": True,
        "serviceable": est["serviceable"],
        "deliveryEstimate": est,
    }


@router.get("/admin/free-limits")
def get_admin_free_limits(_admin: Dict = Depends(require_roles(["super_admin"]))):
    return get_free_limits_snapshot()


@router.patch("/admin/free-limits/config")
def update_free_limits_config(
    payload: Dict[str, Any],
    _admin: Dict = Depends(require_roles(["super_admin"])),
):
    """Merge map / delivery / ai settings into `app_config/public` (additive only)."""
    existing = store.get_doc("app_config", "public") or {}
    updates: Dict[str, Any] = {"updatedAt": now_iso()}
    for section in ("map", "delivery", "ai"):
        if isinstance(payload.get(section), dict):
            current_sec = dict(existing.get(section) or {})
            current_sec.update(payload[section])
            updates[section] = current_sec
    if len(updates) == 1:
        raise HTTPException(status_code=400, detail="Provide map, delivery, or ai config object.")
    store.set_doc("app_config", "public", updates, merge=True)
    return get_free_limits_snapshot()
