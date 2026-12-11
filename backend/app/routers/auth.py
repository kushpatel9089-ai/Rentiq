from typing import Dict
from fastapi import APIRouter, Depends, Request
from slowapi import Limiter
from slowapi.util import get_remote_address

from app.core.config import get_settings
from app.core.firebase import get_auth
from app.core.security import verify_admin_token
from app.models.schemas import AdminProfileUpdate
from app.services.store import store

router = APIRouter(prefix="/auth", tags=["Auth"])
limiter = Limiter(key_func=get_remote_address)


@router.post("/verify")
@limiter.limit("10/minute")
def verify_login(request: Request, admin: Dict = Depends(verify_admin_token)):
    """Verify Firebase ID token and return authenticated admin profile."""
    uid = admin.get("uid", "")
    email = admin.get("email", "")
    fallback_name = email.split("@")[0] if email else "Admin"
    profile = store.get_doc("admins", uid) or {}
    return {
        "authenticated": True,
        "uid": uid,
        "email": email,
        "name": profile.get("name") or admin.get("name") or fallback_name,
        "avatarUrl": profile.get("avatarUrl") or admin.get("picture", "../assets/images/avatars/farhan.svg"),
        "role": admin.get("role", "super_admin"),
    }


@router.get("/me")
def get_me(admin: Dict = Depends(verify_admin_token)):
    uid = admin.get("uid", "")
    email = admin.get("email", "")
    fallback_name = email.split("@")[0] if email else "Admin"
    profile = store.get_doc("admins", uid) or {}
    return {
        "uid": uid,
        "email": email,
        "name": profile.get("name") or admin.get("name") or fallback_name,
        "avatarUrl": profile.get("avatarUrl") or admin.get("picture", "../assets/images/avatars/farhan.svg"),
        "role": admin.get("role", "super_admin"),
    }


@router.patch("/profile")
def update_profile(payload: AdminProfileUpdate, admin: Dict = Depends(verify_admin_token)):
    """Update current admin's display name and avatar URL."""
    uid = admin.get("uid", "")
    updates = {k: v for k, v in payload.model_dump().items() if v is not None}
    if not updates:
        return get_me(admin)

    existing = store.get_doc("admins", uid)
    if existing:
        store.update_doc("admins", uid, updates)
    else:
        store.create_doc("admins", {
            "id": uid,
            "email": admin.get("email", ""),
            "role": admin.get("role", "super_admin"),
            **updates,
        }, doc_id=uid)

    if not get_settings().demo_mode and uid:
        try:
            fb_updates = {}
            if "name" in updates:
                fb_updates["display_name"] = updates["name"]
            if "avatarUrl" in updates and updates["avatarUrl"].startswith("http"):
                fb_updates["photo_url"] = updates["avatarUrl"]
            if fb_updates:
                get_auth().update_user(uid, **fb_updates)
        except Exception:
            pass

    store.add_audit(f"Admin {admin.get('email')} updated profile")
    return get_me(admin)
