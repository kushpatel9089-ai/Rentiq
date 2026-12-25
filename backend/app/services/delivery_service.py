"""Free-stack geocoding (Nominatim), routing (OpenRouteService), and
distance-based delivery ETA & timeline service.

Hard guarantees:
- OpenRouteService called ONLY on server, cached 30 days by ~100m rounded coords.
- At 80% of daily quota (or missing key / network error), transparently switches
  to haversine × 1.3 road factor (`source: "approx"`).
- Nominatim obeys OSM usage policy: proper User-Agent, global 1 req/sec lock,
  no autocomplete, 30-day cache, graceful fallback on failure.
- Never logs raw coordinates.
"""
from __future__ import annotations

import asyncio
import math
import time
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Optional, Tuple

import httpx

from app.core.config import get_settings
from app.services.quota_service import (
    cache_get,
    cache_set,
    get_app_config_public,
    increment_quota,
    is_near_limit,
)

# Global Nominatim throttle (strictly max 1 request/second across the whole API).
_nominatim_lock = asyncio.Lock()
_last_nominatim_ts = 0.0

DEFAULT_DELIVERY_RULES: Dict[str, Any] = {
    "qualityCheckHours": 2.0,
    "dispatchBufferHours": 2.0,
    "urbanMaxKm": 50.0,
    "urbanSpeedKmh": 25.0,
    "urbanBufferMin": 30.0,
    "intercitySpeedKmh": 40.0,
    "intercityBufferHours": 24.0,
    "maxKm": 500.0,
    "freeDeliveryAbove": 1200,
    "flatDeliveryFee": 99,
    "orsDailyLimit": 2000,
    "orsSwitchRatio": 0.80,
    "routingEnabled": True,
}


def get_delivery_rules() -> Dict[str, Any]:
    cfg = get_app_config_public()
    raw = cfg.get("delivery") or {}
    merged = dict(DEFAULT_DELIVERY_RULES)
    for k, v in raw.items():
        if v is not None:
            merged[k] = v
    return merged


def haversine_km(lat1: float, lng1: float, lat2: float, lng2: float) -> float:
    r = 6371.0
    p1 = math.radians(lat1)
    p2 = math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lng2 - lng1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return r * 2 * math.atan2(math.sqrt(a), math.sqrt(max(0.0, 1 - a)))


def approx_road_distance_and_duration(
    lat1: float,
    lng1: float,
    lat2: float,
    lng2: float,
    rules: Optional[Dict[str, Any]] = None,
) -> Dict[str, Any]:
    r = rules or get_delivery_rules()
    straight = haversine_km(lat1, lng1, lat2, lng2)
    road_km = round(max(0.5, straight * 1.3), 2)
    speed = float(r["urbanSpeedKmh"]) if road_km <= float(r["urbanMaxKm"]) else float(r["intercitySpeedKmh"])
    duration_min = max(10, round((road_km / max(1.0, speed)) * 60))
    return {
        "distanceKm": road_km,
        "durationMin": duration_min,
        "routePolyline": [[round(lat1, 4), round(lng1, 4)], [round(lat2, 4), round(lng2, 4)]],
        "source": "approx",
    }


def _round_coord(val: float) -> float:
    # 3 decimal places ≈ 110 m precision for safe caching & privacy
    return round(float(val), 3)


def compute_route(
    origin_lat: float,
    origin_lng: float,
    dest_lat: float,
    dest_lng: float,
    *,
    force_approx: bool = False,
) -> Dict[str, Any]:
    """Compute road distance, travel duration, and polyline via ORS or approx fallback."""
    rules = get_delivery_rules()
    settings = get_settings()
    o_lat, o_lng = _round_coord(origin_lat), _round_coord(origin_lng)
    d_lat, d_lng = _round_coord(dest_lat), _round_coord(dest_lng)
    cache_key = f"ors_{o_lat}_{o_lng}_{d_lat}_{d_lng}"

    hit, cached = cache_get(cache_key)
    if hit and isinstance(cached, dict):
        return cached

    ors_key = (settings.ors_api_key or "").strip()
    routing_enabled = bool(rules.get("routingEnabled", True))
    switch_ratio = float(rules.get("orsSwitchRatio", 0.80))

    if (
        force_approx
        or not routing_enabled
        or not ors_key
        or is_near_limit("ors", switch_ratio=switch_ratio)
    ):
        approx = approx_road_distance_and_duration(origin_lat, origin_lng, dest_lat, dest_lng, rules)
        increment_quota("ors", is_fallback=True)
        cache_set(cache_key, approx, ttl_seconds=86400 * 3)
        return approx

    url = f"{settings.ors_base_url.rstrip('/')}/v2/directions/driving-car/geojson"
    try:
        with httpx.Client(timeout=8.0) as client:
            resp = client.post(
                url,
                headers={"Authorization": ors_key, "Content-Type": "application/json"},
                json={"coordinates": [[origin_lng, origin_lat], [dest_lng, dest_lat]]},
            )
        if resp.status_code in (403, 429):
            increment_quota("ors", is_error=True, is_fallback=True)
            approx = approx_road_distance_and_duration(origin_lat, origin_lng, dest_lat, dest_lng, rules)
            return approx
        resp.raise_for_status()
        data = resp.json()
        feat = (data.get("features") or [{}])[0]
        summary = ((feat.get("properties") or {}).get("summary") or {})
        dist_km = round(float(summary.get("distance") or 0) / 1000.0, 2)
        dur_min = max(10, round(float(summary.get("duration") or 0) / 60.0))
        coords = (feat.get("geometry") or {}).get("coordinates") or []
        # Downsample polyline gently to keep Firestore document size compact (<100 points)
        step = max(1, len(coords) // 80)
        poly = [[round(c[1], 5), round(c[0], 5)] for c in coords[::step]]
        if coords and poly and poly[-1] != [round(coords[-1][1], 5), round(coords[-1][0], 5)]:
            poly.append([round(coords[-1][1], 5), round(coords[-1][0], 5)])
        result = {
            "distanceKm": max(0.5, dist_km),
            "durationMin": dur_min,
            "routePolyline": poly or [[round(origin_lat, 4), round(origin_lng, 4)], [round(dest_lat, 4), round(dest_lng, 4)]],
            "source": "ors",
        }
        increment_quota("ors")
        cache_set(cache_key, result, ttl_seconds=86400 * 30)
        return result
    except Exception:
        increment_quota("ors", is_error=True, is_fallback=True)
        return approx_road_distance_and_duration(origin_lat, origin_lng, dest_lat, dest_lng, rules)


def compute_delivery_fee(rental_subtotal: int, rules: Optional[Dict[str, Any]] = None) -> int:
    r = rules or get_delivery_rules()
    free_above = int(r.get("freeDeliveryAbove", 1200))
    flat_fee = int(r.get("flatDeliveryFee", 99))
    if rental_subtotal >= free_above:
        return 0
    return max(0, flat_fee)


def compute_delivery_estimate(
    *,
    distance_km: float,
    route_duration_min: Optional[int] = None,
    route_polyline: Optional[List[List[float]]] = None,
    source: str = "approx",
    confirmed_at: Optional[datetime] = None,
    rental_start_iso: Optional[str] = None,
    rental_subtotal: int = 0,
    rules: Optional[Dict[str, Any]] = None,
) -> Dict[str, Any]:
    """Build authoritative delivery ETA, fee, serviceability & stage timestamps."""
    r = rules or get_delivery_rules()
    now_dt = (confirmed_at or datetime.now(timezone.utc)).astimezone(timezone.utc)
    max_km = float(r.get("maxKm", 500.0))
    serviceable = distance_km <= max_km

    qc_hours = float(r.get("qualityCheckHours", 2.0))
    dispatch_hours = float(r.get("dispatchBufferHours", 2.0))
    urban_max = float(r.get("urbanMaxKm", 50.0))
    urban_speed = max(1.0, float(r.get("urbanSpeedKmh", 25.0)))
    urban_buf_min = float(r.get("urbanBufferMin", 30.0))
    inter_speed = max(1.0, float(r.get("intercitySpeedKmh", 40.0)))
    inter_buf_hours = float(r.get("intercityBufferHours", 24.0))

    qc_at = now_dt + timedelta(hours=qc_hours)
    if distance_km < 10.0:
        # Same-day urban delivery
        travel_min = (distance_km / urban_speed) * 60.0 + urban_buf_min
        ofd_at = qc_at + timedelta(hours=min(1.5, dispatch_hours))
        eta_at = ofd_at + timedelta(minutes=max(30, round(travel_min)))
        tier = "same_day"
    elif distance_km <= urban_max:
        # Next-day local delivery
        travel_min = (distance_km / urban_speed) * 60.0 + urban_buf_min
        ofd_at = qc_at + timedelta(hours=dispatch_hours + 8)
        eta_at = ofd_at + timedelta(minutes=max(60, round(travel_min)))
        tier = "next_day"
    else:
        # Intercity multi-day delivery
        travel_hours = (distance_km / inter_speed) + inter_buf_hours
        ofd_at = qc_at + timedelta(hours=dispatch_hours + 12)
        eta_at = ofd_at + timedelta(hours=max(12, round(travel_hours)))
        tier = "intercity"

    effective_dur_min = int(route_duration_min or max(15, round((eta_at - ofd_at).total_seconds() / 60)))
    start_conflict = False
    if rental_start_iso:
        try:
            start_end_of_day = datetime.strptime(rental_start_iso[:10], "%Y-%m-%d").replace(
                hour=23, minute=59, tzinfo=timezone.utc
            )
            start_conflict = eta_at > start_end_of_day
        except Exception:
            start_conflict = False

    fee = compute_delivery_fee(rental_subtotal, r)
    return {
        "distanceKm": round(float(distance_km), 2),
        "durationMin": effective_dur_min,
        "routePolyline": route_polyline or [],
        "source": source if source in ("ors", "approx") else "approx",
        "tier": tier,
        "serviceable": serviceable,
        "maxKm": max_km,
        "deliveryFee": fee,
        "etaAt": eta_at.isoformat(),
        "startDateConflict": start_conflict,
        "stageTimestamps": {
            "confirmed": now_dt.isoformat(),
            "quality_check": qc_at.isoformat(),
            "out_for_delivery": ofd_at.isoformat(),
            "delivered": eta_at.isoformat(),
        },
        "attribution": "Route © OpenRouteService" if source == "ors" else "Estimated straight-line road factor (1.3×)",
    }


def mask_pickup_location(lat: float, lng: float) -> Dict[str, float]:
    """Return approximate pickup area (~1km grid) so renter never sees provider's exact address."""
    return {"lat": round(float(lat), 2), "lng": round(float(lng), 2)}


async def _respect_nominatim_throttle() -> None:
    global _last_nominatim_ts
    async with _nominatim_lock:
        elapsed = time.monotonic() - _last_nominatim_ts
        if elapsed < 1.05:
            await asyncio.sleep(1.05 - elapsed)
        _last_nominatim_ts = time.monotonic()


async def nominatim_search(query: str, limit: int = 5) -> List[Dict[str, Any]]:
    """Submit-only address search (never called per keystroke)."""
    clean = (query or "").strip()
    if len(clean) < 3:
        return []
    cfg = get_app_config_public()
    map_cfg = cfg.get("map") or {}
    if not map_cfg.get("geocodingEnabled", True):
        return []
    if is_near_limit("nominatim", 0.90):
        increment_quota("nominatim", is_fallback=True)
        return []

    cache_key = f"nom_q_{clean.lower()[:80]}_{limit}"
    hit, cached = cache_get(cache_key)
    if hit and isinstance(cached, list):
        return cached

    settings = get_settings()
    await _respect_nominatim_throttle()
    try:
        async with httpx.AsyncClient(timeout=8.0) as client:
            resp = await client.get(
                f"{settings.nominatim_base_url.rstrip('/')}/search",
                params={
                    "q": clean,
                    "format": "jsonv2",
                    "limit": max(1, min(6, limit)),
                    "countrycodes": "in",
                    "addressdetails": 1,
                },
                headers={"User-Agent": settings.nominatim_user_agent},
            )
        if resp.status_code in (403, 429):
            increment_quota("nominatim", is_error=True, is_fallback=True)
            return []
        resp.raise_for_status()
        rows = resp.json() or []
        results = []
        for row in rows:
            addr = row.get("address") or {}
            results.append(
                {
                    "displayName": str(row.get("display_name") or ""),
                    "lat": float(row.get("lat") or 0),
                    "lng": float(row.get("lon") or 0),
                    "city": addr.get("city") or addr.get("town") or addr.get("county") or "",
                    "state": addr.get("state") or "",
                    "pincode": str(addr.get("postcode") or "")[:6],
                    "area": addr.get("suburb") or addr.get("neighbourhood") or addr.get("road") or "",
                }
            )
        increment_quota("nominatim")
        cache_set(cache_key, results, ttl_seconds=86400 * 30)
        return results
    except Exception:
        increment_quota("nominatim", is_error=True, is_fallback=True)
        return []


async def nominatim_reverse(lat: float, lng: float) -> Optional[Dict[str, Any]]:
    cfg = get_app_config_public()
    map_cfg = cfg.get("map") or {}
    if not map_cfg.get("geocodingEnabled", True):
        return None
    if is_near_limit("nominatim", 0.90):
        increment_quota("nominatim", is_fallback=True)
        return None

    r_lat, r_lng = _round_coord(lat), _round_coord(lng)
    cache_key = f"nom_r_{r_lat}_{r_lng}"
    hit, cached = cache_get(cache_key)
    if hit and isinstance(cached, dict):
        return cached

    settings = get_settings()
    await _respect_nominatim_throttle()
    try:
        async with httpx.AsyncClient(timeout=8.0) as client:
            resp = await client.get(
                f"{settings.nominatim_base_url.rstrip('/')}/reverse",
                params={"lat": r_lat, "lon": r_lng, "format": "jsonv2", "addressdetails": 1},
                headers={"User-Agent": settings.nominatim_user_agent},
            )
        if resp.status_code in (403, 429):
            increment_quota("nominatim", is_error=True, is_fallback=True)
            return None
        resp.raise_for_status()
        row = resp.json() or {}
        addr = row.get("address") or {}
        result = {
            "displayName": str(row.get("display_name") or ""),
            "lat": float(lat),
            "lng": float(lng),
            "city": addr.get("city") or addr.get("town") or addr.get("county") or "",
            "state": addr.get("state") or "",
            "pincode": str(addr.get("postcode") or "")[:6],
            "area": addr.get("suburb") or addr.get("neighbourhood") or addr.get("village") or "",
            "street": addr.get("road") or "",
        }
        increment_quota("nominatim")
        cache_set(cache_key, result, ttl_seconds=86400 * 30)
        return result
    except Exception:
        increment_quota("nominatim", is_error=True, is_fallback=True)
        return None
