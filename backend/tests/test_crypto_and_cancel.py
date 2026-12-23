import os

os.environ.setdefault("DEMO_MODE", "true")

from app.routers.bookings import CANCELLABLE_STAGES
from app.routers.provider_ops import IFSC_PATTERN, mask_account_number


def test_mask_account_number_hides_prefix():
    assert mask_account_number("123456789012") == "XXXXXXXX9012"
    assert mask_account_number("987654321") == "XXXXX4321"
    assert mask_account_number("") == ""


def test_ifsc_pattern_validation():
    assert IFSC_PATTERN.match("SBIN0001234")
    assert IFSC_PATTERN.match("HDFC0ABC123")
    assert not IFSC_PATTERN.match("SBIN1001234")
    assert not IFSC_PATTERN.match("SBI0001234")


def test_cancellable_stages_allow_through_out_for_delivery():
    for stage in ("requested", "confirmed", "qr_verified", "pending_handover", "out_for_delivery", "in_transit"):
        assert stage in CANCELLABLE_STAGES
    for stage in ("in_use", "overdue", "return_inspection", "completed", "returned", "cancelled"):
        assert stage not in CANCELLABLE_STAGES
