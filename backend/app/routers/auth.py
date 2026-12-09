from typing import Dict
from fastapi import APIRouter, Depends, Request
from slowapi import Limiter
from slowapi.util import get_remote_address

from app.core.security import verify_admin_token

router = APIRouter(prefix="/auth", tags=["Auth"])
limiter = Limiter(key_func=get_remote_address)


@router.post("/verify")
@limiter.limit("10/minute")
def verify_login(request: Request, admin: Dict = Depends(verify_admin_token)):
    """Verify Firebase ID token and return authenticated admin profile."""
    return {
        "authenticated": True,
        "uid": admin.get("uid"),
        "email": admin.get("email"),
        "name": admin.get("name", "Aarav Shah"),
        "role": admin.get("role", "super_admin"),
    }


@router.get("/me")
def get_me(admin: Dict = Depends(verify_admin_token)):
    return {
        "uid": admin.get("uid"),
        "email": admin.get("email"),
        "name": admin.get("name", "Aarav Shah"),
        "role": admin.get("role", "super_admin"),
    }
