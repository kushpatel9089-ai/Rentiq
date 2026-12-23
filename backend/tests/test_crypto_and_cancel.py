import os

import pytest

os.environ.setdefault("DEMO_MODE", "true")
os.environ.setdefault("BANK_ENCRYPTION_KEY", "unit-test-32byte-bank-secret-key-rentiq")

from app.core.config import get_settings
from app.routers.bookings import CANCELLABLE_STAGES
from app.services.crypto_service import (
    ENCRYPTION_VERSION,
    decrypt_bank_account,
    encrypt_bank_account,
    mask_account_number,
)


def test_mask_account_number_hides_prefix():
    assert mask_account_number("123456789012") == "XXXXXXXX9012"
    assert mask_account_number("987654321") == "XXXXX4321"
    assert mask_account_number("") == ""


def test_encrypt_decrypt_roundtrip_and_unique_nonce():
    get_settings.cache_clear()
    enc1 = encrypt_bank_account("123456789012")
    enc2 = encrypt_bank_account("123456789012")
    assert enc1["version"] == ENCRYPTION_VERSION
    assert enc1["nonce"] != enc2["nonce"]
    assert enc1["ciphertext"] != enc2["ciphertext"]
    assert "123456789012" not in enc1["ciphertext"]
    assert decrypt_bank_account(enc1) == "123456789012"
    assert decrypt_bank_account(enc2) == "123456789012"


def test_encrypt_rejects_invalid_account_length():
    with pytest.raises(ValueError):
        encrypt_bank_account("12345")


def test_cancellable_stages_allow_through_out_for_delivery():
    for stage in ("requested", "confirmed", "qr_verified", "pending_handover", "out_for_delivery", "in_transit"):
        assert stage in CANCELLABLE_STAGES
    for stage in ("in_use", "overdue", "return_inspection", "completed", "returned", "cancelled"):
        assert stage not in CANCELLABLE_STAGES
