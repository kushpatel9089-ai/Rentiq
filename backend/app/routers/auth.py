from typing import Dict
import uuid
from fastapi import APIRouter, Depends, HTTPException, Request
from slowapi import Limiter
from slowapi.util import get_remote_address

from app.core.config import get_settings
from app.core.firebase import get_auth
from app.core.security import verify_admin_token
from app.models.schemas import AdminProfileUpdate
from app.services.store import now_iso, store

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


@router.post("/sessions/register")
def register_session(request: Request, admin: Dict = Depends(verify_admin_token)):
    """Record or heartbeat an active admin browser session."""
    ua = request.headers.get("user-agent", "Unknown")
    browser = "Chrome" if "Chrome" in ua else "Edge" if "Edg" in ua else "Firefox" if "Firefox" in ua else "Safari" if "Safari" in ua else "Browser"
    device = "Mobile" if "Mobile" in ua else "Windows" if "Windows" in ua else "macOS" if "Mac" in ua else "Desktop"
    ip = request.headers.get("x-forwarded-for", request.client.host if request.client else "127.0.0.1").split(",")[0].strip()
    sid = request.headers.get("x-session-id") or f"SES-{uuid.uuid4().hex[:8].upper()}"

    existing = store.get_doc("admin_sessions", sid)
    if existing and existing.get("revoked"):
        raise HTTPException(status_code=401, detail="This admin session was revoked")

    session_doc = {
        "id": sid,
        "uid": admin.get("uid", ""),
        "email": admin.get("email", ""),
        "device": device,
        "browser": browser,
        "ip": ip,
        "lastActiveAt": now_iso(),
        "revoked": False,
    }
    if existing:
        store.update_doc("admin_sessions", sid, {"lastActiveAt": session_doc["lastActiveAt"], "ip": ip})
    else:
        store.create_doc("admin_sessions", session_doc, doc_id=sid)
    return session_doc


@router.get("/sessions")
def list_sessions(_admin: Dict = Depends(verify_admin_token)):
    items = [s for s in store.list_collection("admin_sessions") if not s.get("revoked")]
    items.sort(key=lambda x: str(x.get("lastActiveAt", "")), reverse=True)
    return {"items": items}


@router.post("/sessions/{session_id}/revoke")
def revoke_session(session_id: str, admin: Dict = Depends(verify_admin_token)):
    updated = store.update_doc("admin_sessions", session_id, {"revoked": True, "revokedAt": now_iso()})
    if not updated:
        raise HTTPException(status_code=404, detail="Session not found")
    store.add_audit(f"{admin.get('email', 'admin')} revoked session {session_id}")
    return {"revoked": True, "id": session_id}
