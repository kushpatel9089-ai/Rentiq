import csv
import io
from typing import Dict, Optional
from fastapi import APIRouter, Depends, HTTPException, Query
from fastapi.responses import StreamingResponse

from app.core.config import get_settings
from app.core.firebase import get_auth
from app.core.security import require_roles, verify_admin_token, verify_user_token
from app.models.schemas import DepositAdjustRequest, FcmTokenRequest, StatusActionRequest, UserCreate, UserUpdate
from app.services.store import now_iso, paginate_items, store

router = APIRouter(prefix="/users", tags=["Users"])


@router.get("")
def list_users(
    tab: str = Query(default="all"),
    search: str = Query(default=""),
    sort: str = Query(default="recent"),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=10, ge=1, le=100),
    _admin: Dict = Depends(verify_admin_token),
):
    all_users = store.list_collection("users")
    items = list(all_users)
    if tab == "active":
        items = [u for u in items if u.get("status") == "active"]
    elif tab == "kyc_pending":
        items = [u for u in items if u.get("kycStatus") == "pending"]
    elif tab == "suspended":
        items = [u for u in items if u.get("status") == "suspended"]
    elif tab == "high_value":
        items = [u for u in items if u.get("depositHeld", 0) >= 5000]

    if search:
        q = search.lower()
        items = [
            u for u in items
            if q in u.get("name", "").lower()
            or q in u.get("email", "").lower()
            or q in u.get("phone", "").lower()
            or q in u.get("id", "").lower()
        ]

    if sort == "trust":
        items.sort(key=lambda u: int(u.get("trustScore", 0)), reverse=True)
    elif sort == "name":
        items.sort(key=lambda u: str(u.get("name", "")).lower())
    elif sort == "deposit":
        items.sort(key=lambda u: int(u.get("depositHeld", 0) or 0), reverse=True)
    else:
        items.sort(key=lambda u: str(u.get("createdAt", "")), reverse=True)

    paged = paginate_items(items, page=page, limit=limit)
    return {
        **paged,
        "allCount": len(all_users),
        "kpis": {
            "verifiedKyc": sum(1 for u in all_users if u.get("kycStatus") == "verified"),
            "pendingKyc": sum(1 for u in all_users if u.get("kycStatus") == "pending"),
            "notUploadedKyc": sum(
                1 for u in all_users
                if str(u.get("kycStatus") or "").strip().lower() in ("", "not_submitted", "not_uploaded", "none", "null")
            ),
            "restricted": sum(1 for u in all_users if u.get("status") == "flagged"),
            "banned": sum(1 for u in all_users if u.get("status") == "suspended"),
        },
    }


def _csv_safe(val):
    s = "" if val is None else str(val)
    if s and s[0] in ("=", "+", "-", "@", "\t", "\r"):
        return f"'{s}"
    return s


@router.get("/export")
def export_users_csv(_admin: Dict = Depends(verify_admin_token)):
    items = store.list_collection("users")
    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(["ID", "Name", "Email", "Phone", "City", "KYC Status", "Active Rentals", "Deposit Held", "Trust Score", "Status"])
    for u in items:
        writer.writerow([
            _csv_safe(u.get("id")), _csv_safe(u.get("name")), _csv_safe(u.get("email")), _csv_safe(u.get("phone")),
            _csv_safe(u.get("city")), _csv_safe(u.get("kycStatus")), _csv_safe(u.get("activeRentalsCount", 0)),
            _csv_safe(u.get("depositHeld", 0)), _csv_safe(u.get("trustScore", 0)), _csv_safe(u.get("status")),
        ])
    buf.seek(0)
    return StreamingResponse(
        iter([buf.getvalue()]),
        media_type="text/csv",
        headers={"Content-Disposition": "attachment; filename=rentiq_users.csv"},
    )


@router.post("")
def create_user(payload: UserCreate, _admin: Dict = Depends(require_roles(["kyc_officer", "support_lead"]))):
    store.assert_valid_city(payload.city)
    user = store.create_doc("users", {
        **payload.model_dump(),
        "activeRentalsCount": 0,
        "activeRentalItems": "",
        "depositHeld": 0,
        "trustScore": 85,
        "status": "active" if payload.kycStatus == "verified" else "pending",
        "avatar": "../assets/images/avatars/farhan.svg",
        "permissions": {"allowBookings": True, "instantCheckout": True, "promoEligible": True, "chatAccess": True},
    })
    store.add_audit(f"Created user {user['name']} ({user['id']})")
    return user


@router.patch("/{user_id}")
def update_user(user_id: str, payload: UserUpdate, admin: Dict = Depends(require_roles(["kyc_officer", "support_lead"]))):
    existing = store.get_doc("users", user_id)
    if not existing:
        raise HTTPException(status_code=404, detail="User not found")

    updates = {k: v for k, v in payload.model_dump().items() if v is not None}
    if "city" in updates and updates["city"]:
        store.assert_valid_city(updates["city"])
    # Duplicate email / phone check across users
    if "email" in updates or "phone" in updates:
        all_users = store.list_collection("users")
        for u in all_users:
            if u.get("id") == user_id:
                continue
            if "email" in updates and str(u.get("email", "")).lower() == str(updates["email"]).lower():
                raise HTTPException(status_code=409, detail="Email is already in use by another user")
            if "phone" in updates and str(u.get("phone", "")).replace(" ", "") == str(updates["phone"]).replace(" ", ""):
                raise HTTPException(status_code=409, detail="Mobile number is already in use by another user")

    if not get_settings().demo_mode and any(k in updates for k in ("name", "email", "phone")):
        try:
            fb_kw: Dict = {}
            if "name" in updates:
                fb_kw["display_name"] = updates["name"]
            if "email" in updates:
                fb_kw["email"] = updates["email"]
            if "phone" in updates and str(updates["phone"]).startswith("+"):
                fb_kw["phone_number"] = updates["phone"].replace(" ", "")
            if fb_kw:
                get_auth().update_user(user_id, **fb_kw)
        except Exception as exc:
            raise HTTPException(status_code=400, detail=f"Firebase Auth update failed: {exc}") from exc

    updates["updatedAt"] = now_iso()
    updated = store.update_doc("users", user_id, updates)
    actor = admin.get("email") or admin.get("uid", "admin")
    store.add_audit(f"{actor} updated user {user_id} ({', '.join(updates.keys())})")
    return updated


@router.post("/{user_id}/deposit-adjust")
def adjust_user_deposit(user_id: str, payload: DepositAdjustRequest, admin: Dict = Depends(require_roles(["finance_ops"]))):
    user = store.get_doc("users", user_id)
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    new_amount = 0 if payload.action == "refund" else payload.amount
    updated = store.update_doc("users", user_id, {"depositHeld": new_amount, "updatedAt": now_iso()})
    store.add_audit(f"{admin.get('email', 'admin')} deposit {payload.action} for {user['name']} (₹{new_amount:,})")
    return updated


@router.post("/fcm-token")
def register_fcm_token(payload: FcmTokenRequest, user: Dict = Depends(verify_user_token)):
    """Register a device FCM push token on users/{uid}."""
    uid = user["uid"]
    user_doc = store.get_doc("users", uid) or {}
    tokens = [str(t) for t in (user_doc.get("fcmTokens") or []) if str(t).strip()]
    if payload.token not in tokens:
        tokens.append(payload.token)
    store.set_doc(
        "users",
        uid,
        {"fcmTokens": tokens[-10:], "role": payload.role, "updatedAt": now_iso()},
        merge=True,
    )
    return {"registered": True, "count": min(len(tokens), 10)}


@router.post("/{user_id}/suspend")
def suspend_user(
    user_id: str,
    payload: Optional[StatusActionRequest] = None,
    admin: Dict = Depends(require_roles(["kyc_officer", "support_lead"])),
):
    target_status = payload.status if payload and payload.status in ("suspended", "banned") else "suspended"
    reason = (payload.reason if payload else "") or f"Account {target_status} by admin"
    actor = admin.get("email") or admin.get("uid", "admin")
    ts = now_iso()

    updated = store.update_doc("users", user_id, {
        "status": target_status,
        "statusReason": reason,
        "actedBy": actor,
        "actedAt": ts,
        "updatedAt": ts,
    })
    if not updated:
        raise HTTPException(status_code=404, detail="User not found")

    if not get_settings().demo_mode:
        try:
            get_auth().update_user(user_id, disabled=True)
            get_auth().revoke_refresh_tokens(user_id)
        except Exception:
            pass

    store.add_audit(f"{actor} {target_status} user {user_id}: {reason}")
    return updated


@router.post("/{user_id}/unsuspend")
def unsuspend_user(
    user_id: str,
    payload: Optional[StatusActionRequest] = None,
    admin: Dict = Depends(require_roles(["kyc_officer", "support_lead"])),
):
    reason = (payload.reason if payload else "") or "Account reinstated by admin"
    actor = admin.get("email") or admin.get("uid", "admin")
    ts = now_iso()

    updated = store.update_doc("users", user_id, {
        "status": "active",
        "statusReason": reason,
        "actedBy": actor,
        "actedAt": ts,
        "updatedAt": ts,
    })
    if not updated:
        raise HTTPException(status_code=404, detail="User not found")

    if not get_settings().demo_mode:
        try:
            get_auth().update_user(user_id, disabled=False)
        except Exception:
            pass

    store.add_audit(f"{actor} unsuspended user {user_id}: {reason}")
    return updated


@router.post("/{user_id}/force-logout")
def force_logout_user(user_id: str, admin: Dict = Depends(require_roles(["kyc_officer", "support_lead"]))):
    actor = admin.get("email") or admin.get("uid", "admin")
    ts = now_iso()
    updated = store.update_doc("users", user_id, {"forceLogoutAt": ts, "actedBy": actor, "actedAt": ts})
    if not updated:
        raise HTTPException(status_code=404, detail="User not found")

    if not get_settings().demo_mode:
        try:
            get_auth().revoke_refresh_tokens(user_id)
        except Exception:
            pass

    store.add_audit(f"{actor} forced logout for user {user_id}")
    return {"forcedLogout": True, "forceLogoutAt": ts, "id": user_id}


ACTIVE_BOOKING_STAGES_FOR_DELETE = {
    "requested",
    "confirmed",
    "qr_verified",
    "pending_handover",
    "out_for_delivery",
    "in_transit",
    "in_use",
    "return_inspection",
    "overdue",
}


def _perform_self_account_deletion(uid: str) -> Dict:
    active_bookings = [
        b for b in store.list_collection("bookings")
        if b.get("userId") == uid and str(b.get("stage", "")).lower() in ACTIVE_BOOKING_STAGES_FOR_DELETE
    ]
    if active_bookings:
        raise HTTPException(
            status_code=409,
            detail=f"You have {len(active_bookings)} active or pending order(s). Complete or cancel them before deleting your account.",
        )

    ts = now_iso()
    # Anonymize past bookings/orders (keep financial records for invoices & tax compliance).
    for b in store.list_collection("bookings"):
        if b.get("userId") == uid:
            addr = dict(b.get("addressSnapshot") or {})
            if addr:
                addr["name"] = "Deleted User"
                addr["phone"] = ""
                addr["houseFlat"] = ""
                addr["street"] = ""
            store.update_doc(
                "bookings",
                b["id"],
                {
                    "userName": "Deleted User",
                    "addressSnapshot": addr,
                    "anonymizedAt": ts,
                },
            )

    # Remove wishlist & subcollections in live Firestore.
    store.delete_doc("wishlists", uid)
    if not get_settings().demo_mode:
        try:
            from app.core.firebase import get_db
            db = get_db()
            user_ref = db.collection("users").document(uid)
            for sub_name in ("addresses", "payment_methods"):
                for snap in user_ref.collection(sub_name).stream():
                    snap.reference.delete()
        except Exception:
            pass

    store.delete_doc("users", uid)

    if not get_settings().demo_mode:
        try:
            get_auth().delete_user(uid)
        except Exception:
            pass

    store.add_audit(f"User {uid} self-deleted & anonymized account")
    return {"deleted": True, "id": uid, "anonymizedAt": ts}


@router.delete("/me")
def delete_my_account(user: Dict = Depends(verify_user_token)):
    """Self-service account deletion: blocks if active orders exist, anonymizes history, deletes Auth user."""
    return _perform_self_account_deletion(str(user["uid"]))


@router.post("/delete-account")
def delete_my_account_post(user: Dict = Depends(verify_user_token)):
    """POST alias for self-service account deletion."""
    return _perform_self_account_deletion(str(user["uid"]))


@router.delete("/{user_id}")
def delete_user_and_account(user_id: str, _admin: Dict = Depends(require_roles(["super_admin"]))):
    """Permanently delete a user's Firestore profile and Firebase Auth account."""
    deleted = store.delete_doc("users", user_id)
    if not deleted:
        raise HTTPException(status_code=404, detail="User not found")

    from app.core.config import get_settings
    from app.core.firebase import get_auth

    if not get_settings().demo_mode:
        try:
            get_auth().delete_user(user_id)
        except Exception:
            pass

    store.add_audit(f"Deleted user and account {user_id}")
    return {"deleted": True, "id": user_id}


@router.get("/{user_id}/kyc-docs")
def get_user_kyc_docs(user_id: str, admin: Dict = Depends(require_roles(["kyc_officer"]))):
    user = store.get_doc("users", user_id)
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    store.add_audit(f"Admin {admin.get('email', admin.get('uid', 'admin'))} viewed legacy kyc-docs for user {user_id}")
    docs = user.get("kycDocs") or {
        "aadhaarFront": user.get("aadhaarFront", ""),
        "panCard": user.get("panCard", ""),
        "selfie": user.get("selfie", ""),
        "docNumber": user.get("kycDocId", "Pending submission"),
    }
    return {"userId": user_id, "kycStatus": user.get("kycStatus", "pending"), "docs": docs}
