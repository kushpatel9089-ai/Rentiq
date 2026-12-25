"""Server-side quota counter and caching helper for free-tier external APIs.

Tracks daily call counts in Firestore `quota/{service}` (with in-memory fast path
so quota exhaustion or offline dev never crashes requests). Provides TTL caching
for routing, geocoding, and AI responses so the free stack stays at ₹0.
"""
from __future__ import annotations

import hashlib
import time
from datetime import datetime, timezone
from typing import Any, Dict, Optional, Tuple

from app.services.store import store

DEFAULT_LIMITS = {
    "ors": 2000,
    "nominatim": 2000,
    "gemini": 500,
}

# Lightweight in-process cache: key -> (expires_at_epoch, value)
_mem_cache: Dict[str, Tuple[float, Any]] = {}
_cache_stats = {"hits": 0, "misses": 0}


def today_utc_str() -> str:
    return datetime.now(timezone.utc).strftime("%Y-%m-%d")


def make_cache_key(prefix: str, raw: str) -> str:
    digest = hashlib.sha256(raw.encode("utf-8")).hexdigest()[:24]
    return f"{prefix}_{digest}"


def cache_get(key: str) -> Tuple[bool, Any]:
    now = time.time()
    entry = _mem_cache.get(key)
    if entry and entry[0] > now:
        _cache_stats["hits"] += 1
        return True, entry[1]
    if entry:
        _mem_cache.pop(key, None)

    # Check Firestore api_cache only on miss
    try:
        doc = store.get_doc("api_cache", key)
        if doc:
            exp = float(doc.get("expiresAtEpoch", 0) or 0)
            if exp > now:
                val = doc.get("value")
                _mem_cache[key] = (exp, val)
                _cache_stats["hits"] += 1
                return True, val
    except Exception:
        pass

    _cache_stats["misses"] += 1
    return False, None


def cache_set(key: str, value: Any, ttl_seconds: int = 86400 * 30, persist: bool = True) -> None:
    exp = time.time() + max(60, ttl_seconds)
    # Keep memory bounded
    if len(_mem_cache) > 500:
        oldest_key = min(_mem_cache, key=lambda k: _mem_cache[k][0])
        _mem_cache.pop(oldest_key, None)
    _mem_cache[key] = (exp, value)
    if persist:
        try:
            store.set_doc(
                "api_cache",
                key,
                {
                    "value": value,
                    "expiresAtEpoch": exp,
                    "updatedAt": datetime.now(timezone.utc).isoformat(),
                },
                merge=True,
            )
        except Exception:
            pass


def get_app_config_public() -> Dict[str, Any]:
    try:
        return store.get_doc("app_config", "public") or {}
    except Exception:
        return {}


def get_daily_limit(service: str) -> int:
    cfg = get_app_config_public()
    if service == "ors":
        d_cfg = cfg.get("delivery") or {}
        return max(1, int(d_cfg.get("orsDailyLimit") or DEFAULT_LIMITS["ors"]))
    if service == "gemini":
        ai_cfg = cfg.get("ai") or {}
        limits = ai_cfg.get("limits") or {}
        return max(1, int(limits.get("globalDailyLimit") or DEFAULT_LIMITS["gemini"]))
    if service == "nominatim":
        m_cfg = cfg.get("map") or {}
        return max(1, int(m_cfg.get("nominatimDailyLimit") or DEFAULT_LIMITS["nominatim"]))
    return DEFAULT_LIMITS.get(service, 500)


def get_quota_doc(service: str) -> Dict[str, Any]:
    today = today_utc_str()
    try:
        doc = store.get_doc("quota", service) or {}
    except Exception:
        doc = {}
    if doc.get("date") != today:
        return {"service": service, "date": today, "count": 0, "errors": 0, "fallbackCount": 0}
    return {
        "service": service,
        "date": today,
        "count": int(doc.get("count") or 0),
        "errors": int(doc.get("errors") or 0),
        "fallbackCount": int(doc.get("fallbackCount") or 0),
    }


def is_near_limit(service: str, switch_ratio: float = 0.80) -> bool:
    doc = get_quota_doc(service)
    limit = get_daily_limit(service)
    return doc["count"] >= int(limit * switch_ratio)


def increment_quota(
    service: str,
    *,
    is_error: bool = False,
    is_fallback: bool = False,
) -> Dict[str, Any]:
    doc = get_quota_doc(service)
    doc["count"] += 1 if not is_fallback else 0
    if is_error:
        doc["errors"] += 1
    if is_fallback:
        doc["fallbackCount"] += 1
    doc["updatedAt"] = datetime.now(timezone.utc).isoformat()
    try:
        store.set_doc("quota", service, doc, merge=True)
    except Exception:
        pass
    return doc


def get_free_limits_snapshot() -> Dict[str, Any]:
    cfg = get_app_config_public()
    delivery_cfg = cfg.get("delivery") or {}
    map_cfg = cfg.get("map") or {}
    ai_cfg = cfg.get("ai") or {}

    services = {}
    any_alert_80 = False
    for svc in ("ors", "nominatim", "gemini"):
        q = get_quota_doc(svc)
        limit = get_daily_limit(svc)
        ratio = round((q["count"] / limit), 3) if limit > 0 else 0.0
        alert = ratio >= 0.80
        if alert:
            any_alert_80 = True
        services[svc] = {
            **q,
            "limit": limit,
            "usagePct": round(ratio * 100, 1),
            "alert80": alert,
        }

    total_cache_ops = _cache_stats["hits"] + _cache_stats["misses"]
    cache_hit_rate = (
        round((_cache_stats["hits"] / total_cache_ops) * 100, 1)
        if total_cache_ops > 0
        else 0.0
    )

    return {
        "date": today_utc_str(),
        "services": services,
        "anyAlert80": any_alert_80,
        "cache": {
            "hits": _cache_stats["hits"],
            "misses": _cache_stats["misses"],
            "hitRatePct": cache_hit_rate,
        },
        "fallbacks": {
            "approxDistanceActive": services["ors"]["alert80"],
            "aiBusyActive": services["gemini"]["alert80"],
        },
        "switches": {
            "routingEnabled": delivery_cfg.get("routingEnabled", True),
            "geocodingEnabled": map_cfg.get("geocodingEnabled", True),
            "aiEnabled": ai_cfg.get("enabled", True),
        },
        "config": {
            "map": map_cfg,
            "delivery": delivery_cfg,
            "ai": ai_cfg,
        },
    }


def reset_cache_for_tests() -> None:
    _mem_cache.clear()
    _cache_stats["hits"] = 0
    _cache_stats["misses"] = 0
