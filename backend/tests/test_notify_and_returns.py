from datetime import datetime, timedelta, timezone

from fastapi.testclient import TestClient

from app.main import app
from app.routers.bookings import (
    _contact_phone_visible_for_stage,
    compute_return_policy_adjustment,
)
from app.services.notifications_service import (
    _is_permanent_fcm_error,
    is_user_opted_in,
    make_dedupe_key,
    notify,
    render_template,
    sanitize_push_text,
)
from app.services.store import store
from app.services.tracking_service import send_return_reminders


def test_notification_dedupe_and_pii_sanitization():
    key1 = make_dedupe_key("BK-1", "out_for_delivery", "u1")
    key2 = make_dedupe_key("BK-1", "out_for_delivery", "u1")
    assert key1 == key2

    cleaned = sanitize_push_text("Call +91 9876543210 or mail user@example.com")
    assert "9876543210" not in cleaned
    assert "user@example.com" not in cleaned

    first = notify(
        "u-dedupe-1",
        "out_for_delivery",
        data={"orderCode": "#RLX-DEDUPE", "productTitle": "Camera"},
        booking_id="bk-dedupe-test-1",
        send_push=False,
    )
    second = notify(
        "u-dedupe-1",
        "out_for_delivery",
        data={"orderCode": "#RLX-DEDUPE", "productTitle": "Camera"},
        booking_id="bk-dedupe-test-1",
        send_push=False,
    )
    assert first["id"] == second["id"]
    assert second.get("deduplicated") is True


def test_template_rendering_and_preference_opt_out():
    assert render_template("Order {orderCode} due {date}", {"orderCode": "R1", "date": "30 Dec"}) == "Order R1 due 30 Dec"
    assert render_template("Order {orderCode} {missing}", {"orderCode": "R1"}) == "Order R1"

    assert is_user_opted_in({"notificationPrefs": {"chatMessages": False}}, "chat") is False
    assert is_user_opted_in({"notificationPrefs": {"chatMessages": False}}, "orders") is True
    assert is_user_opted_in({"notificationPrefs": {"pushEnabled": False}}, "orders") is False


def test_permanent_fcm_error_classification():
    class UnregisteredError(Exception):
        pass

    assert _is_permanent_fcm_error(UnregisteredError("not found")) is True
    assert _is_permanent_fcm_error(RuntimeError("temporary network timeout")) is False


def test_return_policy_early_and_late_percent_of_daily_rate():
    # Default 50% late fee, zero early-return refund
    early = compute_return_policy_adjustment(
        end_date_str="2026-01-08",
        return_date_str="2026-01-05",
        daily_rate=200,
    )
    assert early["isEarly"] is True
    assert early["lateDays"] == 0
    assert early["earlyRefundAmount"] == 0
    assert early["lateFeeAmount"] == 0

    on_time = compute_return_policy_adjustment(
        end_date_str="2026-01-08",
        return_date_str="2026-01-08",
        daily_rate=200,
    )
    assert on_time["lateDays"] == 0
    assert on_time["lateFeeAmount"] == 0

    one_day_late = compute_return_policy_adjustment(
        end_date_str="2026-01-08",
        return_date_str="2026-01-09",
        daily_rate=200,
    )
    assert one_day_late["lateDays"] == 1
    assert one_day_late["lateFeeAmount"] == 100

    two_days_late = compute_return_policy_adjustment(
        end_date_str="2026-01-08",
        return_date_str="2026-01-10",
        daily_rate=200,
    )
    assert two_days_late["isLate"] is True
    assert two_days_late["lateDays"] == 2
    assert two_days_late["lateFeeAmount"] == 200  # 2 * 200 * 0.5


def test_future_booking_stays_scheduled_until_start_date():
    from app.services.tracking_service import evaluate_tracking_transition

    now = datetime(2026, 12, 28, 12, 0, tzinfo=timezone.utc)
    future_booking = {
        "id": "bk-future-1",
        "stage": "confirmed",
        "createdAt": (now - timedelta(hours=5)).isoformat(),
        "startDateIso": "2027-01-03",
        "endDateIso": "2027-01-08",
    }
    updates, events = evaluate_tracking_transition(future_booking, now_dt=now, fast_test_mode=False)
    assert events == []
    assert updates["stage"] == "confirmed"
    assert updates["deliveryScheduled"] is True
    assert len(updates["trackingSteps"]) == 4
    assert updates["trackingSteps"][0]["isCompleted"] is True
    assert updates["trackingSteps"][3]["title"] == "Delivered"


def test_ai_small_talk_and_late_fee_rounding():
    from app.services.ai_service import match_small_talk

    hi = match_small_talk("hi")
    assert hi is not None and hi["source"] == "small_talk"
    assert match_small_talk("find a sony camera") is None

    # Daily rate 299, 2 days late -> 2 * 50% * 299 = 299
    r299 = compute_return_policy_adjustment(
        end_date_str="2026-01-10",
        return_date_str="2026-01-12",
        daily_rate=299,
    )
    assert r299["lateDays"] == 2
    assert r299["lateFeeAmount"] == 299


def test_contact_phone_privacy_by_stage_and_role():
    assert _contact_phone_visible_for_stage("requested", "provider") is False
    assert _contact_phone_visible_for_stage("confirmed", "provider") is True
    assert _contact_phone_visible_for_stage("confirmed", "renter") is True
    assert _contact_phone_visible_for_stage("cancelled", "renter") is False
    assert _contact_phone_visible_for_stage("completed", "provider") is False
    assert _contact_phone_visible_for_stage("returned", "renter") is False


def test_jobs_tick_fails_closed_without_secret():
    client = TestClient(app)
    resp = client.post("/api/v1/jobs/tick")
    assert resp.status_code == 403


def test_return_reminders_idempotent_schedule():
    now = datetime.now(timezone.utc)
    tomorrow = (now + timedelta(days=1)).date().isoformat()
    yesterday = (now - timedelta(days=1)).date().isoformat()

    store.create_doc(
        "bookings",
        {
            "orderCode": "#RLX-REM1",
            "productTitle": "Drone",
            "stage": "in_use",
            "userId": "u-rem-1",
            "providerId": "p-rem-1",
            "endDateIso": tomorrow,
        },
        doc_id="bk-rem-1",
    )
    store.create_doc(
        "bookings",
        {
            "orderCode": "#RLX-REM2",
            "productTitle": "Camera",
            "stage": "in_use",
            "userId": "u-rem-2",
            "providerId": "p-rem-2",
            "endDateIso": yesterday,
        },
        doc_id="bk-rem-2",
    )

    first = send_return_reminders(now_dt=now)
    second = send_return_reminders(now_dt=now)
    assert first["remindersSent"] >= 3
    assert first["overdueMarked"] >= 1
    assert second["remindersSent"] == 0
