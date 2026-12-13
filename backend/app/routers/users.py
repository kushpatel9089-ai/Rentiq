import csv
import io
from typing import Dict, Optional
from fastapi import APIRouter, Depends, HTTPException, Query
from fastapi.responses import StreamingResponse

from app.core.config import get_settings
from app.core.firebase import get_auth
from app.core.security import require_roles, verify_admin_token, verify_user_token
from app.models.schemas import DepositAdjustRequest, FcmTokenRequest, UserCreate, UserUpdate
from app.services.store import now_iso, paginate_items, store

router = APIRouter(prefix="/users", tags=["Users"])


@router.get("")
def list_users(
    tab: str = Query(default="all"),
    search: str = Query(default=""),
    sort: str = Query(default="recent"),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=10, ge=1, le=50),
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
    else:
        items.sort(key=lambda u: str(u.get("createdAt", "")), reverse=True)

    paged = paginate_items(items, page=page, limit=limit)
    return {
        **paged,
        "allCount": len(all_users),
        "kpis": {
            "verifiedKyc": sum(1 for u in all_users if u.get("kycStatus") == "verified"),
            "pendingKyc": sum(1 for u in all_users if u.get("kycStatus") == "pending"),
            "restricted": sum(1 for u in all_users if u.get("status") == "flagged"),
            "banned": sum(1 for u in all_users if u.get("status") == "suspended"),
        },
    }


@router.get("/export")
def export_users_csv(_admin: Dict = Depends(verify_admin_token)):
    items = store.list_collection("users")
    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(["ID", "Name", "Email", "Phone", "City", "KYC Status", "Active Rentals", "Deposit Held", "Trust Score", "Status"])
    for u in items:
        writer.writerow([
            u.get("id"), u.get("name"), u.get("email"), u.get("phone"),
            u.get("city"), u.get("kycStatus"), u.get("activeRentalsCount", 0),
            u.get("depositHeld", 0), u.get("trustScore", 0), u.get("status"),
        ])
    buf.seek(0)
    return StreamingResponse(
        iter([buf.getvalue()]),
        media_type="text/csv",
        headers={"Content-Disposition": "attachment; filename=rentlux_users.csv"},
    )


@router.post("")
def create_user(payload: UserCreate, _admin: Dict = Depends(require_roles(["kyc_officer", "support_lead"]))):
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
def update_user(user_id: str, payload: UserUpdate, _admin: Dict = Depends(require_roles(["kyc_officer", "support_lead"]))):
    updates = {k: v for k, v in payload.model_dump().items() if v is not None}
    updated = store.update_doc("users", user_id, updates)
    if not updated:
        raise HTTPException(status_code=404, detail="User not found")
    store.add_audit(f"Updated user {user_id}")
    return updated


@router.post("/{user_id}/deposit-adjust")
def adjust_user_deposit(user_id: str, payload: DepositAdjustRequest, _admin: Dict = Depends(require_roles(["finance_ops"]))):
    user = store.get_doc("users", user_id)
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    new_amount = 0 if payload.action == "refund" else payload.amount
    updated = store.update_doc("users", user_id, {"depositHeld": new_amount})
    store.add_audit(f"Deposit {payload.action} for {user['name']} (₹{new_amount:,})")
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
def suspend_user(user_id: str, _admin: Dict = Depends(require_roles(["kyc_officer", "support_lead"]))):
    updated = store.update_doc("users", user_id, {"status": "suspended", "kycStatus": "suspended"})
    if not updated:
        raise HTTPException(status_code=404, detail="User not found")
    store.add_audit(f"Suspended user {user_id}")
    return updated


@router.post("/{user_id}/force-logout")
def force_logout_user(user_id: str, _admin: Dict = Depends(require_roles(["support_lead"]))):
    """Revoke Firebase refresh tokens and clear device push tokens."""
    user = store.get_doc("users", user_id)
    if not user:
        raise HTTPException(status_code=404, detail="User not found")
    if not get_settings().demo_mode:
        try:
            get_auth().revoke_refresh_tokens(user_id)
        except Exception:
            pass
    store.update_doc("users", user_id, {"fcmTokens": [], "updatedAt": now_iso()})
    store.add_audit(f"Forced logout & token revoke for {user.get('name', user_id)}")
    return {"revoked": True, "userId": user_id}
