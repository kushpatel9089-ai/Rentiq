import random
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Optional, Tuple

from app.core.config import get_settings
from app.services.notifications_service import notify
from app.services.store import store

IST = timezone(timedelta(hours=5, minutes=30))
TERMINAL_STAGES = {"cancelled", "completed", "returned"}

STAGE_TITLES = [
    ("confirmed", "Order Confirmed"),
    ("qr_verified", "Quality Check"),
    ("out_for_delivery", "Out for Delivery"),
    ("in_use", "Delivered"),
]

STAGE_RANK = {
    "requested": -1,
    "confirmed": 0,
    "qr_verified": 1,
    "pending_handover": 1,
    "out_for_delivery": 2,
    "in_transit": 2,
    "in_use": 3,
    "overdue": 3,
    "return_requested": 3,
    "pickup_scheduled": 3,
    "pickup_started": 3,
    "picked_up": 3,
    "return_inspection": 3,
    "completed": 3,
    "returned": 3,
}


def now_ist(now_utc: Optional[datetime] = None) -> datetime:
    base = now_utc or datetime.now(timezone.utc)
    if base.tzinfo is None:
        base = base.replace(tzinfo=timezone.utc)
    return base.astimezone(IST)


def _get_deliver_by_hour() -> int:
    try:
        pub = store.get_doc("app_config", "public") or {}
        d = pub.get("delivery") if isinstance(pub.get("delivery"), dict) else {}
        return max(6, min(22, int(d.get("deliverByHour", 10) or 10)))
    except Exception:
        return 10


def _parse_iso(raw: Any) -> Optional[datetime]:
    if not raw:
        return None
    text = str(raw).strip()
    if not text:
        return None
    try:
        if len(text) == 10 and text[4] == "-":
            # Treat date-only strings as midnight IST (prevents off-by-one-day bugs).
            d = datetime.strptime(text, "%Y-%m-%d").replace(tzinfo=IST)
            return d.astimezone(timezone.utc)
        dt = datetime.fromisoformat(text.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt.astimezone(timezone.utc)
    except Exception:
        return None


def _fmt_label(dt: Optional[datetime], fallback: str = "Pending") -> str:
    if not dt:
        return fallback
    ist_dt = dt.astimezone(IST)
    return ist_dt.strftime("%d %b %Y, %I:%M %p IST")


def _fmt_date_ist(raw: Any) -> str:
    dt = _parse_iso(raw)
    if not dt:
        return str(raw or "")
    return dt.astimezone(IST).strftime("%d %b %Y")


def compute_target_schedule(
    *,
    confirmed_at: datetime,
    rental_start_iso: Optional[str],
    delivery_delay_minutes: int,
    fast_test_mode: bool = False,
    deliver_by_hour: Optional[int] = None,
) -> Dict[str, datetime]:
    """Compute server-authoritative milestone timestamps anchored in Asia/Kolkata.

    - Orders starting today/tomorrow: ASAP progression (`confirmed` -> +2h QC -> OFD -> +3-5h Delivered).
    - Future orders (start >= 2 days away in IST): anchored **backwards** from
      `startDate` at `deliverByHour:00 IST` (default 10:00):
      - `delivered` = startDate @ deliverByHour IST
      - `out_for_delivery` = delivered - delivery_delay_minutes (3-5h handling + travel)
      - `quality_check` = OFD - 24h (far future >= 3 days) or OFD - 2h (near future)
    """
    conf_utc = confirmed_at.astimezone(timezone.utc)
    if fast_test_mode:
        return {
            "confirmed": conf_utc,
            "quality_check": conf_utc + timedelta(seconds=10),
            "out_for_delivery": conf_utc + timedelta(seconds=25),
            "delivered": conf_utc + timedelta(seconds=45),
        }

    safe_delay_mins = max(180, min(300, int(delivery_delay_minutes or 240)))
    start_dt = _parse_iso(rental_start_iso)
    conf_ist_date = conf_utc.astimezone(IST).date()

    if start_dt is not None:
        start_ist_date = start_dt.astimezone(IST).date()
        days_ahead = (start_ist_date - conf_ist_date).days
        if days_ahead >= 2:
            hour = deliver_by_hour if deliver_by_hour is not None else _get_deliver_by_hour()
            delivered_ist = datetime(
                start_ist_date.year,
                start_ist_date.month,
                start_ist_date.day,
                hour,
                0,
                tzinfo=IST,
            )
            delivered_utc = delivered_ist.astimezone(timezone.utc)
            ofd_utc = delivered_utc - timedelta(minutes=safe_delay_mins)
            qc_offset = timedelta(hours=24) if days_ahead >= 3 else timedelta(hours=2)
            qc_utc = max(conf_utc, ofd_utc - qc_offset)
            return {
                "confirmed": conf_utc,
                "quality_check": qc_utc,
                "out_for_delivery": max(qc_utc, ofd_utc),
                "delivered": delivered_utc,
            }

    # Same-day / tomorrow ASAP schedule
    qc_at = conf_utc + timedelta(hours=2)
    ofd_at = conf_utc + timedelta(days=1 if (start_dt is not None and (start_dt.astimezone(IST).date() - conf_ist_date).days == 1) else 2)
    if ofd_at <= qc_at:
        qc_at = max(conf_utc, ofd_at)
    deliv_at = ofd_at + timedelta(minutes=safe_delay_mins)
    return {
        "confirmed": conf_utc,
        "quality_check": qc_at,
        "out_for_delivery": ofd_at,
        "delivered": deliv_at,
    }


def choose_delivery_delay_minutes(booking_id: str) -> int:
    """Deterministic-per-order random value in [180, 300] minutes (3 to 5 hours)."""
    rng = random.Random(booking_id)
    return rng.randint(180, 300)


def build_tracking_steps_from_timeline(
    *,
    stage: str,
    status_timeline: Dict[str, Any],
    schedule: Optional[Dict[str, datetime]] = None,
    cancellation_reason: str = "",
) -> List[Dict[str, Any]]:
    if stage == "cancelled":
        cancelled_dt = _parse_iso(status_timeline.get("cancelled"))
        confirmed_dt = _parse_iso(status_timeline.get("confirmed"))
        return [
            {
                "key": "confirmed",
                "title": "Order Confirmed",
                "timeLabel": _fmt_label(confirmed_dt, "Confirmed"),
                "isCompleted": True,
                "isCurrent": False,
                "timestamp": confirmed_dt.isoformat() if confirmed_dt else None,
            },
            {
                "key": "cancelled",
                "title": "Cancelled",
                "timeLabel": _fmt_label(cancelled_dt, "Cancelled")
                + (f" · {cancellation_reason}" if cancellation_reason else ""),
                "isCompleted": True,
                "isCurrent": True,
                "timestamp": cancelled_dt.isoformat() if cancelled_dt else None,
            },
        ]

    rank = STAGE_RANK.get(stage, 0)
    steps: List[Dict[str, Any]] = []
    timeline_keys = {
        "confirmed": "confirmed",
        "qr_verified": "quality_check",
        "out_for_delivery": "out_for_delivery",
        "in_use": "delivered",
    }
    for idx, (key, title) in enumerate(STAGE_TITLES):
        tl_key = timeline_keys[key]
        done = idx <= rank
        is_current = idx == rank and stage not in ("completed", "returned")
        actual_dt = _parse_iso(status_timeline.get(tl_key))
        eta_dt = schedule.get(tl_key) if schedule else None
        if done:
            label = _fmt_label(actual_dt or eta_dt, "Completed")
            ts_iso = (actual_dt or eta_dt).isoformat() if (actual_dt or eta_dt) else None
        else:
            label = f"Planned · {_fmt_label(eta_dt)}" if eta_dt else "Pending"
            ts_iso = eta_dt.isoformat() if eta_dt else None
        steps.append(
            {
                "key": key,
                "title": title,
                "timeLabel": label,
                "isCompleted": done,
                "isCurrent": is_current,
                "timestamp": ts_iso,
                "estimated": not done,
            }
        )
    return steps


def _is_future_booking_date(booking: Dict[str, Any], now_dt: datetime) -> Tuple[bool, Optional[str]]:
    start_iso = str(booking.get("startDateIso") or "").strip()[:10]
    start_dt = _parse_iso(start_iso)
    if start_dt is None:
        return False, None
    if now_dt.astimezone(IST).date() < start_dt.astimezone(IST).date():
        return True, start_iso
    return False, start_iso


def evaluate_tracking_transition(
    booking: Dict[str, Any],
    *,
    now_dt: Optional[datetime] = None,
    fast_test_mode: Optional[bool] = None,
) -> Tuple[Dict[str, Any], List[str]]:
    """Pure, idempotent tracking evaluator anchored to Asia/Kolkata dates.

    Future orders show ALL planned stages (Confirmed done, QC, Out for Delivery,
    Delivered) with IST planned timestamps and advance ONLY once each planned
    timestamp is reached. Cancelled/completed orders never move forward.
    """
    stage = str(booking.get("stage", "confirmed")).lower()
    if stage in TERMINAL_STAGES or stage == "requested":
        return {}, []

    now = (now_dt or datetime.now(timezone.utc)).astimezone(timezone.utc)
    if fast_test_mode is None:
        fast_test_mode = bool(get_settings().tracking_fast_test_mode)

    status_timeline: Dict[str, Any] = dict(booking.get("statusTimeline") or {})
    confirmed_dt = (
        _parse_iso(status_timeline.get("confirmed"))
        or _parse_iso(booking.get("createdAt"))
        or now
    )
    status_timeline.setdefault("confirmed", confirmed_dt.isoformat())

    delay_mins = booking.get("deliveryDelayMinutes")
    if not delay_mins:
        delay_mins = choose_delivery_delay_minutes(str(booking.get("id", "RLX-0000")))

    # Prefer stored deliveryEstimate/plannedTimeline when present.
    de = booking.get("deliveryEstimate") or {}
    planned_st = de.get("stageTimestamps") if isinstance(de, dict) else None
    stored_planned = booking.get("plannedTimeline") if isinstance(booking.get("plannedTimeline"), dict) else None
    if stored_planned and stored_planned.get("delivered") and not fast_test_mode:
        schedule = {
            "confirmed": _parse_iso(stored_planned.get("confirmed")) or confirmed_dt,
            "quality_check": _parse_iso(stored_planned.get("quality_check")) or (confirmed_dt + timedelta(hours=2)),
            "out_for_delivery": _parse_iso(stored_planned.get("out_for_delivery")) or (confirmed_dt + timedelta(days=2)),
            "delivered": _parse_iso(stored_planned.get("delivered")) or (confirmed_dt + timedelta(days=2, hours=4)),
        }
    elif isinstance(planned_st, dict) and planned_st.get("delivered") and not fast_test_mode:
        schedule = {
            "confirmed": _parse_iso(planned_st.get("confirmed")) or confirmed_dt,
            "quality_check": _parse_iso(planned_st.get("quality_check")) or (confirmed_dt + timedelta(hours=2)),
            "out_for_delivery": _parse_iso(planned_st.get("out_for_delivery")) or (confirmed_dt + timedelta(days=2)),
            "delivered": _parse_iso(planned_st.get("delivered")) or (confirmed_dt + timedelta(days=2, hours=4)),
        }
    else:
        schedule = compute_target_schedule(
            confirmed_at=confirmed_dt,
            rental_start_iso=booking.get("startDateIso"),
            delivery_delay_minutes=int(delay_mins),
            fast_test_mode=fast_test_mode,
        )

    planned_timeline_iso = {k: v.isoformat() for k, v in schedule.items()}
    is_future, _ = _is_future_booking_date(booking, now)

    timeline_list = list(booking.get("timeline") or [])
    current_rank = STAGE_RANK.get(stage, 0)
    target_stage = stage
    events: List[str] = []

    if current_rank < 1 and now >= schedule["quality_check"]:
        status_timeline.setdefault("quality_check", schedule["quality_check"].isoformat())
        target_stage = "qr_verified"
        if "qr_verified" not in timeline_list:
            timeline_list.append("qr_verified")
        events.append("qr_verified")

    if STAGE_RANK.get(target_stage, 0) < 2 and now >= schedule["out_for_delivery"]:
        status_timeline.setdefault("out_for_delivery", schedule["out_for_delivery"].isoformat())
        target_stage = "out_for_delivery"
        if "in_transit" not in timeline_list:
            timeline_list.append("in_transit")
        events.append("out_for_delivery")

    if STAGE_RANK.get(target_stage, 0) < 3 and now >= schedule["delivered"]:
        status_timeline.setdefault("delivered", schedule["delivered"].isoformat())
        target_stage = "in_use"
        if "delivered" not in timeline_list:
            timeline_list.append("delivered")
        events.append("in_use")

    delivery_scheduled = bool(is_future and STAGE_RANK.get(target_stage, 0) == 0)

    needs_metadata_init = (
        "statusTimeline" not in booking
        or "deliveryDelayMinutes" not in booking
        or "plannedTimeline" not in booking
        or booking.get("deliveryScheduled") != delivery_scheduled
    )
    if not events and not needs_metadata_init:
        return {}, []

    steps = build_tracking_steps_from_timeline(
        stage=target_stage,
        status_timeline=status_timeline,
        schedule=schedule,
    )
    updates: Dict[str, Any] = {
        "stage": target_stage,
        "deliveryScheduled": delivery_scheduled,
        "timeline": timeline_list,
        "statusTimeline": status_timeline,
        "plannedTimeline": planned_timeline_iso,
        "deliveryDelayMinutes": int(delay_mins),
        "trackingSteps": steps,
        "updatedAt": now.isoformat(),
    }
    return updates, events


def apply_lazy_tracking_advance(
    booking: Dict[str, Any],
    *,
    send_notifications: bool = True,
) -> Dict[str, Any]:
    """Advance a single booking idempotently and persist + notify on transitions."""
    updates, events = evaluate_tracking_transition(booking)
    if not updates:
        return booking

    booking_id = str(booking.get("id", ""))
    if not booking_id:
        return {**booking, **updates}

    updated = store.update_doc("bookings", booking_id, updates) or {**booking, **updates}

    if send_notifications and events:
        user_id = str(booking.get("userId", ""))
        provider_id = str(booking.get("providerId", ""))
        order_code = str(booking.get("orderCode", f"#{booking_id}"))
        product_title = str(booking.get("productTitle", "Rental"))
        event_map = {
            "qr_verified": "quality_check_completed",
            "out_for_delivery": "out_for_delivery",
            "in_use": "delivered",
        }
        for ev in events:
            ev_type = event_map.get(ev, "provider_stage_changed")
            try:
                notify(
                    user_id,
                    ev_type,
                    data={"orderCode": order_code, "productTitle": product_title, "status": ev},
                    target_role="user",
                    booking_id=booking_id,
                    target_route=f"/tracking/{booking_id}",
                )
                if provider_id:
                    notify(
                        provider_id,
                        "provider_stage_changed",
                        data={"orderCode": order_code, "productTitle": product_title, "status": ev.replace("_", " ").title()},
                        target_role="provider",
                        booking_id=booking_id,
                        dedupe_key=f"{booking_id}:provider_stage_{ev}:{provider_id}",
                        target_route="/orders",
                    )
            except Exception:
                pass

    return updated


def send_return_reminders(*, now_dt: Optional[datetime] = None) -> Dict[str, int]:
    """Idempotent scheduler task firing delivery-tomorrow & return reminders once (IST dates)."""
    now = (now_dt or datetime.now(timezone.utc)).astimezone(timezone.utc)
    today_date = now.astimezone(IST).date()
    sent = 0
    overdue_marked = 0

    for booking in store.list_collection("bookings"):
        stage = str(booking.get("stage", "")).lower()
        b_id = str(booking.get("id", ""))
        user_id = str(booking.get("userId", ""))
        provider_id = str(booking.get("providerId", ""))
        order_code = str(booking.get("orderCode", f"#{b_id}"))
        product_title = str(booking.get("productTitle", "Rental"))

        # Day-before delivery reminder for scheduled future orders
        if stage in ("confirmed", "qr_verified") and user_id:
            start_dt = _parse_iso(booking.get("startDateIso") or booking.get("startDate"))
            if start_dt is not None and (start_dt.astimezone(IST).date() - today_date).days == 1:
                res_d = notify(
                    user_id,
                    "booking_confirmed",
                    data={"orderCode": order_code, "productTitle": product_title, "date": _fmt_date_ist(start_dt)},
                    target_role="user",
                    booking_id=b_id,
                    dedupe_key=f"{b_id}:delivery_tomorrow:{user_id}",
                    title_override="Delivery Tomorrow",
                    body_override=f"Your order {product_title} ({order_code}) will be delivered tomorrow ({_fmt_date_ist(start_dt)}).",
                )
                if not res_d.get("deduplicated"):
                    sent += 1

        if stage not in ("in_use", "overdue"):
            continue
        end_dt = _parse_iso(booking.get("bookedEndDateIso") or booking.get("endDateIso") or booking.get("endDate"))
        if end_dt is None:
            continue
        days_left = (end_dt.astimezone(IST).date() - today_date).days
        date_str = end_dt.astimezone(IST).strftime("%d %b %Y")
        data = {"orderCode": order_code, "productTitle": product_title, "date": date_str}

        if days_left == 1 and user_id:
            res = notify(user_id, "return_due_in_1_day", data=data, target_role="user", booking_id=b_id)
            if not res.get("deduplicated"):
                sent += 1
        elif days_left == 0 and user_id:
            res = notify(user_id, "return_due_today", data=data, target_role="user", booking_id=b_id)
            if not res.get("deduplicated"):
                sent += 1
        elif days_left < 0:
            if stage != "overdue" and b_id:
                store.update_doc("bookings", b_id, {"stage": "overdue", "updatedAt": now.isoformat()})
                overdue_marked += 1
            if user_id:
                res = notify(user_id, "return_overdue", data=data, target_role="user", booking_id=b_id)
                if not res.get("deduplicated"):
                    sent += 1
            if provider_id:
                res_p = notify(provider_id, "provider_return_overdue", data=data, target_role="provider", booking_id=b_id)
                if not res_p.get("deduplicated"):
                    sent += 1

    return {"remindersSent": sent, "overdueMarked": overdue_marked}


def advance_all_active_bookings() -> Dict[str, Any]:
    """Batch processor invoked by Render scheduled `/jobs/tick` endpoint."""
    all_bookings = store.list_collection("bookings")
    checked = 0
    advanced = 0
    for booking in all_bookings:
        stage = str(booking.get("stage", "")).lower()
        if stage in TERMINAL_STAGES or stage == "requested":
            continue
        checked += 1
        _, events = evaluate_tracking_transition(booking)
        if events:
            apply_lazy_tracking_advance(booking, send_notifications=True)
            advanced += 1
    reminders = send_return_reminders()
    return {
        "checked": checked,
        "advanced": advanced,
        **reminders,
        "fastTestMode": bool(get_settings().tracking_fast_test_mode),
    }
