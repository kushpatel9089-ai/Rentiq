from __future__ import annotations

import calendar
import csv
import io
import logging
import math
import re
import threading
import time
from collections import defaultdict
from datetime import date, datetime, timedelta, timezone
from typing import Any, Dict, Iterable, Iterator, List, Optional, Tuple

from app.core.config import get_settings
from app.core.firebase import get_db
from app.services.store import IST, now_iso, store, to_ist

logger = logging.getLogger("rentiq.analytics")

ANALYTICS_SCHEMA_VERSION = 1

# Confirmed bookings that were NOT cancelled or rejected count as sales.
SALE_STAGES = frozenset({
    "confirmed",
    "qr_verified",
    "pending_handover",
    "out_for_delivery",
    "in_transit",
    "in_use",
    "return_requested",
    "pickup_scheduled",
    "pickup_started",
    "picked_up",
    "return_inspection",
    "overdue",
    "returned",
    "completed",
})

ACTIVE_FUTURE_STAGES = frozenset({
    "confirmed",
    "qr_verified",
    "pending_handover",
    "out_for_delivery",
    "in_transit",
    "in_use",
    "return_requested",
    "pickup_scheduled",
    "pickup_started",
    "picked_up",
    "return_inspection",
    "overdue",
})

DEFAULT_ANALYTICS_CONFIG: Dict[str, Any] = {
    "peakMultiplier": 1.5,
    "peakMinRentals": 5,
    "dateBasis": "start",  # "start" (rental start date) | "order" (order createdAt)
    "quarterMode": "calendar",  # "calendar" (Jan-Mar..Oct-Dec) | "financial_year" (Apr-Mar)
    "leadDays": 30,
    "bookedLookaheadDays": 90,
    "stockBufferPercent": 20,
    "growthCapFactor": 1.5,
    "bookedAlertsEnabled": True,
    "forecastAlertsEnabled": True,
    "cityAliases": {
        "bangalore": "Bengaluru",
        "bengaluru": "Bengaluru",
        "bombay": "Mumbai",
        "mumbai": "Mumbai",
        "calcutta": "Kolkata",
        "kolkata": "Kolkata",
        "madras": "Chennai",
        "chennai": "Chennai",
        "new delhi": "Delhi",
        "delhi": "Delhi",
        "gurgaon": "Gurugram",
        "gurugram": "Gurugram",
        "baroda": "Vadodara",
        "vadodara": "Vadodara",
        "ahmadabad": "Ahmedabad",
        "ahmedabad": "Ahmedabad",
        "poona": "Pune",
        "pune": "Pune",
    },
}

_API_CACHE: Dict[str, Tuple[float, Any]] = {}
_API_CACHE_TTL_SEC = 300.0  # 5 minutes
_API_CACHE_LOCK = threading.Lock()
_DEMO_TXN_LOCK = threading.Lock()

MONTH_NAMES = (
    "",
    "January",
    "February",
    "March",
    "April",
    "May",
    "June",
    "July",
    "August",
    "September",
    "October",
    "November",
    "December",
)
SHORT_MONTHS = ("", "Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec")


def clear_analytics_cache() -> None:
    with _API_CACHE_LOCK:
        _API_CACHE.clear()


def _cache_get(key: str) -> Optional[Any]:
    if get_settings().demo_mode:
        return None
    with _API_CACHE_LOCK:
        hit = _API_CACHE.get(key)
        if hit and (time.monotonic() - hit[0]) < _API_CACHE_TTL_SEC:
            return hit[1]
    return None


def _cache_set(key: str, value: Any) -> Any:
    if not get_settings().demo_mode:
        with _API_CACHE_LOCK:
            _API_CACHE[key] = (time.monotonic(), value)
    return value


def get_analytics_config() -> Dict[str, Any]:
    """Load `app_config/analytics` merged over safe defaults."""
    raw = store.get_doc("app_config", "analytics") or {}
    cfg = dict(DEFAULT_ANALYTICS_CONFIG)
    aliases = dict(DEFAULT_ANALYTICS_CONFIG["cityAliases"])
    if isinstance(raw.get("cityAliases"), dict):
        for k, v in raw["cityAliases"].items():
            ck = _clean_spaces(str(k)).lower()
            cv = _clean_spaces(str(v))
            if ck and cv:
                aliases[ck] = cv
    for k in (
        "peakMultiplier",
        "peakMinRentals",
        "dateBasis",
        "quarterMode",
        "leadDays",
        "bookedLookaheadDays",
        "stockBufferPercent",
        "growthCapFactor",
        "bookedAlertsEnabled",
        "forecastAlertsEnabled",
    ):
        if k in raw and raw[k] is not None:
            cfg[k] = raw[k]
    cfg["peakMultiplier"] = max(1.0, min(10.0, float(cfg["peakMultiplier"])))
    cfg["peakMinRentals"] = max(1, min(1000, int(cfg["peakMinRentals"])))
    cfg["dateBasis"] = "order" if str(cfg["dateBasis"]).lower() == "order" else "start"
    cfg["quarterMode"] = (
        "financial_year" if str(cfg["quarterMode"]).lower() == "financial_year" else "calendar"
    )
    cfg["leadDays"] = max(1, min(180, int(cfg["leadDays"])))
    cfg["bookedLookaheadDays"] = max(7, min(365, int(cfg["bookedLookaheadDays"])))
    cfg["stockBufferPercent"] = max(0, min(90, int(cfg["stockBufferPercent"])))
    cfg["growthCapFactor"] = max(1.0, min(5.0, float(cfg["growthCapFactor"])))
    cfg["bookedAlertsEnabled"] = bool(cfg["bookedAlertsEnabled"])
    cfg["forecastAlertsEnabled"] = bool(cfg["forecastAlertsEnabled"])
    cfg["cityAliases"] = aliases
    return cfg


def update_analytics_config(updates: Dict[str, Any], *, actor: str = "Admin") -> Dict[str, Any]:
    current = get_analytics_config()
    merged = dict(current)
    for key in (
        "peakMultiplier",
        "peakMinRentals",
        "dateBasis",
        "quarterMode",
        "leadDays",
        "bookedLookaheadDays",
        "stockBufferPercent",
        "growthCapFactor",
        "bookedAlertsEnabled",
        "forecastAlertsEnabled",
        "cityAliases",
    ):
        if key in updates and updates[key] is not None:
            merged[key] = updates[key]
    merged["peakMultiplier"] = max(1.0, min(10.0, float(merged["peakMultiplier"])))
    merged["peakMinRentals"] = max(1, min(1000, int(merged["peakMinRentals"])))
    merged["dateBasis"] = "order" if str(merged["dateBasis"]).lower() == "order" else "start"
    merged["quarterMode"] = (
        "financial_year" if str(merged["quarterMode"]).lower() == "financial_year" else "calendar"
    )
    merged["leadDays"] = max(1, min(180, int(merged["leadDays"])))
    merged["bookedLookaheadDays"] = max(7, min(365, int(merged["bookedLookaheadDays"])))
    merged["stockBufferPercent"] = max(0, min(90, int(merged["stockBufferPercent"])))
    merged["growthCapFactor"] = max(1.0, min(5.0, float(merged["growthCapFactor"])))
    merged["bookedAlertsEnabled"] = bool(merged["bookedAlertsEnabled"])
    merged["forecastAlertsEnabled"] = bool(merged["forecastAlertsEnabled"])
    if isinstance(merged.get("cityAliases"), dict):
        merged["cityAliases"] = {
            _clean_spaces(str(k)).lower(): _clean_spaces(str(v))
            for k, v in merged["cityAliases"].items()
            if _clean_spaces(str(k)) and _clean_spaces(str(v))
        }
    merged["updatedAt"] = now_iso()
    merged["updatedBy"] = actor
    store.set_doc("app_config", "analytics", merged, merge=True)
    clear_analytics_cache()
    store.add_audit(f"{actor} updated Demand & Stock settings", action="analytics_settings_updated")
    return get_analytics_config()


def _clean_spaces(text: str) -> str:
    return re.sub(r"\s+", " ", str(text or "")).strip()


def normalize_city(raw_city: Any, aliases: Optional[Dict[str, str]] = None) -> Tuple[str, str]:
    """Return `(cityKey, cityName)` using trim, case-fold, and alias mapping."""
    cleaned = _clean_spaces(str(raw_city or ""))
    if not cleaned:
        return "unknown", "Unknown"
    alias_map = aliases if aliases is not None else DEFAULT_ANALYTICS_CONFIG["cityAliases"]
    folded = cleaned.lower()
    canonical = alias_map.get(folded)
    if canonical:
        label = canonical
    else:
        label = cleaned if any(ch.isupper() for ch in cleaned) else cleaned.title()
    city_key = re.sub(r"[^a-z0-9]+", "_", label.lower()).strip("_") or "unknown"
    return city_key, label


def extract_booking_city(booking: Dict[str, Any], aliases: Optional[Dict[str, str]] = None) -> Tuple[str, str]:
    addr = booking.get("addressSnapshot")
    if isinstance(addr, dict):
        raw = addr.get("city") or addr.get("town") or ""
        if _clean_spaces(str(raw)):
            return normalize_city(raw, aliases)
    for fallback_key in ("city", "deliveryCity", "userCity"):
        val = booking.get(fallback_key)
        if _clean_spaces(str(val or "")):
            return normalize_city(val, aliases)
    return "unknown", "Unknown"


def is_sale_booking(booking: Dict[str, Any]) -> bool:
    stage = str(booking.get("stage") or booking.get("status") or "").strip().lower()
    return stage in SALE_STAGES


def extract_rent_revenue(booking: Dict[str, Any]) -> int:
    """Rent only (without deposit and tax)."""
    base = booking.get("baseSubtotal")
    if base is not None and _safe_num(base) >= 0:
        return max(0, int(round(_safe_num(base))))
    subtotal = booking.get("subtotal")
    tax = _safe_num(booking.get("taxAmount"))
    if subtotal is not None and _safe_num(subtotal) >= 0:
        return max(0, int(round(_safe_num(subtotal) - tax)))
    total = _safe_num(booking.get("totalAmount"))
    deposit = _safe_num(booking.get("escrowAmount"))
    delivery = _safe_num(booking.get("deliveryFee"))
    return max(0, int(round(total - deposit - tax - delivery)))


def _safe_num(v: Any) -> float:
    try:
        return float(v or 0)
    except Exception:
        return 0.0


def stock_of_product(product: Optional[Dict[str, Any]]) -> int:
    if not product:
        return 1
    if product.get("stock") is not None:
        return max(0, int(_safe_num(product.get("stock"))))
    if product.get("quantity") is not None:
        return max(0, int(_safe_num(product.get("quantity"))))
    return 1


def parse_date_ist(raw: Any) -> Optional[date]:
    if not raw:
        return None
    if isinstance(raw, datetime):
        dt = raw if raw.tzinfo else raw.replace(tzinfo=timezone.utc)
        return dt.astimezone(IST).date()
    if isinstance(raw, date):
        return raw
    text = str(raw).strip()
    if not text:
        return None
    # Pure YYYY-MM-DD stays on that IST calendar date without shifting by timezone.
    if re.fullmatch(r"\d{4}-\d{2}-\d{2}", text):
        try:
            return datetime.strptime(text, "%Y-%m-%d").date()
        except ValueError:
            return None
    dt_ist = to_ist(text)
    if dt_ist is not None:
        return dt_ist.date()
    try:
        return datetime.strptime(text[:10], "%Y-%m-%d").date()
    except ValueError:
        return None


def parse_month_key(raw: str) -> str:
    text = str(raw or "").strip()
    if re.fullmatch(r"\d{4}-\d{2}", text):
        yr, mo = int(text[:4]), int(text[5:7])
        if 1 <= mo <= 12:
            return f"{yr:04d}-{mo:02d}"
    d = parse_date_ist(text)
    if d:
        return f"{d.year:04d}-{d.month:02d}"
    raise ValueError(f"Invalid month '{raw}'. Expected YYYY-MM.")


def today_ist_date() -> date:
    return datetime.now(IST).date()


def booking_date_range(booking: Dict[str, Any]) -> Tuple[date, date]:
    start_d = (
        parse_date_ist(booking.get("startDateIso"))
        or parse_date_ist(booking.get("startDate"))
        or parse_date_ist(booking.get("createdAt"))
        or today_ist_date()
    )
    end_d = parse_date_ist(booking.get("endDateIso")) or parse_date_ist(booking.get("endDate"))
    if end_d is None or end_d <= start_d:
        days = max(1, int(_safe_num(booking.get("days")) or 1))
        end_d = start_d + timedelta(days=days)
    return start_d, end_d


def booking_anchor_month(booking: Dict[str, Any], date_basis: str = "start") -> str:
    if date_basis == "order":
        d = parse_date_ist(booking.get("createdAt")) or parse_date_ist(booking.get("startDateIso")) or today_ist_date()
    else:
        d = parse_date_ist(booking.get("startDateIso")) or parse_date_ist(booking.get("startDate")) or parse_date_ist(booking.get("createdAt")) or today_ist_date()
    return f"{d.year:04d}-{d.month:02d}"


def month_bounds(month_key: str) -> Tuple[date, date]:
    yr, mo = int(month_key[:4]), int(month_key[5:7])
    last_day = calendar.monthrange(yr, mo)[1]
    return date(yr, mo, 1), date(yr, mo, last_day)


def compute_daily_units_in_month(start_d: date, end_d: date, anchor_month: str, quantity: int) -> Dict[str, int]:
    """Return map of day-of-month ('01'..'31') -> quantity for days overlapping anchor_month.

    Uses half-open interval [start_d, end_d) matching booking availability logic.
    """
    m_start, m_end = month_bounds(anchor_month)
    eff_start = max(start_d, m_start)
    eff_end_excl = min(end_d, m_end + timedelta(days=1))
    out: Dict[str, int] = {}
    if eff_end_excl <= eff_start:
        # Fallback for order-date basis where booking start falls in another month
        return out
    cur = eff_start
    qty = max(1, int(quantity))
    while cur < eff_end_excl:
        out[f"{cur.day:02d}"] = qty
        cur += timedelta(days=1)
    return out


def month_label(month_key: str) -> str:
    yr, mo = int(month_key[:4]), int(month_key[5:7])
    return f"{MONTH_NAMES[mo]} {yr}"


def period_key_for_month(month_key: str, period: str = "month", quarter_mode: str = "calendar") -> str:
    yr, mo = int(month_key[:4]), int(month_key[5:7])
    if period == "month":
        return f"{yr:04d}-{mo:02d}"
    if quarter_mode == "financial_year":
        fy_start = yr if mo >= 4 else yr - 1
        fy_end_short = (fy_start + 1) % 100
        fy_label = f"FY{fy_start}-{fy_end_short:02d}"
        if period == "year":
            return fy_label
        q_num = ((mo - 4) % 12) // 3 + 1
        return f"{fy_label}-Q{q_num}"
    if period == "year":
        return f"{yr:04d}"
    q_num = (mo - 1) // 3 + 1
    return f"{yr:04d}-Q{q_num}"


def period_label(period_key: str, period: str = "month", quarter_mode: str = "calendar") -> str:
    if period == "month":
        return month_label(period_key)
    if period == "year":
        return period_key.replace("FY", "FY ") if period_key.startswith("FY") else period_key
    # Quarter
    if period_key.startswith("FY"):
        fy_part, q_part = period_key.rsplit("-", 1)
        span = {"Q1": "Apr–Jun", "Q2": "Jul–Sep", "Q3": "Oct–Dec", "Q4": "Jan–Mar"}.get(q_part, "")
        return f"{q_part} {fy_part.replace('FY', 'FY ')} ({span})"
    yr_part, q_part = period_key.split("-", 1)
    span = {"Q1": "Jan–Mar", "Q2": "Apr–Jun", "Q3": "Jul–Sep", "Q4": "Oct–Dec"}.get(q_part, "")
    return f"{q_part} {yr_part} ({span})"


def prev_year_period_key(period_key: str, period: str = "month") -> str:
    if period == "month":
        yr, mo = int(period_key[:4]), int(period_key[5:7])
        return f"{yr - 1:04d}-{mo:02d}"
    if period_key.startswith("FY"):
        # FY2026-27 or FY2026-27-Q1
        m = re.match(r"^FY(\d{4})-(\d{2})(.*)$", period_key)
        if m:
            y0 = int(m.group(1)) - 1
            return f"FY{y0}-{(y0 + 1) % 100:02d}{m.group(3)}"
    if period == "year":
        return f"{int(period_key) - 1:04d}"
    yr_part, q_part = period_key.split("-", 1)
    return f"{int(yr_part) - 1:04d}-{q_part}"


def shift_month(month_key: str, delta_months: int) -> str:
    yr, mo = int(month_key[:4]), int(month_key[5:7])
    total = (yr * 12 + (mo - 1)) + delta_months
    return f"{total // 12:04d}-{(total % 12) + 1:02d}"


def enumerate_months(from_month: str, to_month: str) -> List[str]:
    out: List[str] = []
    cur = from_month
    guard = 0
    while cur <= to_month and guard < 120:
        out.append(cur)
        cur = shift_month(cur, 1)
        guard += 1
    return out


def build_booking_contribution(
    booking: Dict[str, Any],
    *,
    products_map: Optional[Dict[str, Dict[str, Any]]] = None,
    config: Optional[Dict[str, Any]] = None,
) -> Dict[str, Any]:
    cfg = config or get_analytics_config()
    product_id = str(booking.get("productId") or "").strip() or "unknown_product"
    product = (products_map or {}).get(product_id) or {}
    if not product and products_map is None and product_id != "unknown_product":
        product = store.get_doc("products", product_id) or {}
    category_id = str(booking.get("categoryId") or product.get("categoryId") or "uncategorized")
    category_name = str(booking.get("categoryName") or product.get("categoryName") or "Other")
    provider_id = str(booking.get("providerId") or product.get("providerId") or "")
    product_title = str(booking.get("productTitle") or product.get("title") or product_id)

    date_basis = str(cfg.get("dateBasis") or "start")
    anchor_month = booking_anchor_month(booking, date_basis=date_basis)
    start_d, end_d = booking_date_range(booking)
    days = max(1, int(_safe_num(booking.get("days")) or max(1, (end_d - start_d).days)))
    quantity = max(1, int(_safe_num(booking.get("quantity")) or 1))
    revenue = extract_rent_revenue(booking)
    city_key, city_name = extract_booking_city(booking, cfg.get("cityAliases"))
    daily_units = compute_daily_units_in_month(start_d, end_d, anchor_month, quantity)

    return {
        "version": ANALYTICS_SCHEMA_VERSION,
        "applied": True,
        "dateBasis": date_basis,
        "month": anchor_month,
        "productId": product_id,
        "productTitle": product_title,
        "categoryId": category_id,
        "categoryName": category_name,
        "providerId": provider_id,
        "cityKey": city_key,
        "cityName": city_name,
        "rentals": 1,
        "rentalDays": days,
        "revenue": revenue,
        "quantity": quantity,
        "dailyUnits": daily_units,
    }


def _contributions_equal(a: Dict[str, Any], b: Dict[str, Any]) -> bool:
    keys = (
        "version",
        "dateBasis",
        "month",
        "productId",
        "categoryId",
        "providerId",
        "cityKey",
        "rentals",
        "rentalDays",
        "revenue",
        "quantity",
        "dailyUnits",
    )
    return all(a.get(k) == b.get(k) for k in keys)


def _apply_delta_to_product_doc(
    existing: Optional[Dict[str, Any]],
    contrib: Dict[str, Any],
    sign: int,
) -> Dict[str, Any]:
    doc = dict(existing or {})
    doc["id"] = f"{contrib['productId']}__{contrib['month']}"
    doc["productId"] = contrib["productId"]
    doc["productTitle"] = contrib.get("productTitle") or doc.get("productTitle") or contrib["productId"]
    doc["categoryId"] = contrib.get("categoryId") or doc.get("categoryId") or "uncategorized"
    doc["categoryName"] = contrib.get("categoryName") or doc.get("categoryName") or "Other"
    doc["providerId"] = contrib.get("providerId") or doc.get("providerId") or ""
    doc["month"] = contrib["month"]
    doc["rentals"] = max(0, int(_safe_num(doc.get("rentals"))) + sign * int(contrib["rentals"]))
    doc["rentalDays"] = max(0, int(_safe_num(doc.get("rentalDays"))) + sign * int(contrib["rentalDays"]))
    doc["revenue"] = max(0, int(_safe_num(doc.get("revenue"))) + sign * int(contrib["revenue"]))

    cb = dict(doc.get("cityBreakdown") or {})
    ck = contrib["cityKey"]
    c_entry = dict(cb.get(ck) or {"cityKey": ck, "cityName": contrib["cityName"], "rentals": 0, "rentalDays": 0, "revenue": 0})
    c_entry["cityName"] = contrib["cityName"]
    c_entry["rentals"] = max(0, int(_safe_num(c_entry.get("rentals"))) + sign * int(contrib["rentals"]))
    c_entry["rentalDays"] = max(0, int(_safe_num(c_entry.get("rentalDays"))) + sign * int(contrib["rentalDays"]))
    c_entry["revenue"] = max(0, int(_safe_num(c_entry.get("revenue"))) + sign * int(contrib["revenue"]))
    if c_entry["rentals"] <= 0 and c_entry["revenue"] <= 0:
        cb.pop(ck, None)
    else:
        cb[ck] = c_entry
    doc["cityBreakdown"] = cb

    du = {str(k): int(_safe_num(v)) for k, v in (doc.get("dailyUnits") or {}).items()}
    for day_k, qty in (contrib.get("dailyUnits") or {}).items():
        next_q = du.get(str(day_k), 0) + sign * int(qty)
        if next_q <= 0:
            du.pop(str(day_k), None)
        else:
            du[str(day_k)] = next_q
    doc["dailyUnits"] = du
    doc["maxUnitsAtOnce"] = max(du.values(), default=0)
    doc["updatedAt"] = now_iso()
    return doc


def _apply_delta_to_city_doc(
    existing: Optional[Dict[str, Any]],
    contrib: Dict[str, Any],
    sign: int,
) -> Dict[str, Any]:
    doc = dict(existing or {})
    doc["id"] = f"{contrib['cityKey']}__{contrib['month']}"
    doc["cityKey"] = contrib["cityKey"]
    doc["cityName"] = contrib["cityName"]
    doc["month"] = contrib["month"]
    doc["rentals"] = max(0, int(_safe_num(doc.get("rentals"))) + sign * int(contrib["rentals"]))
    doc["rentalDays"] = max(0, int(_safe_num(doc.get("rentalDays"))) + sign * int(contrib["rentalDays"]))
    doc["revenue"] = max(0, int(_safe_num(doc.get("revenue"))) + sign * int(contrib["revenue"]))

    pb = dict(doc.get("topProducts") or {})
    pid = contrib["productId"]
    p_entry = dict(pb.get(pid) or {"productId": pid, "productTitle": contrib["productTitle"], "categoryId": contrib["categoryId"], "rentals": 0, "revenue": 0})
    p_entry["productTitle"] = contrib.get("productTitle") or p_entry.get("productTitle") or pid
    p_entry["categoryId"] = contrib.get("categoryId") or p_entry.get("categoryId") or "uncategorized"
    p_entry["rentals"] = max(0, int(_safe_num(p_entry.get("rentals"))) + sign * int(contrib["rentals"]))
    p_entry["revenue"] = max(0, int(_safe_num(p_entry.get("revenue"))) + sign * int(contrib["revenue"]))
    if p_entry["rentals"] <= 0 and p_entry["revenue"] <= 0:
        pb.pop(pid, None)
    else:
        pb[pid] = p_entry
    doc["topProducts"] = pb
    doc["updatedAt"] = now_iso()
    return doc


def sync_booking_analytics(booking_id: str, *, config: Optional[Dict[str, Any]] = None) -> Dict[str, Any]:
    """Idempotently apply or reverse a single booking inside summary collections.

    Uses `analyticsApplied` marker on `bookings/{booking_id}` so repeated calls
    never double count and cancellations reverse the exact previously applied delta.
    """
    cfg = config or get_analytics_config()
    if get_settings().demo_mode:
        with _DEMO_TXN_LOCK:
            booking = store.get_doc("bookings", booking_id)
            if not booking:
                return {"action": "missing"}
            prev = booking.get("analyticsApplied") if isinstance(booking.get("analyticsApplied"), dict) else None
            prev_applied = bool(prev and prev.get("applied"))
            now_sale = is_sale_booking(booking)

            if now_sale:
                contrib = build_booking_contribution(booking, config=cfg)
                if prev_applied and _contributions_equal(prev, contrib):
                    return {"action": "noop", "applied": True}
                if prev_applied:
                    _apply_delta_store(prev, -1)
                _apply_delta_store(contrib, 1)
                store.update_doc("bookings", booking_id, {"analyticsApplied": contrib})
                clear_analytics_cache()
                return {"action": "updated" if prev_applied else "applied", "month": contrib["month"]}

            if prev_applied:
                _apply_delta_store(prev, -1)
                rev = {**prev, "applied": False, "reversedAt": now_iso()}
                store.update_doc("bookings", booking_id, {"analyticsApplied": rev})
                clear_analytics_cache()
                return {"action": "reversed", "month": prev.get("month")}
            return {"action": "noop", "applied": False}

    # Live Firestore transactional update
    from firebase_admin import firestore as fb_firestore

    db = get_db()
    b_ref = db.collection("bookings").document(booking_id)
    tx = db.transaction()

    @fb_firestore.transactional
    def _txn(transaction):
        b_snap = b_ref.get(transaction=transaction)
        if not b_snap.exists:
            return {"action": "missing"}
        booking = {**(b_snap.to_dict() or {}), "id": booking_id}
        prev = booking.get("analyticsApplied") if isinstance(booking.get("analyticsApplied"), dict) else None
        prev_applied = bool(prev and prev.get("applied"))
        now_sale = is_sale_booking(booking)

        if not now_sale and not prev_applied:
            return {"action": "noop", "applied": False}

        contrib = build_booking_contribution(booking, config=cfg) if now_sale else None
        if now_sale and prev_applied and _contributions_equal(prev, contrib):
            return {"action": "noop", "applied": True}

        # Collect all affected summary doc refs before writing (Firestore read-before-write rule).
        pm_ids = set()
        cm_ids = set()
        if prev_applied:
            pm_ids.add(f"{prev['productId']}__{prev['month']}")
            cm_ids.add(f"{prev['cityKey']}__{prev['month']}")
        if contrib:
            pm_ids.add(f"{contrib['productId']}__{contrib['month']}")
            cm_ids.add(f"{contrib['cityKey']}__{contrib['month']}")

        pm_state = {}
        for pid in pm_ids:
            ref = db.collection("analytics_product_monthly").document(pid)
            snap = ref.get(transaction=transaction)
            pm_state[pid] = (ref, snap.to_dict() if snap.exists else None)

        cm_state = {}
        for cid in cm_ids:
            ref = db.collection("analytics_city_monthly").document(cid)
            snap = ref.get(transaction=transaction)
            cm_state[cid] = (ref, snap.to_dict() if snap.exists else None)

        if prev_applied:
            pid = f"{prev['productId']}__{prev['month']}"
            cid = f"{prev['cityKey']}__{prev['month']}"
            pm_state[pid] = (pm_state[pid][0], _apply_delta_to_product_doc(pm_state[pid][1], prev, -1))
            cm_state[cid] = (cm_state[cid][0], _apply_delta_to_city_doc(cm_state[cid][1], prev, -1))

        if contrib:
            pid = f"{contrib['productId']}__{contrib['month']}"
            cid = f"{contrib['cityKey']}__{contrib['month']}"
            pm_state[pid] = (pm_state[pid][0], _apply_delta_to_product_doc(pm_state[pid][1], contrib, 1))
            cm_state[cid] = (cm_state[cid][0], _apply_delta_to_city_doc(cm_state[cid][1], contrib, 1))

        for ref, data in pm_state.values():
            if data is not None:
                transaction.set(ref, data)
        for ref, data in cm_state.values():
            if data is not None:
                transaction.set(ref, data)

        if contrib:
            transaction.update(b_ref, {"analyticsApplied": contrib})
            return {"action": "updated" if prev_applied else "applied", "month": contrib["month"]}
        rev = {**prev, "applied": False, "reversedAt": now_iso()}
        transaction.update(b_ref, {"analyticsApplied": rev})
        return {"action": "reversed", "month": prev.get("month")}

    res = _txn(tx)
    if res.get("action") in ("applied", "updated", "reversed"):
        store.invalidate_cache("col:analytics_product_monthly")
        store.invalidate_cache("col:analytics_city_monthly")
        store.invalidate_cache(f"doc:bookings:{booking_id}")
        clear_analytics_cache()
    return res


def _apply_delta_store(contrib: Dict[str, Any], sign: int) -> None:
    pm_id = f"{contrib['productId']}__{contrib['month']}"
    cm_id = f"{contrib['cityKey']}__{contrib['month']}"
    pm_doc = _apply_delta_to_product_doc(store.get_doc("analytics_product_monthly", pm_id), contrib, sign)
    cm_doc = _apply_delta_to_city_doc(store.get_doc("analytics_city_monthly", cm_id), contrib, sign)
    store.set_doc("analytics_product_monthly", pm_id, pm_doc, merge=False)
    store.set_doc("analytics_city_monthly", cm_id, cm_doc, merge=False)


def safe_sync_booking_analytics(booking_id: str) -> None:
    """Best-effort hook called by booking routes so summary issues never block live orders."""
    try:
        sync_booking_analytics(booking_id)
    except Exception as exc:
        logger.warning("Analytics sync skipped for booking=%s: %s", booking_id, exc)


def recompute_all_summaries(
    bookings: Iterable[Dict[str, Any]],
    products: Iterable[Dict[str, Any]],
    config: Optional[Dict[str, Any]] = None,
) -> Tuple[Dict[str, Dict[str, Any]], Dict[str, Dict[str, Any]], Dict[str, Dict[str, Any]]]:
    """Pure recount from raw bookings. Returns `(product_monthly, city_monthly, markers)`."""
    cfg = config or get_analytics_config()
    products_map = {str(p.get("id")): p for p in products if p.get("id")}
    pm_docs: Dict[str, Dict[str, Any]] = {}
    cm_docs: Dict[str, Dict[str, Any]] = {}
    markers: Dict[str, Dict[str, Any]] = {}

    for b in bookings:
        bid = str(b.get("id") or "")
        if not bid or not is_sale_booking(b):
            continue
        contrib = build_booking_contribution(b, products_map=products_map, config=cfg)
        pid = f"{contrib['productId']}__{contrib['month']}"
        cid = f"{contrib['cityKey']}__{contrib['month']}"
        pm_docs[pid] = _apply_delta_to_product_doc(pm_docs.get(pid), contrib, 1)
        cm_docs[cid] = _apply_delta_to_city_doc(cm_docs.get(cid), contrib, 1)
        markers[bid] = contrib

    return pm_docs, cm_docs, markers


def compare_summaries(
    expected: Dict[str, Dict[str, Any]],
    actual: Dict[str, Dict[str, Any]],
    *,
    kind: str,
) -> List[Dict[str, Any]]:
    """Report any mismatch between a fresh recount and stored summary docs."""
    mismatches: List[Dict[str, Any]] = []
    all_keys = sorted(set(expected.keys()) | set(actual.keys()))
    for key in all_keys:
        e = expected.get(key)
        a = actual.get(key)
        if e and not a:
            if int(_safe_num(e.get("rentals"))) > 0:
                mismatches.append({"kind": kind, "id": key, "issue": "missing_in_store", "expectedRentals": e["rentals"]})
            continue
        if a and not e:
            if int(_safe_num(a.get("rentals"))) > 0:
                mismatches.append({"kind": kind, "id": key, "issue": "extra_in_store", "actualRentals": a["rentals"]})
            continue
        for field in ("rentals", "rentalDays", "revenue"):
            ev = int(_safe_num(e.get(field)))
            av = int(_safe_num(a.get(field)))
            if ev != av:
                mismatches.append({"kind": kind, "id": key, "field": field, "expected": ev, "actual": av})
    return mismatches


def _load_summary_docs(collection_name: str) -> List[Dict[str, Any]]:
    return store.list_collection(collection_name)


def _season_phrase(peak_months: List[int]) -> str:
    if not peak_months:
        return ""
    names = [MONTH_NAMES[m] for m in sorted(set(peak_months)) if 1 <= m <= 12]
    if len(names) == 1:
        return names[0]
    if len(names) == 2:
        return f"{names[0]} and {names[1]}"
    return f"{', '.join(names[:-1])} and {names[-1]}"


def _pct_change(current: float, previous: float) -> Optional[float]:
    if previous <= 0:
        return None
    return round(((current - previous) / previous) * 100.0, 1)


def get_product_demand(
    *,
    product_id: str = "all",
    category_id: str = "all",
    from_month: Optional[str] = None,
    to_month: Optional[str] = None,
    period: str = "month",
    measure: str = "rentals",
    date_basis: Optional[str] = None,
    quarter_mode: Optional[str] = None,
) -> Dict[str, Any]:
    cfg = get_analytics_config()
    eff_period = period if period in ("month", "quarter", "year") else "month"
    eff_measure = measure if measure in ("rentals", "rentalDays", "revenue", "maxUnitsAtOnce") else "rentals"
    eff_qmode = quarter_mode if quarter_mode in ("calendar", "financial_year") else cfg["quarterMode"]
    eff_basis = date_basis if date_basis in ("start", "order") else cfg["dateBasis"]

    today = today_ist_date()
    default_to = f"{today.year:04d}-{today.month:02d}"
    default_from = shift_month(default_to, -11)
    f_month = parse_month_key(from_month) if from_month else default_from
    t_month = parse_month_key(to_month) if to_month else default_to
    if f_month > t_month:
        f_month, t_month = t_month, f_month

    cache_key = f"pd:{product_id}:{category_id}:{f_month}:{t_month}:{eff_period}:{eff_measure}:{eff_qmode}:{eff_basis}"
    cached = _cache_get(cache_key)
    if cached is not None:
        return cached

    # If user explicitly flips dateBasis away from stored summary basis, compute in-memory safely.
    if eff_basis != cfg["dateBasis"]:
        pm_map, _, _ = recompute_all_summaries(
            store.list_collection("bookings"),
            store.list_collection("products"),
            {**cfg, "dateBasis": eff_basis},
        )
        all_docs = list(pm_map.values())
    else:
        all_docs = _load_summary_docs("analytics_product_monthly")

    # Filter by product / category
    filtered: List[Dict[str, Any]] = []
    for d in all_docs:
        if product_id and product_id != "all" and d.get("productId") != product_id:
            continue
        if category_id and category_id != "all" and d.get("categoryId") != category_id:
            continue
        filtered.append(d)

    # Track distinct history months for honest 12-month check
    history_months = sorted({str(d.get("month") or "") for d in filtered if d.get("month") and int(_safe_num(d.get("rentals"))) > 0})
    has_full_year = len(history_months) >= 12
    # Also check calendar span if earliest & latest exist
    if not has_full_year and len(history_months) >= 2:
        first_m, last_m = history_months[0], history_months[-1]
        span = (int(last_m[:4]) - int(first_m[:4])) * 12 + (int(last_m[5:7]) - int(first_m[5:7])) + 1
        has_full_year = span >= 12

    # Aggregate into period buckets (for both selected range and previous-year lookups)
    buckets: Dict[str, Dict[str, Any]] = {}
    for d in filtered:
        mk = str(d.get("month") or "")
        if not re.fullmatch(r"\d{4}-\d{2}", mk):
            continue
        pk = period_key_for_month(mk, period=eff_period, quarter_mode=eff_qmode)
        b = buckets.setdefault(pk, {"rentals": 0, "rentalDays": 0, "revenue": 0, "maxUnitsAtOnce": 0})
        b["rentals"] += int(_safe_num(d.get("rentals")))
        b["rentalDays"] += int(_safe_num(d.get("rentalDays")))
        b["revenue"] += int(_safe_num(d.get("revenue")))
        b["maxUnitsAtOnce"] = max(b["maxUnitsAtOnce"], int(_safe_num(d.get("maxUnitsAtOnce"))))

    # Build ordered period keys covering [f_month, t_month]
    months_in_range = enumerate_months(f_month, t_month)
    ordered_pks: List[str] = []
    seen_pks = set()
    for mk in months_in_range:
        pk = period_key_for_month(mk, period=eff_period, quarter_mode=eff_qmode)
        if pk not in seen_pks:
            seen_pks.add(pk)
            ordered_pks.append(pk)

    rows: List[Dict[str, Any]] = []
    for pk in ordered_pks:
        cur = buckets.get(pk, {"rentals": 0, "rentalDays": 0, "revenue": 0, "maxUnitsAtOnce": 0})
        prev_pk = prev_year_period_key(pk, period=eff_period)
        prev = buckets.get(prev_pk, {"rentals": 0, "rentalDays": 0, "revenue": 0, "maxUnitsAtOnce": 0})
        cur_val = cur[eff_measure]
        prev_val = prev[eff_measure]
        change_pct = _pct_change(cur_val, prev_val)
        rows.append({
            "periodKey": pk,
            "label": period_label(pk, period=eff_period, quarter_mode=eff_qmode),
            "rentals": cur["rentals"],
            "rentalDays": cur["rentalDays"],
            "revenue": cur["revenue"],
            "maxUnitsAtOnce": cur["maxUnitsAtOnce"],
            "value": cur_val,
            "lastYearValue": prev_val,
            "lastYearRentals": prev["rentals"],
            "changePercent": change_pct,
            "isPeak": False,
        })

    # Peak detection (always evaluated against rentals per period, using monthly-equivalent min threshold)
    non_zero_rentals = [r["rentals"] for r in rows if r["rentals"] > 0]
    avg_rentals = (sum(non_zero_rentals) / len(non_zero_rentals)) if non_zero_rentals else 0.0
    mult = float(cfg["peakMultiplier"])
    min_rentals = int(cfg["peakMinRentals"]) * (3 if eff_period == "quarter" else (12 if eff_period == "year" else 1))

    peak_row: Optional[Dict[str, Any]] = None
    for r in rows:
        if r["rentals"] >= min_rentals and avg_rentals > 0 and r["rentals"] >= mult * avg_rentals:
            r["isPeak"] = True
        if r["rentals"] > 0 and (peak_row is None or r[eff_measure] > peak_row[eff_measure]):
            peak_row = r

    # Busiest season sentence (from month-of-year totals when >= 12 months history exists)
    season_months: List[int] = []
    if has_full_year:
        by_cal_month: Dict[int, int] = defaultdict(int)
        for d in filtered:
            mk = str(d.get("month") or "")
            if re.fullmatch(r"\d{4}-\d{2}", mk):
                by_cal_month[int(mk[5:7])] += int(_safe_num(d.get("rentals")))
        if by_cal_month:
            m_avg = sum(by_cal_month.values()) / max(1, len(by_cal_month))
            peaks = [m for m, val in by_cal_month.items() if val >= cfg["peakMinRentals"] and val >= mult * m_avg]
            if not peaks:
                # Top 1 month only if above minimum rentals
                best_m, best_v = max(by_cal_month.items(), key=lambda x: x[1])
                if best_v >= cfg["peakMinRentals"]:
                    peaks = [best_m]
            season_months = sorted(peaks)

    if not history_months:
        season_text = "No completed or confirmed rentals yet for this choice."
        history_note = "We need at least 12 months of orders to find a yearly pattern."
    elif not has_full_year:
        season_text = ""
        history_note = "We need at least 12 months of orders to find a yearly pattern."
    elif season_months:
        target_label = "This product" if (product_id and product_id != "all") else ("This category" if (category_id and category_id != "all") else "Your store")
        season_text = f"{target_label} is busiest in {_season_phrase(season_months)}."
        history_note = ""
    else:
        season_text = "Demand is steady across the year with no sharp peak."
        history_note = ""

    peak_summary = None
    if peak_row and peak_row["isPeak"]:
        pct = _pct_change(peak_row["rentals"], peak_row["lastYearRentals"])
        pct_text = f" ({'+' if pct >= 0 else ''}{pct:g}% vs last year)" if pct is not None else ""
        peak_summary = {
            "periodKey": peak_row["periodKey"],
            "label": peak_row["label"],
            "rentals": peak_row["rentals"],
            "revenue": peak_row["revenue"],
            "changePercent": pct,
            "text": f"Busiest: {peak_row['label']}, {peak_row['rentals']} rentals{pct_text}",
        }
    elif peak_row and peak_row["rentals"] > 0:
        pct = _pct_change(peak_row["rentals"], peak_row["lastYearRentals"])
        pct_text = f" ({'+' if pct >= 0 else ''}{pct:g}% vs last year)" if pct is not None else ""
        peak_summary = {
            "periodKey": peak_row["periodKey"],
            "label": peak_row["label"],
            "rentals": peak_row["rentals"],
            "revenue": peak_row["revenue"],
            "changePercent": pct,
            "text": f"Highest so far: {peak_row['label']}, {peak_row['rentals']} rentals{pct_text}",
        }

    # Find top product in range for helpful summary card
    prod_totals: Dict[str, Dict[str, Any]] = {}
    for d in filtered:
        mk = str(d.get("month") or "")
        if f_month <= mk <= t_month:
            pid = str(d.get("productId") or "")
            pt = prod_totals.setdefault(pid, {"productId": pid, "productTitle": d.get("productTitle") or pid, "rentals": 0, "revenue": 0})
            pt["rentals"] += int(_safe_num(d.get("rentals")))
            pt["revenue"] += int(_safe_num(d.get("revenue")))
    top_product = max(prod_totals.values(), key=lambda x: x["rentals"]) if prod_totals else None

    result = {
        "filters": {
            "productId": product_id or "all",
            "categoryId": category_id or "all",
            "from": f_month,
            "to": t_month,
            "period": eff_period,
            "measure": eff_measure,
            "dateBasis": eff_basis,
            "quarterMode": eff_qmode,
        },
        "settings": {
            "peakMultiplier": cfg["peakMultiplier"],
            "peakMinRentals": cfg["peakMinRentals"],
            "quarterMode": eff_qmode,
            "dateBasis": eff_basis,
        },
        "totals": {
            "rentals": sum(r["rentals"] for r in rows),
            "rentalDays": sum(r["rentalDays"] for r in rows),
            "revenue": sum(r["revenue"] for r in rows),
            "maxUnitsAtOnce": max((r["maxUnitsAtOnce"] for r in rows), default=0),
        },
        "hasFullYearHistory": has_full_year,
        "historyMonthCount": len(history_months),
        "historyNote": history_note,
        "seasonText": season_text,
        "peakSummary": peak_summary,
        "topProduct": top_product,
        "series": rows,
    }
    return _cache_set(cache_key, result)


def get_city_demand(
    *,
    product_id: str = "all",
    category_id: str = "all",
    from_month: Optional[str] = None,
    to_month: Optional[str] = None,
    period: str = "month",
    date_basis: Optional[str] = None,
    quarter_mode: Optional[str] = None,
) -> Dict[str, Any]:
    cfg = get_analytics_config()
    eff_period = period if period in ("month", "quarter", "year") else "month"
    eff_qmode = quarter_mode if quarter_mode in ("calendar", "financial_year") else cfg["quarterMode"]
    eff_basis = date_basis if date_basis in ("start", "order") else cfg["dateBasis"]

    today = today_ist_date()
    default_to = f"{today.year:04d}-{today.month:02d}"
    default_from = shift_month(default_to, -11)
    f_month = parse_month_key(from_month) if from_month else default_from
    t_month = parse_month_key(to_month) if to_month else default_to
    if f_month > t_month:
        f_month, t_month = t_month, f_month

    cache_key = f"cd:{product_id}:{category_id}:{f_month}:{t_month}:{eff_period}:{eff_qmode}:{eff_basis}"
    cached = _cache_get(cache_key)
    if cached is not None:
        return cached

    city_totals: Dict[str, Dict[str, Any]] = {}
    city_period_rentals: Dict[str, Dict[str, int]] = defaultdict(lambda: defaultdict(int))
    city_period_revenue: Dict[str, Dict[str, int]] = defaultdict(lambda: defaultdict(int))
    period_set: set[str] = set()

    use_product_summaries = (product_id and product_id != "all") or (category_id and category_id != "all")
    if eff_basis != cfg["dateBasis"]:
        pm_map, cm_map, _ = recompute_all_summaries(
            store.list_collection("bookings"),
            store.list_collection("products"),
            {**cfg, "dateBasis": eff_basis},
        )
        pm_docs = list(pm_map.values())
        cm_docs = list(cm_map.values())
    else:
        pm_docs = _load_summary_docs("analytics_product_monthly") if use_product_summaries else []
        cm_docs = _load_summary_docs("analytics_city_monthly") if not use_product_summaries else []

    if use_product_summaries:
        for d in pm_docs:
            mk = str(d.get("month") or "")
            if not (f_month <= mk <= t_month):
                continue
            if product_id and product_id != "all" and d.get("productId") != product_id:
                continue
            if category_id and category_id != "all" and d.get("categoryId") != category_id:
                continue
            pk = period_key_for_month(mk, period=eff_period, quarter_mode=eff_qmode)
            period_set.add(pk)
            for ck, info in (d.get("cityBreakdown") or {}).items():
                cname = str(info.get("cityName") or ck or "Unknown")
                rentals = int(_safe_num(info.get("rentals")))
                revenue = int(_safe_num(info.get("revenue")))
                entry = city_totals.setdefault(ck, {"cityKey": ck, "cityName": cname, "rentals": 0, "revenue": 0})
                entry["rentals"] += rentals
                entry["revenue"] += revenue
                city_period_rentals[ck][pk] += rentals
                city_period_revenue[ck][pk] += revenue
    else:
        for d in cm_docs:
            mk = str(d.get("month") or "")
            if not (f_month <= mk <= t_month):
                continue
            ck = str(d.get("cityKey") or "unknown")
            cname = str(d.get("cityName") or "Unknown")
            rentals = int(_safe_num(d.get("rentals")))
            revenue = int(_safe_num(d.get("revenue")))
            pk = period_key_for_month(mk, period=eff_period, quarter_mode=eff_qmode)
            period_set.add(pk)
            entry = city_totals.setdefault(ck, {"cityKey": ck, "cityName": cname, "rentals": 0, "revenue": 0})
            entry["rentals"] += rentals
            entry["revenue"] += revenue
            city_period_rentals[ck][pk] += rentals
            city_period_revenue[ck][pk] += revenue

    ordered_cities = sorted(city_totals.values(), key=lambda x: (-x["rentals"], -x["revenue"], x["cityName"]))
    top_cities = ordered_cities[:10]

    months_in_range = enumerate_months(f_month, t_month)
    ordered_pks: List[str] = []
    seen_pks = set()
    for mk in months_in_range:
        pk = period_key_for_month(mk, period=eff_period, quarter_mode=eff_qmode)
        if pk not in seen_pks:
            seen_pks.add(pk)
            ordered_pks.append(pk)

    city_rows: List[Dict[str, Any]] = []
    grid_rows: List[Dict[str, Any]] = []
    max_cell = 0
    for c in top_cities:
        ck = c["cityKey"]
        p_map = city_period_rentals[ck]
        best_pk = max(p_map.items(), key=lambda x: x[1])[0] if p_map else None
        busiest_label = period_label(best_pk, period=eff_period, quarter_mode=eff_qmode) if best_pk else "—"
        city_rows.append({
            "cityKey": ck,
            "cityName": c["cityName"],
            "rentals": c["rentals"],
            "revenue": c["revenue"],
            "busiestPeriod": busiest_label,
        })
        cells = []
        for pk in ordered_pks:
            val = int(p_map.get(pk, 0))
            if val > max_cell:
                max_cell = val
            cells.append({
                "periodKey": pk,
                "label": period_label(pk, period=eff_period, quarter_mode=eff_qmode),
                "rentals": val,
                "revenue": int(city_period_revenue[ck].get(pk, 0)),
            })
        grid_rows.append({"cityKey": ck, "cityName": c["cityName"], "cells": cells})

    result = {
        "filters": {
            "productId": product_id or "all",
            "categoryId": category_id or "all",
            "from": f_month,
            "to": t_month,
            "period": eff_period,
            "dateBasis": eff_basis,
            "quarterMode": eff_qmode,
        },
        "topCities": city_rows,
        "periods": [
            {"periodKey": pk, "label": period_label(pk, period=eff_period, quarter_mode=eff_qmode)}
            for pk in ordered_pks
        ],
        "grid": grid_rows,
        "maxCellValue": max_cell,
        "totalCities": len(ordered_cities),
    }
    return _cache_set(cache_key, result)


def csv_safe_cell(value: Any) -> str:
    """Protect text cells against spreadsheet formula injection (=, +, -, @, tab, CR)."""
    if value is None:
        return ""
    if isinstance(value, (int, float)) and not isinstance(value, bool):
        return str(int(value)) if float(value).is_integer() else str(value)
    text = str(value)
    if text and text[0] in ("=", "+", "-", "@", "\t", "\r"):
        return "'" + text
    return text


def slugify_filename(text: str) -> str:
    cleaned = re.sub(r"[^a-z0-9]+", "-", str(text or "all").lower()).strip("-")
    return cleaned[:40] or "all"


def build_export_csv_stream(
    *,
    view: str = "demand",
    product_id: str = "all",
    category_id: str = "all",
    from_month: Optional[str] = None,
    to_month: Optional[str] = None,
    period: str = "month",
    measure: str = "rentals",
    date_basis: Optional[str] = None,
    quarter_mode: Optional[str] = None,
) -> Tuple[Iterator[bytes], str, Dict[str, Any]]:
    """Stream UTF-8 BOM CSV with plain headers, no thousands separators, and zero PII."""
    products_map = {str(p.get("id")): p for p in store.list_collection("products") if p.get("id")}
    if product_id and product_id != "all":
        prod_name = str((products_map.get(product_id) or {}).get("title") or product_id)
        slug = slugify_filename(prod_name)
    elif category_id and category_id != "all":
        cats = {str(c.get("id")): c for c in store.list_collection("categories") if c.get("id")}
        slug = slugify_filename((cats.get(category_id) or {}).get("name") or category_id)
        prod_name = (cats.get(category_id) or {}).get("name") or "All"
    else:
        slug = "all-products"
        prod_name = "All products"

    today_str = today_ist_date().isoformat()
    period_word = {"month": "monthly", "quarter": "quarterly", "year": "yearly"}.get(period, "monthly")
    view_word = "cities" if view == "cities" else ("detailed" if view == "detailed" else "demand")
    filename = f"rentiq-{view_word}-{slug}-{period_word}-{today_str}.csv"

    def _rows_iter() -> Iterator[bytes]:
        yield "\ufeff".encode("utf-8")
        buf = io.StringIO()
        writer = csv.writer(buf, lineterminator="\r\n")

        def _flush() -> bytes:
            data = buf.getvalue().encode("utf-8")
            buf.seek(0)
            buf.truncate(0)
            return data

        if view == "detailed":
            cfg = get_analytics_config()
            eff_basis = date_basis if date_basis in ("start", "order") else cfg["dateBasis"]
            today = today_ist_date()
            t_m = parse_month_key(to_month) if to_month else f"{today.year:04d}-{today.month:02d}"
            f_m = parse_month_key(from_month) if from_month else shift_month(t_m, -11)
            if f_m > t_m:
                f_m, t_m = t_m, f_m

            writer.writerow([
                "Month",
                "Product",
                "City",
                "Rentals",
                "Rental days",
                "Money earned (₹)",
                "Most units out at once",
            ])
            yield _flush()

            if eff_basis != cfg["dateBasis"]:
                pm_map, _, _ = recompute_all_summaries(
                    store.list_collection("bookings"),
                    store.list_collection("products"),
                    {**cfg, "dateBasis": eff_basis},
                )
                docs = list(pm_map.values())
            else:
                docs = _load_summary_docs("analytics_product_monthly")

            docs.sort(key=lambda d: (str(d.get("month") or ""), str(d.get("productTitle") or "")))
            for d in docs:
                mk = str(d.get("month") or "")
                if not (f_m <= mk <= t_m):
                    continue
                if product_id and product_id != "all" and d.get("productId") != product_id:
                    continue
                if category_id and category_id != "all" and d.get("categoryId") != category_id:
                    continue
                ptitle = str(d.get("productTitle") or d.get("productId") or "")
                max_units = int(_safe_num(d.get("maxUnitsAtOnce")))
                cb = d.get("cityBreakdown") or {}
                if not cb:
                    writer.writerow([
                        csv_safe_cell(mk),
                        csv_safe_cell(ptitle),
                        csv_safe_cell("Unknown"),
                        int(_safe_num(d.get("rentals"))),
                        int(_safe_num(d.get("rentalDays"))),
                        int(_safe_num(d.get("revenue"))),
                        max_units,
                    ])
                    yield _flush()
                else:
                    for info in sorted(cb.values(), key=lambda x: str(x.get("cityName") or "")):
                        writer.writerow([
                            csv_safe_cell(mk),
                            csv_safe_cell(ptitle),
                            csv_safe_cell(info.get("cityName") or "Unknown"),
                            int(_safe_num(info.get("rentals"))),
                            int(_safe_num(info.get("rentalDays"))),
                            int(_safe_num(info.get("revenue"))),
                            max_units,
                        ])
                        yield _flush()
        elif view == "cities":
            res = get_city_demand(
                product_id=product_id,
                category_id=category_id,
                from_month=from_month,
                to_month=to_month,
                period=period,
                date_basis=date_basis,
                quarter_mode=quarter_mode,
            )
            writer.writerow(["City", "Product", "Rentals", "Money earned (₹)", "Busiest month"])
            yield _flush()
            for row in res["topCities"]:
                writer.writerow([
                    csv_safe_cell(row["cityName"]),
                    csv_safe_cell(prod_name),
                    int(row["rentals"]),
                    int(row["revenue"]),
                    csv_safe_cell(row["busiestPeriod"]),
                ])
                yield _flush()
        else:
            res = get_product_demand(
                product_id=product_id,
                category_id=category_id,
                from_month=from_month,
                to_month=to_month,
                period=period,
                measure=measure,
                date_basis=date_basis,
                quarter_mode=quarter_mode,
            )
            writer.writerow([
                "Month",
                "Product",
                "Rentals",
                "Rental days",
                "Money earned (₹)",
                "Most units out at once",
            ])
            yield _flush()
            for row in res["series"]:
                writer.writerow([
                    csv_safe_cell(row["periodKey"]),
                    csv_safe_cell(prod_name),
                    int(row["rentals"]),
                    int(row["rentalDays"]),
                    int(row["revenue"]),
                    int(row["maxUnitsAtOnce"]),
                ])
                yield _flush()

    meta = {"view": view, "product": prod_name, "period": period, "filename": filename}
    return _rows_iter(), filename, meta


def _fmt_short_date(d: date) -> str:
    return f"{d.day} {SHORT_MONTHS[d.month]}"


def _collapse_date_runs(days: List[Tuple[date, int]]) -> List[Tuple[date, date, int]]:
    if not days:
        return []
    days_sorted = sorted(days, key=lambda x: x[0])
    runs: List[Tuple[date, date, int]] = []
    cur_s, cur_e, cur_max = days_sorted[0][0], days_sorted[0][0], days_sorted[0][1]
    for d, q in days_sorted[1:]:
        if d == cur_e + timedelta(days=1):
            cur_e = d
            cur_max = max(cur_max, q)
        else:
            runs.append((cur_s, cur_e, cur_max))
            cur_s, cur_e, cur_max = d, d, q
    runs.append((cur_s, cur_e, cur_max))
    return runs


def compute_stock_alerts(
    *,
    config: Optional[Dict[str, Any]] = None,
    products: Optional[List[Dict[str, Any]]] = None,
    bookings: Optional[List[Dict[str, Any]]] = None,
    summaries: Optional[List[Dict[str, Any]]] = None,
    today: Optional[date] = None,
) -> List[Dict[str, Any]]:
    """Compute both booked-based (certain) and forecast-based (pattern) stock alerts."""
    cfg = config or get_analytics_config()
    now_d = today or today_ist_date()
    prods = products if products is not None else store.list_collection("products")
    bks = bookings if bookings is not None else store.list_collection("bookings")
    p_sums = summaries if summaries is not None else _load_summary_docs("analytics_product_monthly")

    buffer_pct = float(cfg["stockBufferPercent"]) / 100.0
    lookahead_days = int(cfg["bookedLookaheadDays"])
    lead_days = int(cfg["leadDays"])
    growth_cap = float(cfg["growthCapFactor"])
    peak_mult = float(cfg["peakMultiplier"])
    peak_min = int(cfg["peakMinRentals"])

    products_map = {str(p.get("id")): p for p in prods if p.get("id")}
    alerts: List[Dict[str, Any]] = []

    # --- 1) Booked-based alerts (certain) ---
    if cfg["bookedAlertsEnabled"]:
        horizon_end = now_d + timedelta(days=lookahead_days)
        by_prod_day: Dict[str, Dict[date, int]] = defaultdict(lambda: defaultdict(int))
        for b in bks:
            stage = str(b.get("stage") or "").strip().lower()
            if stage not in ACTIVE_FUTURE_STAGES:
                continue
            pid = str(b.get("productId") or "")
            if not pid:
                continue
            s_d, e_d = booking_date_range(b)
            eff_s = max(s_d, now_d)
            eff_e = min(e_d, horizon_end + timedelta(days=1))
            if eff_e <= eff_s:
                continue
            qty = max(1, int(_safe_num(b.get("quantity")) or 1))
            cur = eff_s
            while cur < eff_e:
                by_prod_day[pid][cur] += qty
                cur += timedelta(days=1)

        for pid, day_map in by_prod_day.items():
            prod = products_map.get(pid)
            if not prod:
                continue
            stock = stock_of_product(prod)
            buffer_units = max(0, round(stock * buffer_pct))
            threshold = max(1, stock - buffer_units) if stock > 0 else 0
            risky_days = [(d, q) for d, q in day_map.items() if q >= threshold and q > 0]
            if not risky_days:
                continue
            # Pick the highest-load run
            runs = _collapse_date_runs(risky_days)
            best_s, best_e, peak_booked = max(runs, key=lambda r: (r[2], -r[0].toordinal()))
            short_by = peak_booked - stock
            left = max(0, stock - peak_booked)
            if best_s == best_e:
                date_str = _fmt_short_date(best_s)
                if short_by > 0:
                    reason = f"Short by {short_by} unit{'s' if short_by != 1 else ''} on {date_str}"
                else:
                    reason = f"Only {left} unit{'s' if left != 1 else ''} left on {date_str}: {peak_booked} of {stock} units are booked"
            else:
                date_str = f"{_fmt_short_date(best_s)} to {_fmt_short_date(best_e)}"
                if short_by > 0:
                    reason = f"Short by {short_by} unit{'s' if short_by != 1 else ''} for {date_str}"
                else:
                    reason = f"Only {left} unit{'s' if left != 1 else ''} left for {date_str}: {peak_booked} of {stock} units are booked"

            suggested = max(stock + 1, peak_booked + max(1, buffer_units))
            period_tag = f"{best_s.isoformat()}_{best_e.isoformat()}"
            alerts.append({
                "id": f"booked__{pid}__{best_s.strftime('%Y-%m')}",
                "kind": "booked",
                "productId": pid,
                "productTitle": str(prod.get("title") or pid),
                "productImage": str(prod.get("imageUrl") or ((prod.get("images") or [""])[0])),
                "providerId": str(prod.get("providerId") or ""),
                "providerName": str(prod.get("providerName") or "Provider"),
                "period": best_s.strftime("%Y-%m"),
                "periodTag": period_tag,
                "peakMonthLabel": MONTH_NAMES[best_s.month],
                "currentStock": stock,
                "bookedPeak": peak_booked,
                "suggestedStock": suggested,
                "shortBy": max(0, short_by),
                "reason": reason,
                "certaintyLabel": "Confirmed bookings",
                "dedupeKey": f"stock_alert:{pid}:booked:{best_s.strftime('%Y-%m')}",
                "isEstimate": False,
            })

    # --- 2) Forecast-based alerts (pattern, requires >= 12 months history) ---
    if cfg["forecastAlertsEnabled"]:
        by_prod_month: Dict[str, Dict[str, Dict[str, Any]]] = defaultdict(dict)
        for s in p_sums:
            pid = str(s.get("productId") or "")
            mk = str(s.get("month") or "")
            if pid and re.fullmatch(r"\d{4}-\d{2}", mk):
                by_prod_month[pid][mk] = s

        target_date = now_d + timedelta(days=lead_days)
        candidate_months = sorted({
            f"{now_d.year:04d}-{now_d.month:02d}",
            f"{target_date.year:04d}-{target_date.month:02d}",
        })
        # Prefer the upcoming month if today isn't already mid-peak
        check_month = candidate_months[-1]
        check_yr, check_mo = int(check_month[:4]), int(check_month[5:7])
        last_yr_month = f"{check_yr - 1:04d}-{check_mo:02d}"

        for pid, m_map in by_prod_month.items():
            prod = products_map.get(pid)
            if not prod:
                continue
            active_months = sorted(mk for mk, d in m_map.items() if int(_safe_num(d.get("rentals"))) > 0)
            if not active_months:
                continue
            first_m, last_m = active_months[0], active_months[-1]
            span = (int(last_m[:4]) - int(first_m[:4])) * 12 + (int(last_m[5:7]) - int(first_m[5:7])) + 1
            if span < 12 or len(active_months) < 12:
                continue

            ly_doc = m_map.get(last_yr_month)
            if not ly_doc:
                continue
            ly_rentals = int(_safe_num(ly_doc.get("rentals")))
            total_rentals = sum(int(_safe_num(m_map[m].get("rentals"))) for m in active_months)
            avg_monthly = total_rentals / max(1, len(active_months))
            if ly_rentals < peak_min or ly_rentals < peak_mult * avg_monthly:
                continue

            # Recent 3-month YoY growth (capped so estimates never explode)
            recent_cur = 0
            recent_prev = 0
            for offset in (1, 2, 3):
                cm = shift_month(f"{now_d.year:04d}-{now_d.month:02d}", -offset)
                pm = shift_month(cm, -12)
                recent_cur += int(_safe_num((m_map.get(cm) or {}).get("rentals")))
                recent_prev += int(_safe_num((m_map.get(pm) or {}).get("rentals")))
            growth = (recent_cur / recent_prev) if recent_prev >= 3 else 1.0
            growth = max(1.0, min(growth_cap, growth))

            days_in_mo = calendar.monthrange(check_yr, check_mo)[1]
            ly_max_units = int(_safe_num(ly_doc.get("maxUnitsAtOnce")))
            if ly_max_units <= 0:
                ly_days = max(1, int(_safe_num(ly_doc.get("rentalDays")) or ly_rentals))
                ly_max_units = max(1, math.ceil(ly_days / days_in_mo))
            estimated_units = max(1, math.ceil(ly_max_units * growth))
            buffer_units = max(1, math.ceil(estimated_units * buffer_pct)) if buffer_pct > 0 else 0
            suggested_stock = estimated_units + buffer_units

            stock = stock_of_product(prod)
            if stock >= suggested_stock:
                continue

            add_more = suggested_stock - stock
            m_name = MONTH_NAMES[check_mo]
            p_title = str(prod.get("title") or pid)
            reason = (
                f"{m_name} is usually your busiest month for '{p_title}' "
                f"({ly_rentals} rentals last year). You have {stock} unit{'s' if stock != 1 else ''}. "
                f"Consider adding {add_more} more."
            )
            alerts.append({
                "id": f"forecast__{pid}__{check_month}",
                "kind": "forecast",
                "productId": pid,
                "productTitle": p_title,
                "productImage": str(prod.get("imageUrl") or ((prod.get("images") or [""])[0])),
                "providerId": str(prod.get("providerId") or ""),
                "providerName": str(prod.get("providerName") or "Provider"),
                "period": check_month,
                "periodTag": check_month,
                "peakMonthLabel": m_name,
                "currentStock": stock,
                "estimatedUnitsNeeded": estimated_units,
                "lastYearRentals": ly_rentals,
                "growthFactor": round(growth, 2),
                "suggestedStock": suggested_stock,
                "shortBy": add_more,
                "reason": reason,
                "certaintyLabel": "Estimate",
                "dedupeKey": f"stock_alert:{pid}:forecast:{check_month}",
                "isEstimate": True,
            })

    alerts.sort(key=lambda a: (0 if a["kind"] == "booked" else 1, -int(a.get("shortBy") or 0), a["productTitle"]))
    return alerts


def refresh_stock_alerts(*, only_once_per_day: bool = False) -> Dict[str, Any]:
    """Recompute and persist `stock_alerts` idempotently, auto-closing resolved ones."""
    today = today_ist_date()
    today_key = today.isoformat()
    if only_once_per_day:
        meta = store.get_doc("analytics_meta", "last_alert_tick") or {}
        if meta.get("date") == today_key:
            return {"skipped": True, "reason": "already_ran_today", "date": today_key}

    cfg = get_analytics_config()
    computed = compute_stock_alerts(config=cfg, today=today)
    computed_by_id = {a["id"]: a for a in computed}
    existing_docs = store.list_collection("stock_alerts")
    existing_by_id = {str(d.get("id")): d for d in existing_docs if d.get("id")}
    now = now_iso()

    created_count = 0
    updated_count = 0
    closed_count = 0

    for aid, alert in computed_by_id.items():
        prev = existing_by_id.get(aid)
        if not prev:
            doc = {
                **alert,
                "status": "new",
                "snoozedUntil": "",
                "lastNotifiedAt": "",
                "createdAt": now,
                "updatedAt": now,
            }
            store.set_doc("stock_alerts", aid, doc, merge=False)
            created_count += 1
        else:
            prev_status = str(prev.get("status") or "new")
            snoozed_until = str(prev.get("snoozedUntil") or "")
            next_status = prev_status
            if prev_status == "snoozed" and snoozed_until and snoozed_until[:10] <= today_key:
                next_status = "new"
            # Preserve admin's seen/done/snoozed state (unless alert is still active after snooze ended)
            if prev_status == "done" and prev.get("autoClosed"):
                next_status = "new"
            doc = {
                **prev,
                **alert,
                "status": next_status,
                "autoClosed": False,
                "snoozedUntil": "" if next_status == "new" else snoozed_until,
                "updatedAt": now,
            }
            store.set_doc("stock_alerts", aid, doc, merge=False)
            updated_count += 1

    # Auto-close any open alert whose product stock is now high enough
    for aid, prev in existing_by_id.items():
        if aid in computed_by_id:
            continue
        prev_status = str(prev.get("status") or "new")
        if prev_status in ("new", "seen", "snoozed"):
            store.update_doc(
                "stock_alerts",
                aid,
                {
                    "status": "done",
                    "autoClosed": True,
                    "autoClosedReason": "Stock raised enough",
                    "updatedAt": now,
                },
            )
            closed_count += 1

    store.set_doc("analytics_meta", "last_alert_tick", {"date": today_key, "ranAt": now}, merge=True)
    return {
        "skipped": False,
        "date": today_key,
        "totalActive": len(computed),
        "created": created_count,
        "updated": updated_count,
        "autoClosed": closed_count,
    }


def list_stock_alerts(*, status_filter: str = "open") -> Dict[str, Any]:
    rows = store.list_collection("stock_alerts")
    today_key = today_ist_date().isoformat()
    out: List[Dict[str, Any]] = []
    open_count = 0
    for r in rows:
        st = str(r.get("status") or "new").lower()
        snoozed_until = str(r.get("snoozedUntil") or "")
        if st == "snoozed" and snoozed_until and snoozed_until[:10] <= today_key:
            st = "new"
            r = {**r, "status": "new"}
        if st in ("new", "seen"):
            open_count += 1
        if status_filter == "open" and st not in ("new", "seen"):
            continue
        elif status_filter != "all" and status_filter != "open" and st != status_filter:
            continue
        out.append(r)

    out.sort(key=lambda a: (0 if a.get("status") == "new" else 1, 0 if a.get("kind") == "booked" else 1, -int(_safe_num(a.get("shortBy")))))
    return {"items": out, "openCount": open_count, "total": len(out)}


def get_provider_product_demand_tip(product_id: str, provider_uid: str) -> Dict[str, Any]:
    """Return a gentle plain-English tip for the provider's own product page."""
    product = store.get_doc("products", product_id)
    if not product:
        return {"hasTip": False, "tip": ""}
    if str(product.get("providerId") or "") != str(provider_uid):
        return {"hasTip": False, "tip": ""}
    alerts = store.list_collection("stock_alerts")
    stock = stock_of_product(product)
    for a in alerts:
        if a.get("productId") != product_id:
            continue
        if str(a.get("status") or "new") not in ("new", "seen"):
            continue
        if a.get("kind") == "forecast":
            m_label = a.get("peakMonthLabel") or "soon"
            return {
                "hasTip": True,
                "kind": "forecast",
                "tip": f"High demand expected in {m_label}. You have {stock} unit{'s' if stock != 1 else ''}.",
            }
        return {
            "hasTip": True,
            "kind": "booked",
            "tip": f"{a.get('reason')}. Consider adding stock.",
        }
    return {"hasTip": False, "tip": ""}
