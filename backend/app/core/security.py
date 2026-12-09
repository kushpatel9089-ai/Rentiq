from typing import Dict, Iterable, Optional

from fastapi import Depends, Header, HTTPException, status

from app.core.config import get_settings
from app.core.firebase import get_auth

ALLOWED_ADMIN_ROLES = {"admin", "super_admin", "kyc_officer", "finance_ops", "support_lead"}


def verify_admin_token(authorization: Optional[str] = Header(default=None)) -> Dict:
    """Verify Firebase ID token and ensure caller holds an admin role claim."""
    settings = get_settings()
    if settings.demo_mode:
        # In local demo mode, accept demo token for UI preview without live Firebase
        if not authorization or not authorization.startswith("Bearer "):
            raise HTTPException(status_code=status.HTTP_401_UNAUTHORIZED, detail="Missing bearer token")
        token = authorization.split(" ", 1)[1].strip()
        if token == "demo-admin-token":
            return {
                "uid": "admin_01",
                "email": "aarav.shah@rentlux.in",
                "name": "Aarav Shah",
                "role": "super_admin",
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

    role = decoded.get("role")
    if role not in ALLOWED_ADMIN_ROLES:
        raise HTTPException(
            status_code=status.HTTP_403_FORBIDDEN,
            detail="Admin privileges required",
        )

    return decoded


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
