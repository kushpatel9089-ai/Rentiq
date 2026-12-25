import random
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Optional, Tuple

from app.core.config import get_settings
from app.services.notifications_service import create_and_push_notification
from app.services.store import store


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
    "return_inspection": 3,
    "completed": 3,
    "returned": 3,
}


def _parse_iso(raw: Any) -> Optional[datetime]:
    if not raw:
        return None
    text = str(raw).strip()
    if not text:
        return None
    try:
        if len(text) == 10 and text[4] == "-":
            return datetime.strptime(text, "%Y-%m-%d").replace(tzinfo=timezone.utc)
        dt = datetime.fromisoformat(text.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt.astimezone(timezone.utc)
    except Exception:
        return None


def _fmt_label(dt: Optional[datetime], fallback: str = "Pending") -> str:
    if not dt:
        return fallback
    ist_dt = dt.astimezone(timezone(timedelta(hours=5, minutes=30)))
    return ist_dt.strftime("%d %b, %I:%M %p IST")


def compute_target_schedule(
    *,
    confirmed_at: datetime,
    rental_start_iso: Optional[str],
    delivery_delay_minutes: int,
    fast_test_mode: bool = False,
) -> Dict[str, datetime]:
    """Compute server-authoritative milestone timestamps.

    Normal timings:
    - confirmed: t = 0
    - quality_check (qr_verified): t + 2 hours
    - out_for_delivery: min(t + 2 days, rentalStartDate)
    - delivered (in_use): out_for_delivery + delivery_delay_minutes (180..300m stored on booking)
    """
    if fast_test_mode:
        qc_at = confirmed_at + timedelta(seconds=10)
        ofd_at = confirmed_at + timedelta(seconds=25)
        deliv_at = confirmed_at + timedelta(seconds=45)
        return {
            "confirmed": confirmed_at,
            "quality_check": qc_at,
            "out_for_delivery": ofd_at,
            "delivered": deliv_at,
        }

    qc_at = confirmed_at + timedelta(hours=2)
    default_ofd = confirmed_at + timedelta(days=2)
    start_dt = _parse_iso(rental_start_iso)
    if start_dt is not None:
        ofd_at = min(default_ofd, start_dt)
    else:
        ofd_at = default_ofd

    # For same-day bookings where start date <= t + 2h, advance QC to immediately before OFD.
    if ofd_at <= qc_at:
        qc_at = max(confirmed_at, ofd_at)

    safe_delay_mins = max(180, min(300, int(delivery_delay_minutes or 240)))
    deliv_at = ofd_at + timedelta(minutes=safe_delay_mins)
    return {
        "confirmed": confirmed_at,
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
        steps = [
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
        return steps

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
            label = _fmt_label(actual_dt, "Completed")
            ts_iso = actual_dt.isoformat() if actual_dt else None
        else:
            label = f"Est. {_fmt_label(eta_dt)}" if eta_dt else "Pending"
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


def evaluate_tracking_transition(
    booking: Dict[str, Any],
    *,
    now_dt: Optional[datetime] = None,
    fast_test_mode: Optional[bool] = None,
) -> Tuple[Dict[str, Any], List[str]]:
    """Pure, idempotent tracking evaluator.

    Returns `(updates_dict, new_stage_events)`. If `updates_dict` is empty,
    no write is needed. Cancelled/completed orders never move forward.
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

    # Prefer distance-based planned timestamps stored in deliveryEstimate when present
    # (keeps older bookings on their legacy fixed schedule with zero breaking change).
    de = booking.get("deliveryEstimate") or {}
    planned_st = de.get("stageTimestamps") if isinstance(de, dict) else None
    if isinstance(planned_st, dict) and planned_st.get("delivered") and not fast_test_mode:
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

    needs_metadata_init = (
        "statusTimeline" not in booking
        or "deliveryDelayMinutes" not in booking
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
        "timeline": timeline_list,
        "statusTimeline": status_timeline,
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
        order_code = str(booking.get("orderCode", f"#{booking_id}"))
        title_map = {
            "qr_verified": ("Quality Check Passed", f"Order {order_code} passed quality inspection."),
            "out_for_delivery": ("Out for Delivery", f"Order {order_code} is on the way!"),
            "in_use": ("Delivered", f"Order {order_code} has been delivered. Enjoy your rental!"),
        }
        for ev in events:
            t, body = title_map.get(ev, ("Order Update", f"Order {order_code} updated."))
            try:
                create_and_push_notification(
                    recipient_uid=user_id,
                    target_role="user",
                    category="delivery",
                    title=t,
                    body=body,
                    target_route=f"/tracking/{booking_id}",
                    ref_id=booking_id,
                )
            except Exception:
                pass

    return updated


def advance_all_active_bookings() -> Dict[str, Any]:
    """Batch processor invoked by Render scheduled cron endpoint."""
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
    return {"checked": checked, "advanced": advanced, "fastTestMode": bool(get_settings().tracking_fast_test_mode)}
