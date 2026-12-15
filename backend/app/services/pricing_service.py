import math
from datetime import date, datetime, timedelta
from typing import Any, Dict, List, Optional, Tuple


def parse_iso_date(raw: str) -> date:
    """Parse YYYY-MM-DD (or ISO timestamp prefix) into a calendar date."""
    clean = str(raw).strip()[:10]
    return datetime.strptime(clean, "%Y-%m-%d").date()


def enumerate_dates_iso(start_iso: str, end_iso: str) -> List[str]:
    """Return occupied ISO rental dates for [start_iso, end_iso) (min 1 day)."""
    start_d = parse_iso_date(start_iso)
    end_d = parse_iso_date(end_iso)
    days = (end_d - start_d).days
    if days < 1:
        raise ValueError(
            "Minimum rental is 1 day. End date must be at least 1 day after start date."
        )
    return [(start_d + timedelta(days=i)).isoformat() for i in range(days)]


def dates_overlap(a_start: str, a_end: str, b_start: str, b_end: str) -> bool:
    """Return True if half-open rental intervals [a_start, a_end) and [b_start, b_end) overlap."""
    as_d, ae_d = parse_iso_date(a_start), parse_iso_date(a_end)
    bs_d, be_d = parse_iso_date(b_start), parse_iso_date(b_end)
    return as_d < be_d and bs_d < ae_d


def build_search_keywords(
    title: str,
    category_name: str = "",
    provider_name: str = "",
    tags: Optional[List[str]] = None,
) -> List[str]:
    """Build normalized lowercase tokens and prefixes for Firestore array-contains prefix search."""
    raw_parts = [title, category_name, provider_name, *(tags or [])]
    tokens: set[str] = set()
    for part in raw_parts:
        for word in str(part).lower().replace("-", " ").split():
            cleaned = "".join(ch for ch in word if ch.isalnum())
            if len(cleaned) >= 2:
                for end in range(2, min(len(cleaned), 15) + 1):
                    tokens.add(cleaned[:end])
    return sorted(tokens)[:80]


def calculate_booking_quote(
    *,
    product: Dict[str, Any],
    plan_type: str,
    start_date_iso: str,
    end_date_iso: str,
    quantity: int,
    gst_rate_pct: float = 18.0,
    commission_pct: float = 12.0,
    promo: Optional[Dict[str, Any]] = None,
) -> Dict[str, Any]:
    """Authoritative server-side rental quote and escrow split computation."""
    start_d = parse_iso_date(start_date_iso)
    end_d = parse_iso_date(end_date_iso)
    days = (end_d - start_d).days
    if days < 1:
        raise ValueError(
            "Minimum rental is 1 day. End date must be at least 1 day after start date."
        )
    if quantity < 1 or quantity > 10:
        raise ValueError("Quantity must be between 1 and 10.")
    daily_price = int(product.get("pricePerDay", 0))
    weekly_price = int(product.get("pricePerWeek") or (daily_price * 6))
    monthly_price = int(product.get("pricePerMonth") or (daily_price * 22))
    unit_deposit = int(product.get("depositAmount", 0))

    if plan_type == "week":
        units = max(1, math.ceil(days / 7))
        rental_total = units * weekly_price * quantity
    elif plan_type == "month":
        units = max(1, math.ceil(days / 30))
        rental_total = units * monthly_price * quantity
    else:
        plan_type = "days"
        units = days
        rental_total = units * daily_price * quantity

    discount_amount = 0
    applied_promo = None
    if promo and promo.get("status") == "active":
        dtype = str(promo.get("discountType", "percent")).lower()
        dval = int(promo.get("discountValue", 0))
        max_disc = int(promo.get("maxDiscount", 1500))
        if dtype == "flat":
            discount_amount = min(rental_total, max(0, dval))
        else:
            pct_disc = round(rental_total * (dval / 100.0))
            discount_amount = min(rental_total, max_disc if max_disc > 0 else pct_disc, pct_disc)
        applied_promo = promo.get("code")

    subtotal_after_discount = max(0, rental_total - discount_amount)
    rate_frac = max(0.0, float(gst_rate_pct) / 100.0)
    base_rent = round(subtotal_after_discount / (1.0 + rate_frac)) if subtotal_after_discount else 0
    tax_amount = subtotal_after_discount - base_rent

    escrow_amount = unit_deposit * quantity
    total_amount = subtotal_after_discount + escrow_amount

    platform_commission = round(subtotal_after_discount * (max(0.0, float(commission_pct)) / 100.0))
    net_provider_payout = max(0, subtotal_after_discount - platform_commission)

    return {
        "days": days,
        "planType": plan_type,
        "durationUnits": units,
        "quantity": quantity,
        "grossRentalSubtotal": rental_total,
        "discountAmount": discount_amount,
        "promoCode": applied_promo,
        "subtotal": subtotal_after_discount,
        "baseRent": base_rent,
        "gstRate": gst_rate_pct,
        "taxAmount": tax_amount,
        "escrowAmount": escrow_amount,
        "totalAmount": total_amount,
        "platformCommission": platform_commission,
        "netRentalPayout": net_provider_payout,
    }
