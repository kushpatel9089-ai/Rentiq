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


def auto_plan_type_for_days(days: int) -> str:
    """Automatic duration-to-unit rule:
    - 1..6 days  -> 'days'
    - 7..29 days -> 'week'
    - 30+ days   -> 'month'
    """
    if days >= 30:
        return "month"
    if days >= 7:
        return "week"
    return "days"


def calculate_optimal_rent(
    *,
    days: int,
    daily_price: int,
    weekly_price: Optional[int] = None,
    monthly_price: Optional[int] = None,
) -> Tuple[int, int, int, int, bool]:
    """Exact DP cheapest valid combination of month (30d), week (7d), and day (1d)
    blocks covering >= days (mirrors Flutter lib/core/utils/rental_pricing.dart).

    Returns (best_cost, months, weeks, rem_days, rounded_up).
    """
    safe_days = max(1, int(days))
    daily = max(0, int(daily_price))
    weekly = int(weekly_price) if weekly_price and int(weekly_price) > 0 else daily * 6
    monthly = int(monthly_price) if monthly_price and int(monthly_price) > 0 else daily * 22

    if daily == 0 and weekly == 0 and monthly == 0:
        return 0, 0, 0, safe_days, False

    horizon = safe_days + 30
    inf = 10**18
    dp = [inf] * (horizon + 1)
    prev = [-1] * (horizon + 1)
    step = [-1] * (horizon + 1)
    dp[0] = 0

    for d in range(1, horizon + 1):
        if dp[d - 1] + daily < dp[d]:
            dp[d] = dp[d - 1] + daily
            prev[d] = d - 1
            step[d] = 1
        if d >= 7 and dp[d - 7] + weekly < dp[d]:
            dp[d] = dp[d - 7] + weekly
            prev[d] = d - 7
            step[d] = 7
        if d >= 30 and dp[d - 30] + monthly < dp[d]:
            dp[d] = dp[d - 30] + monthly
            prev[d] = d - 30
            step[d] = 30

    best_covered = safe_days
    best_cost = dp[safe_days]
    for d in range(safe_days + 1, horizon + 1):
        if dp[d] < best_cost:
            best_cost = dp[d]
            best_covered = d

    months = 0
    weeks = 0
    rem_days = 0
    cursor = best_covered
    while cursor > 0 and prev[cursor] >= 0:
        kind = step[cursor]
        if kind == 30:
            months += 1
        elif kind == 7:
            weeks += 1
        else:
            rem_days += 1
        cursor = prev[cursor]

    return best_cost, months, weeks, rem_days, best_covered > safe_days


def calculate_booking_quote(
    *,
    product: Dict[str, Any],
    plan_type: str,
    start_date_iso: str,
    end_date_iso: str,
    quantity: int,
    gst_rate_pct: float = 18.0,
    commission_pct: float = 12.0,
    user_service_fee_pct: float = 0.0,
    promo: Optional[Dict[str, Any]] = None,
) -> Dict[str, Any]:
    """Authoritative server-side rental quote and escrow split computation.
    Uses optimal Day/Week/Month combination pricing identical to Flutter app.
    """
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

    resolved_plan = auto_plan_type_for_days(days)
    unit_rent, months_cnt, weeks_cnt, days_cnt, rounded_up = calculate_optimal_rent(
        days=days,
        daily_price=daily_price,
        weekly_price=weekly_price,
        monthly_price=monthly_price,
    )
    rental_total = unit_rent * quantity

    if resolved_plan == "month":
        units = max(1, months_cnt)
    elif resolved_plan == "week":
        units = max(1, weeks_cnt)
    else:
        units = days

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

    delivery_fee = 0
    subtotal_after_discount = max(0, rental_total - discount_amount)
    rate_frac = max(0.0, float(gst_rate_pct) / 100.0)
    base_rent = round(subtotal_after_discount / (1.0 + rate_frac)) if subtotal_after_discount else 0
    tax_amount = subtotal_after_discount - base_rent

    escrow_amount = unit_deposit * quantity
    service_fee = round(subtotal_after_discount * (max(0.0, float(user_service_fee_pct)) / 100.0))
    total_amount = subtotal_after_discount + service_fee + escrow_amount + delivery_fee

    platform_commission = round(subtotal_after_discount * (max(0.0, float(commission_pct)) / 100.0))
    net_provider_payout = max(0, subtotal_after_discount - platform_commission)

    return {
        "days": days,
        "planType": resolved_plan,
        "durationUnits": units,
        "quantity": quantity,
        "grossRentalSubtotal": rental_total,
        "discountAmount": discount_amount,
        "promoCode": applied_promo,
        "subtotal": subtotal_after_discount,
        "baseRent": base_rent,
        "gstRate": gst_rate_pct,
        "taxAmount": tax_amount,
        "serviceFeeRate": user_service_fee_pct,
        "serviceFee": service_fee,
        "deliveryFee": delivery_fee,
        "escrowAmount": escrow_amount,
        "totalAmount": total_amount,
        "platformCommission": platform_commission,
        "netRentalPayout": net_provider_payout,
        "roundedUpToFullTier": rounded_up,
        "priceBreakdown": {
            "rent": rental_total,
            "baseRent": base_rent,
            "serviceFee": service_fee,
            "serviceFeeRate": user_service_fee_pct,
            "deposit": escrow_amount,
            "delivery": delivery_fee,
            "taxes": tax_amount,
            "gstRate": gst_rate_pct,
            "discount": discount_amount,
            "total": total_amount,
            "months": months_cnt,
            "weeks": weeks_cnt,
            "days": days_cnt,
        },
    }
