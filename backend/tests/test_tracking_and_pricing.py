from datetime import datetime, timedelta, timezone

from app.services.pricing_service import auto_plan_type_for_days, calculate_booking_quote
from app.services.tracking_service import evaluate_tracking_transition


def test_optimal_pricing_matches_flutter_rules():
    product = {"pricePerDay": 100, "pricePerWeek": 500, "pricePerMonth": 1800, "depositAmount": 1000}

    assert auto_plan_type_for_days(3) == "days"
    assert auto_plan_type_for_days(10) == "week"
    assert auto_plan_type_for_days(35) == "month"

    q3 = calculate_booking_quote(
        product=product, plan_type="days", start_date_iso="2027-01-01", end_date_iso="2027-01-04", quantity=1
    )
    assert q3["subtotal"] == 300
    assert q3["totalAmount"] == 1300
    assert q3["priceBreakdown"]["deposit"] == 1000

    q6 = calculate_booking_quote(
        product=product, plan_type="days", start_date_iso="2027-01-01", end_date_iso="2027-01-07", quantity=1
    )
    assert q6["subtotal"] == 500
    assert q6["roundedUpToFullTier"] is True

    q10 = calculate_booking_quote(
        product=product, plan_type="days", start_date_iso="2027-01-01", end_date_iso="2027-01-11", quantity=1
    )
    assert q10["planType"] == "week"
    assert q10["subtotal"] == 800

    q40 = calculate_booking_quote(
        product=product, plan_type="days", start_date_iso="2027-01-01", end_date_iso="2027-02-10", quantity=1
    )
    assert q40["planType"] == "month"
    assert q40["subtotal"] == 2600


def test_tracking_progression_normal_timings():
    t0 = datetime(2027, 1, 1, 10, 0, tzinfo=timezone.utc)
    # Future booking stays Scheduled until its start date
    future_booking = {
        "id": "RLX-1001-FUTURE",
        "stage": "confirmed",
        "createdAt": t0.isoformat(),
        "startDateIso": "2027-01-05",
        "deliveryDelayMinutes": 240,
        "statusTimeline": {"confirmed": t0.isoformat()},
    }
    upd_f, ev_f = evaluate_tracking_transition(future_booking, now_dt=t0 + timedelta(hours=2, minutes=10), fast_test_mode=False)
    assert ev_f == []
    assert upd_f["deliveryScheduled"] is True
    assert len(upd_f["trackingSteps"]) == 4
    assert "plannedTimeline" in upd_f
    assert "2027-01-05" not in upd_f["trackingSteps"][3]["timeLabel"]

    # Active/start-date booking progresses normally
    booking = {
        "id": "RLX-1001",
        "stage": "confirmed",
        "createdAt": t0.isoformat(),
        "startDateIso": "2027-01-01",
        "deliveryDelayMinutes": 240,
        "statusTimeline": {"confirmed": t0.isoformat()},
    }

    # +1h: still confirmed
    upd, ev = evaluate_tracking_transition(booking, now_dt=t0 + timedelta(hours=1), fast_test_mode=False)
    assert ev == []

    # +2h10m: moves to qr_verified (Quality Check)
    upd, ev = evaluate_tracking_transition(booking, now_dt=t0 + timedelta(hours=2, minutes=10), fast_test_mode=False)
    assert "qr_verified" in ev
    assert upd["stage"] == "qr_verified"

    # +2d + 1h: moves to out_for_delivery
    upd, ev = evaluate_tracking_transition(booking, now_dt=t0 + timedelta(days=2, hours=1), fast_test_mode=False)
    assert "out_for_delivery" in ev
    assert upd["stage"] == "out_for_delivery"

    # +2d + 5h: moves to in_use (Delivered, since delay is 240m = 4h)
    upd, ev = evaluate_tracking_transition(booking, now_dt=t0 + timedelta(days=2, hours=5), fast_test_mode=False)
    assert "in_use" in ev
    assert upd["stage"] == "in_use"


def test_tracking_cancelled_never_advances():
    t0 = datetime(2027, 1, 1, 10, 0, tzinfo=timezone.utc)
    booking = {
        "id": "RLX-1002",
        "stage": "cancelled",
        "createdAt": t0.isoformat(),
        "startDateIso": "2027-01-02",
        "statusTimeline": {"confirmed": t0.isoformat(), "cancelled": (t0 + timedelta(minutes=15)).isoformat()},
    }
    upd, ev = evaluate_tracking_transition(booking, now_dt=t0 + timedelta(days=10), fast_test_mode=False)
    assert upd == {}
    assert ev == []


def test_tracking_fast_test_mode():
    t0 = datetime(2027, 1, 1, 10, 0, tzinfo=timezone.utc)
    booking = {
        "id": "RLX-1003",
        "stage": "confirmed",
        "createdAt": t0.isoformat(),
        "statusTimeline": {"confirmed": t0.isoformat()},
    }
    upd, ev = evaluate_tracking_transition(booking, now_dt=t0 + timedelta(seconds=60), fast_test_mode=True)
    assert upd["stage"] == "in_use"
    assert ev == ["qr_verified", "out_for_delivery", "in_use"]
