from typing import Dict, Iterable, Optional

from fastapi import Depends, Header, HTTPException, status

from app.core.config import get_settings
from app.core.firebase import get_app_check, get_auth

ALLOWED_ADMIN_ROLES = {"admin", "super_admin", "kyc_officer", "finance_ops", "support_lead"}


def verify_app_check_token(
    x_firebase_appcheck: Optional[str] = Header(default=None),
) -> None:
    """Optionally enforce Firebase App Check verification on mobile endpoints."""
    settings = get_settings()
    if settings.demo_mode or not settings.app_check_enforce:
        return
    if not x_firebase_appcheck:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Missing X-Firebase-AppCheck token",
        )
    try:
        get_app_check().verify_token(x_firebase_appcheck)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=f"Invalid App Check token: {exc}",
        ) from exc


def verify_user_token(
    authorization: Optional[str] = Header(default=None),
    _: None = Depends(verify_app_check_token),
) -> Dict:
    """Verify Firebase ID token for renter, provider, or admin clients."""
    settings = get_settings()
    if settings.demo_mode and authorization and authorization.startswith("Bearer "):
        token = authorization.split(" ", 1)[1].strip()
        if token == "demo-admin-token":
            return {
                "uid": "admin_01",
                "email": "admin@rentiq.in",
                "name": "Aarav Shah",
                "role": "super_admin",
                "admin": True,
            }
        if token == "demo-user-token":
            return {
                "uid": "USR-90412",
                "email": "farhan@rentiq.in",
                "name": "Farhan",
                "role": "user",
            }
        if token == "demo-provider-token":
            return {
                "uid": "PRV-001",
                "email": "apex@rentiq.in",
                "name": "Apex Luxury Rentals",
                "role": "provider",
            }

    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Missing or invalid Authorization header",
        )

    id_token = authorization.split(" ", 1)[1].strip()
    try:
        decoded = get_auth().verify_id_token(id_token, check_revoked=True)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=f"Invalid, revoked, or expired Firebase ID token: {exc}",
        ) from exc

    return decoded


def verify_admin_token(
    authorization: Optional[str] = Header(default=None),
    x_session_id: Optional[str] = Header(default=None),
) -> Dict:
    """Verify Firebase ID token, admin role claim, and optional admin session validity."""
    settings = get_settings()
    if settings.demo_mode:
        if not authorization or not authorization.startswith("Bearer "):
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Missing bearer token")
        token = authorization.split(" ", 1)[1].strip()
        if token == "demo-admin-token":
            decoded = {
                "uid": "admin_01",
                "email": "admin@rentiq.in",
                "name": "Aarav Shah",
                "role": "super_admin",
                "admin": True,
            }
            if x_session_id:
                _check_admin_session_active(x_session_id)
            return decoded
        if token in {"demo-user-token", "demo-provider-token"}:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Admin privileges required",
            )

    if not authorization or not authorization.startswith("Bearer "):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Missing or invalid Authorization header",
        )

    id_token = authorization.split(" ", 1)[1].strip()
    try:
        decoded = get_auth().verify_id_token(id_token, check_revoked=True)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=f"Invalid, revoked, or expired Firebase ID token: {exc}",
        ) from exc

    role = decoded.get("role")
    if role not in ALLOWED_ADMIN_ROLES and decoded.get("admin") is not True:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Admin privileges required",
        )

    _ensure_admin_not_blocked(decoded.get("uid", ""))

    if x_session_id:
        _check_admin_session_active(x_session_id)

    return decoded


import time

_ADMIN_STATUS_CACHE: Dict[str, tuple] = {}
_ADMIN_STATUS_TTL_SEC = 300.0  # 5 min cache to conserve Firestore free-tier reads


def _ensure_admin_not_blocked(uid: str) -> None:
    """Reject suspended or banned admin accounts (cached to conserve Firestore reads)."""
    if not uid:
        return
    now = time.monotonic()
    cached = _ADMIN_STATUS_CACHE.get(uid)
    if cached and (now - cached[1]) < _ADMIN_STATUS_TTL_SEC:
        if cached[0]:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="This admin account has been suspended.",
            )
        return

    from app.services.store import store

    blocked = False
    try:
        for col in ("admins", "users"):
            doc = store.get_doc(col, uid)
            if doc and str(doc.get("status", "active")).strip().lower() in {"suspended", "banned"}:
                blocked = True
                break
        _ADMIN_STATUS_CACHE[uid] = (blocked, now)
    except Exception as exc:
        if (
            "FirestoreQuotaExceededError" in type(exc).__name__
            or "ResourceExhausted" in type(exc).__name__
            or "Quota exceeded" in str(exc)
        ):
            return
        raise

    if blocked:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="This admin account has been suspended.",
        )


def _check_admin_session_active(session_id: str) -> None:
    """Reject missing, revoked, or expired admin panel sessions when X-Session-Id is sent."""
    from datetime import datetime, timezone
    from app.services.store import store

    sid = session_id.strip()
    try:
        ses = store.get_doc("admin_sessions", sid)
    except Exception as exc:
        if (
            "FirestoreQuotaExceededError" in type(exc).__name__
            or "ResourceExhausted" in type(exc).__name__
            or "Quota exceeded" in str(exc)
        ):
            return
        raise
    if not ses:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Session expired or not found. Please sign in again.",
        )
    if ses.get("revoked"):
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail="Your admin session was revoked. Please sign in again.",
        )
    expires_raw = ses.get("expiresAt")
    if expires_raw:
        try:
            exp = datetime.fromisoformat(str(expires_raw).replace("Z", "+00:00"))
            if datetime.now(timezone.utc) >= exp:
                raise HTTPException(
                    status_code=status.HTTP_401_UNAUTHORIZED,
                    detail="Your admin session expired. Please sign in again.",
                )
        except ValueError:
            pass


def require_roles(allowed: Iterable[str]):
    """Dependency factory enforcing specific admin role levels."""
    allowed_set = set(allowed) | {"super_admin"}

    def _checker(admin: Dict = Depends(verify_admin_token)) -> Dict:
        if admin.get("role") not in allowed_set:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Insufficient role permissions for this action",
            )
        return admin

    return _checker
