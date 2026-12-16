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
        decoded = get_auth().verify_id_token(id_token)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=f"Invalid or expired Firebase ID token: {exc}",
        ) from exc

    return decoded


def verify_admin_token(authorization: Optional[str] = Header(default=None)) -> Dict:
    """Verify Firebase ID token and ensure caller holds an admin role claim."""
    settings = get_settings()
    if settings.demo_mode:
        if not authorization or not authorization.startswith("Bearer "):
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Missing bearer token")
        token = authorization.split(" ", 1)[1].strip()
        if token == "demo-admin-token":
            return {
                "uid": "admin_01",
                "email": "admin@rentiq.in",
                "name": "Aarav Shah",
                "role": "super_admin",
                "admin": True,
            }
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
        decoded = get_auth().verify_id_token(id_token)
    except Exception as exc:
        raise HTTPException(
            status_code=status.HTTP_401_UNAUTHORIZED,
            detail=f"Invalid or expired Firebase ID token: {exc}",
        ) from exc

    role = decoded.get("role")
    if role not in ALLOWED_ADMIN_ROLES and decoded.get("admin") is not True:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Admin privileges required",
        )

    return decoded


def require_roles(allowed: Iterable[str]):
    """Dependency factory enforcing specific admin role levels."""
    allowed_set = set(allowed) | {"super_admin"}

    def _checker(admin: Dict = Depends(verify_admin_token)) -> Dict:
        if admin.get("admin") is True and admin.get("role") not in ALLOWED_ADMIN_ROLES:
            return admin
        if admin.get("role") not in allowed_set:
            raise HTTPException(
                status_code=status.HTTP_403_FORBIDDEN,
                detail="Insufficient role permissions for this action",
            )
        return admin

    return _checker
