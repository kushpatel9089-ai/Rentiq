"""AES-256-GCM encryption helpers for sensitive provider bank account numbers.

The encryption key is loaded exclusively from the ``BANK_ENCRYPTION_KEY``
environment variable (Render secret). Plaintext account numbers are never
logged or written to Firestore.
"""

from __future__ import annotations

import base64
import hashlib
import os
import re
from typing import Dict

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

from app.core.config import get_settings

ENCRYPTION_VERSION = "aes-256-gcm-v1"
IFSC_PATTERN = re.compile(r"^[A-Z]{4}0[A-Z0-9]{6}$")


def _derive_key(raw_secret: str) -> bytes:
    cleaned = raw_secret.strip()
    if not cleaned:
        raise RuntimeError(
            "BANK_ENCRYPTION_KEY is not configured on the server."
        )
    # Accept a 32-byte hex string (64 hex chars)
    if len(cleaned) == 64:
        try:
            key = bytes.fromhex(cleaned)
            if len(key) == 32:
                return key
        except ValueError:
            pass
    # Accept a base64-encoded 32-byte key
    try:
        decoded = base64.b64decode(cleaned, validate=True)
        if len(decoded) == 32:
            return decoded
    except Exception:
        pass
    # Otherwise deterministically derive a 256-bit key via SHA-256
    return hashlib.sha256(cleaned.encode("utf-8")).digest()


def _resolve_server_key() -> bytes:
    settings = get_settings()
    secret = settings.bank_encryption_key.strip()
    if not secret:
        if settings.demo_mode or settings.app_env.lower() == "test":
            secret = "dev-test-only-bank-encryption-key-change-in-prod"
        else:
            raise RuntimeError(
                "BANK_ENCRYPTION_KEY environment variable is required to store bank details securely."
            )
    return _derive_key(secret)


def mask_account_number(account_number: str) -> str:
    """Return a masked display string like ``XXXXXX1234`` without exposing digits."""
    digits = re.sub(r"\D", "", account_number or "")
    if not digits:
        return ""
    if len(digits) <= 4:
        return digits
    return ("X" * (len(digits) - 4)) + digits[-4:]


def encrypt_bank_account(account_number: str) -> Dict[str, str]:
    """Encrypt digits-only bank account number using AES-256-GCM."""
    digits = re.sub(r"\D", "", account_number or "")
    if len(digits) < 9 or len(digits) > 18:
        raise ValueError("Account number must be between 9 and 18 digits.")
    key = _resolve_server_key()
    nonce = os.urandom(12)
    ciphertext = AESGCM(key).encrypt(nonce, digits.encode("utf-8"), None)
    return {
        "ciphertext": base64.b64encode(ciphertext).decode("ascii"),
        "nonce": base64.b64encode(nonce).decode("ascii"),
        "version": ENCRYPTION_VERSION,
    }


def decrypt_bank_account(encrypted: Dict[str, str]) -> str:
    """Decrypt an AES-256-GCM bank account payload (server-internal use only)."""
    key = _resolve_server_key()
    nonce = base64.b64decode(encrypted["nonce"])
    ciphertext = base64.b64decode(encrypted["ciphertext"])
    plaintext = AESGCM(key).decrypt(nonce, ciphertext, None)
    return plaintext.decode("utf-8")
