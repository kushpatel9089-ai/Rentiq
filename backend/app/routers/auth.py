import hashlib
import hmac
import logging
import secrets
from datetime import datetime, timedelta, timezone
from typing import Any, Dict
import uuid
from fastapi import APIRouter, Depends, HTTPException, Request, status
from slowapi import Limiter
from slowapi.util import get_remote_address

from app.core.config import get_settings
from app.core.firebase import get_auth
from app.core.security import verify_admin_token, verify_user_token
from app.models.schemas import (
    AdminProfileUpdate,
    SendOtpRequest,
    SessionSyncRequest,
    VerifyOtpRequest,
)
from app.services.mailer import send_otp_email
from app.services.store import now_iso, store

router = APIRouter(prefix="/auth", tags=["Auth"])
limiter = Limiter(key_func=get_remote_address)
logger = logging.getLogger("rentiq.auth")


def _email_doc_id(email: str) -> str:
    return hashlib.sha256(email.strip().lower().encode("utf-8")).hexdigest()[:32]


def _hash_otp(email: str, otp: str) -> str:
    pepper = get_settings().otp_pepper.encode("utf-8")
    msg = f"{email.strip().lower()}:{otp.strip()}".encode("utf-8")
    return hmac.new(pepper, msg, hashlib.sha256).hexdigest()


def _parse_iso(raw: str) -> datetime:
    return datetime.fromisoformat(str(raw).replace("Z", "+00:00"))


def _ensure_not_blocked(doc: Any) -> None:
    """Reject suspended or banned user/provider accounts with a clear reason."""
    if not isinstance(doc, dict):
        return
    raw_status = str(doc.get("status", "active")).strip().lower()
    if raw_status not in {"suspended", "banned"}:
        return
    reason = str(
        doc.get("suspendedReason")
        or doc.get("banReason")
        or doc.get("blockReason")
        or ""
    ).strip()
    detail = (
        f"Your account is {raw_status}: {reason}"
        if reason
        else f"Your account has been {raw_status}. Please contact support."
    )
    raise HTTPException(
        status_code=status.HTTP_403_FORBIDDEN,
        detail=detail,
    )


def _ensure_user_and_provider_docs(
    *,
    uid: str,
    email: str,
    role: str,
    default_name: str = "",
    registration: Any = None,
    fcm_token: str = "",
    auth_provider: str = "otp",
    photo_url: str = "",
    enforce_role_match: bool = True,
) -> Dict[str, Any]:
    """Create or merge users/{uid} (and providers/{uid} + wallets/{uid} for providers)."""
    now = now_iso()
    user_doc = store.get_doc("users", uid)
    _ensure_not_blocked(user_doc)

    if user_doc and enforce_role_match:
        existing_role = str(user_doc.get("role", "")).strip().lower()
        if existing_role in {"user", "provider"} and existing_role != role:
            if existing_role == "provider":
                raise HTTPException(
                    status_code=status.HTTP_409_CONFLICT,
                    detail="This account is registered as a Provider. Select Provider to continue.",
                )
            raise HTTPException(
                status_code=status.HTTP_409_CONFLICT,
                detail="This account is registered as a User. Select User to continue.",
            )

    display_name = (
        (registration.fullName if registration else None)
        or (user_doc or {}).get("name")
        or default_name
        or email.split("@")[0]
    )
    phone = (registration.phone if registration else None) or (user_doc or {}).get("phone", "")
    effective_photo = (
        photo_url.strip()
        or str((user_doc or {}).get("photoUrl") or "")
        or str((user_doc or {}).get("avatar") or "")
    )
    tokens = list((user_doc or {}).get("fcmTokens") or [])
    if fcm_token and fcm_token not in tokens:
        tokens.append(fcm_token)

    is_google_new_provider = role == "provider" and registration is None
    initial_kyc = "not_uploaded" if is_google_new_provider else "not_submitted"

    if not user_doc:
        user_doc = store.create_doc(
            "users",
            {
                "id": uid,
                "uid": uid,
                "name": display_name,
                "email": email,
                "phone": phone,
                "city": "",
                "role": role,
                "provider": auth_provider or "otp",
                "kycStatus": initial_kyc,
                "aadhaarLast4": "",
                "activeRentalsCount": 0,
                "activeRentalItems": "",
                "depositHeld": 0,
                "trustScore": 85,
                "status": "active",
                "avatar": effective_photo,
                "photoUrl": effective_photo,
                "fcmTokens": tokens,
                "notificationPrefs": {
                    "returnReminders": True,
                    "deliveryUpdates": True,
                    "promotionalAlerts": False,
                    "smsUpdates": True,
                },
                "permissions": {
                    "allowBookings": True,
                    "instantCheckout": True,
                    "promoEligible": True,
                    "chatAccess": True,
                },
                "createdAt": now,
                "updatedAt": now,
            },
            doc_id=uid,
        )
    else:
        updates: Dict[str, Any] = {"updatedAt": now}
        if not user_doc.get("uid"):
            updates["uid"] = uid
        if not user_doc.get("role"):
            updates["role"] = role
        if not user_doc.get("provider") and auth_provider:
            updates["provider"] = auth_provider
        if effective_photo and not user_doc.get("avatar"):
            updates["avatar"] = effective_photo
        if effective_photo and not user_doc.get("photoUrl"):
            updates["photoUrl"] = effective_photo
        if registration and registration.fullName:
            updates["name"] = registration.fullName
        if registration and registration.phone:
            updates["phone"] = registration.phone
        if fcm_token:
            updates["fcmTokens"] = tokens
        user_doc = store.update_doc("users", uid, updates) or user_doc

    provider_doc = store.get_doc("providers", uid)
    _ensure_not_blocked(provider_doc)
    if role == "provider":
        reg_company = (registration.companyName if registration else None) or ""
        biz_name = (
            reg_company.strip()
            or str((provider_doc or {}).get("businessName") or "").strip()
        )
        cat_name = (
            (registration.rentalCategory if registration else None)
            or (provider_doc or {}).get("category")
            or "Electronics"
        )
        gstin = (
            (registration.gstin if registration else None)
            or (provider_doc or {}).get("gstin")
            or ""
        )
        if not provider_doc:
            provider_kyc = "kyc_pending" if reg_company.strip() else "not_uploaded"
            provider_status = "pending" if reg_company.strip() else "active"
            provider_doc = store.create_doc(
                "providers",
                {
                    "id": uid,
                    "ownerUid": uid,
                    "role": "provider",
                    "provider": auth_provider or "otp",
                    "businessName": biz_name,
                    "ownerName": display_name,
                    "email": email,
                    "phone": phone,
                    "avatarUrl": effective_photo,
                    "photoUrl": effective_photo,
                    "gstin": gstin,
                    "category": cat_name,
                    "kycStatus": provider_kyc,
                    "listingsCount": 0,
                    "commissionRate": 12,
                    "rating": None,
                    "reviewCount": 0,
                    "totalOrders": 0,
                    "pickupZone": "",
                    "sameDayHandoff": True,
                    "serviceRadiusKm": 10,
                    "bankAccount": {},
                    "status": provider_status,
                    "docs": {"gstinCert": bool(gstin), "panCard": False, "bankProof": False},
                    "controls": {
                        "storefrontLive": True,
                        "autoApproveListings": True,
                        "featuredPartner": True,
                        "payoutsEnabled": True,
                    },
                    "createdAt": now,
                    "updatedAt": now,
                },
                doc_id=uid,
            )
        if not store.get_doc("wallets", uid):
            store.create_doc(
                "wallets",
                {
                    "id": uid,
                    "providerId": uid,
                    "totalEarned": 0,
                    "availableBalance": 0,
                    "pendingBalance": 0,
                    "thisMonthEarnings": 0,
                    "totalWithdrawn": 0,
                    "autoPayoutDate": "15th of month",
                    "updatedAt": now,
                },
                doc_id=uid,
            )

    return {"user": user_doc, "provider": provider_doc}


@router.post("/send-otp")
@limiter.limit("5/minute")
def send_otp(request: Request, payload: SendOtpRequest):
    """Generate a 5-digit OTP, persist only its salted SHA-256 hash, and dispatch email."""
    settings = get_settings()
    email = payload.email.strip().lower()
    doc_id = _email_doc_id(email)
    existing = store.get_doc("otp_requests", doc_id)
    now = datetime.now(timezone.utc)

    if existing and existing.get("resendAfter"):
        try:
            if now < _parse_iso(existing["resendAfter"]):
                raise HTTPException(
                    status_code=status.HTTP_429_TOO_MANY_REQUESTS,
                    detail="Please wait before requesting another OTP.",
                )
        except ValueError:
            pass

    code = f"{secrets.randbelow(100000):05d}"
    expires_at = (now + timedelta(seconds=settings.otp_expiry_seconds)).isoformat()
    resend_after = (now + timedelta(seconds=settings.otp_resend_seconds)).isoformat()

    store.set_doc(
        "otp_requests",
        doc_id,
        {
            "emailHash": doc_id,
            "otpHash": _hash_otp(email, code),
            "role": payload.role,
            "attempts": 0,
            "expiresAt": expires_at,
            "resendAfter": resend_after,
            "createdAt": now.isoformat(),
        },
        merge=False,
    )

    try:
        provider_used = send_otp_email(recipient_email=email, otp_code=code, role=payload.role)
    except Exception as exc:
        # Remove undelivered OTP record so user tapping Retry isn't blocked by resendAfter (429).
        store.delete_doc("otp_requests", doc_id)
        logger.warning("send_otp delivery failed for %s: %s", email, exc)
        raise HTTPException(
            status_code=status.HTTP_502_BAD_GATEWAY,
            detail=f"Unable to deliver OTP email: {exc}",
        ) from exc

    res: Dict[str, Any] = {
        "sent": True,
        "provider": provider_used,
        "resendAfterSeconds": settings.otp_resend_seconds,
        "expiresInSeconds": settings.otp_expiry_seconds,
    }
    if settings.demo_mode:
        res["demoOtp"] = code
    return res


@router.post("/verify-otp")
@limiter.limit("10/minute")
def verify_otp(request: Request, payload: VerifyOtpRequest):
    """Verify hashed 5-digit OTP, provision Firebase Auth user + Firestore docs, and return Custom Token."""
    settings = get_settings()
    email = payload.email.strip().lower()
    doc_id = _email_doc_id(email)
    record = store.get_doc("otp_requests", doc_id)

    if not record:
        raise HTTPException(status_code=400, detail="No OTP request found. Please request a new code.")

    now = datetime.now(timezone.utc)
    if now > _parse_iso(record["expiresAt"]):
        store.delete_doc("otp_requests", doc_id)
        raise HTTPException(status_code=400, detail="OTP has expired. Please request a new code.")

    attempts = int(record.get("attempts", 0))
    if attempts >= settings.otp_max_attempts:
        store.delete_doc("otp_requests", doc_id)
        raise HTTPException(status_code=429, detail="Too many failed OTP attempts. Request a new code.")

    expected_hash = str(record.get("otpHash", ""))
    supplied_hash = _hash_otp(email, payload.otp)
    if not hmac.compare_digest(expected_hash, supplied_hash):
        store.update_doc("otp_requests", doc_id, {"attempts": attempts + 1})
        raise HTTPException(status_code=400, detail="Invalid OTP code. Please try again.")

    store.delete_doc("otp_requests", doc_id)

    role = str(record.get("role") or payload.role or "user").strip().lower()
    if role not in {"user", "provider"}:
        role = "user"
    if settings.demo_mode:
        uid = f"USR-{uuid.uuid5(uuid.NAMESPACE_DNS, email).hex[:8].upper()}"
        custom_token = "demo-provider-token" if role == "provider" else "demo-user-token"
    else:
        fb_auth = get_auth()
        try:
            fb_user = fb_auth.get_user_by_email(email)
        except fb_auth.UserNotFoundError:
            display = payload.registration.fullName if payload.registration else email.split("@")[0]
            fb_user = fb_auth.create_user(email=email, display_name=display, email_verified=True)
        uid = fb_user.uid
        existing_claims = fb_user.custom_claims or {}
        if existing_claims.get("role") not in {"admin", "super_admin", "kyc_officer", "finance_ops", "support_lead"}:
            fb_auth.set_custom_user_claims(uid, {**existing_claims, "role": role})
        raw_token = fb_auth.create_custom_token(uid, {"role": role})
        custom_token = raw_token.decode("utf-8") if isinstance(raw_token, bytes) else str(raw_token)

    provisioned = _ensure_user_and_provider_docs(
        uid=uid,
        email=email,
        role=role,
        registration=payload.registration,
    )
    return {
        "customToken": custom_token,
        "uid": uid,
        "role": role,
        **provisioned,
    }


@router.post("/session")
def sync_session(payload: SessionSyncRequest, user: Dict = Depends(verify_user_token)):
    """Sync Firebase Google Sign-In or Custom Token user into Firestore users/providers."""
    uid = user["uid"]
    email = user.get("email", "")
    name = user.get("name", "")
    photo = (payload.photoUrl or user.get("picture") or "").strip()
    sign_in_provider = (
        payload.provider
        or str((user.get("firebase") or {}).get("sign_in_provider") or "").strip()
        or "google"
    )
    provisioned = _ensure_user_and_provider_docs(
        uid=uid,
        email=email,
        role=payload.role,
        default_name=name,
        registration=payload.registration,
        fcm_token=payload.fcmToken or "",
        auth_provider=sign_in_provider,
        photo_url=photo,
        enforce_role_match=True,
    )
    resolved_role = provisioned["user"].get("role", payload.role)
    return {"uid": uid, "role": resolved_role, **provisioned}


@router.post("/logout")
def mobile_logout(body: Dict[str, Any], user: Dict = Depends(verify_user_token)):
    """Remove device FCM token on client logout."""
    uid = user["uid"]
    token_to_remove = str(body.get("fcmToken", "")).strip()
    user_doc = store.get_doc("users", uid)
    if user_doc and token_to_remove:
        remaining = [t for t in (user_doc.get("fcmTokens") or []) if t != token_to_remove]
        store.update_doc("users", uid, {"fcmTokens": remaining, "updatedAt": now_iso()})
    return {"loggedOut": True}


@router.delete("/account")
def delete_account(user: Dict = Depends(verify_user_token)):
    """Delete the authenticated user's profile, wishlist, provider listing status, and Firebase Auth account."""
    uid = user["uid"]
    settings = get_settings()
    store.delete_doc("wishlists", uid)
    prov = store.get_doc("providers", uid)
    if prov:
        store.update_doc(
            "providers",
            uid,
            {"status": "deleted", "available": False, "updatedAt": now_iso()},
        )
    store.delete_doc("users", uid)
    if not settings.demo_mode and uid:
        try:
            get_auth().delete_user(uid)
        except Exception as exc:
            logger.warning("Firebase delete_user failed for %s: %s", uid, exc)
    store.add_audit(f"User {uid} deleted their account")
    return {"deleted": True, "uid": uid}


# --- Existing Admin Panel endpoints preserved cleanly ---

@router.post("/verify")
@limiter.limit("10/minute")
def verify_login(request: Request, admin: Dict = Depends(verify_admin_token)):
    """Verify Firebase ID token and return authenticated admin profile."""
    uid = admin.get("uid", "")
    email = admin.get("email", "")
    fallback_name = email.split("@")[0] if email else "Admin"
    try:
        profile = store.get_doc("admins", uid) or {}
    except Exception:
        profile = {}
    return {
        "authenticated": True,
        "uid": uid,
        "email": email,
        "name": profile.get("name") or admin.get("name") or fallback_name,
        "avatarUrl": profile.get("avatarUrl") or admin.get("picture", ""),
        "role": admin.get("role", "super_admin"),
    }


@router.get("/me")
def get_me(admin: Dict = Depends(verify_admin_token)):
    uid = admin.get("uid", "")
    email = admin.get("email", "")
    fallback_name = email.split("@")[0] if email else "Admin"
    try:
        profile = store.get_doc("admins", uid) or {}
    except Exception:
        profile = {}
    return {
        "uid": uid,
        "email": email,
        "name": profile.get("name") or admin.get("name") or fallback_name,
        "avatarUrl": profile.get("avatarUrl") or admin.get("picture", ""),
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
        store.create_doc(
            "admins",
            {
                "id": uid,
                "email": admin.get("email", ""),
                "role": admin.get("role", "super_admin"),
                **updates,
            },
            doc_id=uid,
        )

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


def _admin_session_ttl_minutes() -> int:
    return max(15, int(get_settings().admin_session_ttl_minutes or 720))


def _parse_os(ua: str) -> str:
    low = ua.lower()
    if "windows" in low:
        return "Windows"
    if "android" in low:
        return "Android"
    if "iphone" in low or "ipad" in low or "ios" in low:
        return "iOS"
    if "mac os" in low or "macintosh" in low:
        return "macOS"
    if "linux" in low:
        return "Linux"
    return "Unknown"


def _is_session_expired(session_doc: Dict[str, Any]) -> bool:
    exp_raw = session_doc.get("expiresAt")
    ttl_mins = _admin_session_ttl_minutes()
    if not exp_raw:
        last_raw = session_doc.get("lastActiveAt") or session_doc.get("createdAt")
        if not last_raw:
            return True
        try:
            return (datetime.now(timezone.utc) - _parse_iso(str(last_raw))) >= timedelta(minutes=ttl_mins)
        except ValueError:
            return True
    try:
        return datetime.now(timezone.utc) >= _parse_iso(str(exp_raw))
    except ValueError:
        return True


@router.post("/sessions/register")
def register_session(request: Request, admin: Dict = Depends(verify_admin_token)):
    """Record a new admin browser session or heartbeat an existing active session."""
    ua = request.headers.get("user-agent", "Unknown")
    browser = "Edge" if "Edg" in ua else "Chrome" if "Chrome" in ua else "Firefox" if "Firefox" in ua else "Safari" if "Safari" in ua else "Browser"
    os_name = _parse_os(ua)
    device = "Mobile" if ("Mobile" in ua or os_name in {"Android", "iOS"}) else os_name if os_name != "Unknown" else "Desktop"
    ip = request.headers.get("x-forwarded-for", request.client.host if request.client else "127.0.0.1").split(",")[0].strip()
    incoming_sid = (request.headers.get("x-session-id") or "").strip()
    ttl_mins = _admin_session_ttl_minutes()
    now_dt = datetime.now(timezone.utc)
    now_str = now_dt.isoformat()
    expires_str = (now_dt + timedelta(minutes=ttl_mins)).isoformat()

    if incoming_sid:
        existing = store.get_doc("admin_sessions", incoming_sid)
        if existing:
            if existing.get("uid") and existing.get("uid") != admin.get("uid"):
                raise HTTPException(status_code=403, detail="Session belongs to a different admin")
            if existing.get("revoked"):
                raise HTTPException(status_code=401, detail="This admin session was revoked")
            if _is_session_expired(existing):
                store.update_doc("admin_sessions", incoming_sid, {"revoked": True, "revokedAt": now_str, "expiredReason": "ttl"})
                raise HTTPException(status_code=401, detail="This admin session expired")
            # Avoid redundant Firestore writes & onSnapshot fan-out on frequent page navigations.
            last_raw = existing.get("lastActiveAt")
            meta_same = (
                existing.get("ip") == ip
                and existing.get("device") == device
                and existing.get("browser") == browser
                and existing.get("os") == os_name
            )
            if last_raw and meta_same:
                try:
                    if (now_dt - _parse_iso(str(last_raw))) < timedelta(minutes=15):
                        return existing
                except ValueError:
                    pass
            updated = store.update_doc(
                "admin_sessions",
                incoming_sid,
                {"lastActiveAt": now_str, "ip": ip, "device": device, "browser": browser, "os": os_name},
            )
            return updated or existing

    sid = incoming_sid or f"SES-{uuid.uuid4().hex[:8].upper()}"
    session_doc = {
        "id": sid,
        "uid": admin.get("uid", ""),
        "email": admin.get("email", ""),
        "name": admin.get("name", ""),
        "device": device,
        "browser": browser,
        "os": os_name,
        "ip": ip,
        "createdAt": now_str,
        "lastActiveAt": now_str,
        "expiresAt": expires_str,
        "revoked": False,
    }
    store.create_doc("admin_sessions", session_doc, doc_id=sid)
    return session_doc


@router.get("/sessions")
def list_sessions(_admin: Dict = Depends(verify_admin_token)):
    items = [
        s for s in store.list_collection("admin_sessions", limit=50, order_by_desc="lastActiveAt")
        if not s.get("revoked") and not _is_session_expired(s)
    ]
    items.sort(key=lambda x: str(x.get("lastActiveAt", "")), reverse=True)
    return {
        "items": items,
        "ttlMinutes": _admin_session_ttl_minutes(),
        "idleTimeoutMinutes": max(5, int(get_settings().admin_idle_timeout_minutes or 30)),
    }


@router.post("/sessions/{session_id}/revoke")
def revoke_session(session_id: str, admin: Dict = Depends(verify_admin_token)):
    existing = store.get_doc("admin_sessions", session_id)
    if not existing:
        raise HTTPException(status_code=404, detail="Session not found")
    if existing.get("uid") != admin.get("uid") and admin.get("role") != "super_admin":
        raise HTTPException(status_code=403, detail="Only a Super Admin can revoke another admin's session")
    updated = store.update_doc(
        "admin_sessions",
        session_id,
        {"revoked": True, "revokedAt": now_iso(), "revokedBy": admin.get("email", "admin")},
    )
    if not updated:
        raise HTTPException(status_code=404, detail="Session not found")
    store.add_audit(f"{admin.get('email', 'admin')} revoked session {session_id}")
    return {"revoked": True, "id": session_id}
