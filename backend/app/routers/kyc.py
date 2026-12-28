from typing import Dict

from fastapi import APIRouter, Depends, HTTPException, Query

from app.core.security import require_roles, verify_user_token
from app.models.schemas import AdminKycDecisionRequest, KycSubmitRequest
from app.services.cloudinary_service import generate_signed_kyc_url
from app.services.notifications_service import create_and_push_notification
from app.services.store import now_iso, store

router = APIRouter(tags=["KYC Verification"])

# NOTE: Production KYC verification should be integrated with a licensed KYC / UIDAI-compliant provider
# rather than manual image inspection. Never persist full 12-digit Aadhaar numbers.


@router.post("/kyc/submit")
def submit_user_kyc(payload: KycSubmitRequest, user: Dict = Depends(verify_user_token)):
    """Record one-time user KYC submission with mandatory document paths and history."""
    uid = user["uid"]
    front_path = str(payload.frontStoragePath or "").strip()
    selfie_path = str(payload.selfieStoragePath or "").strip()
    expected_prefix = f"kyc/{uid}/"
    if not front_path or not selfie_path:
        raise HTTPException(
            status_code=400,
            detail="Both Aadhaar front photo and selfie photo are required.",
        )
    if not front_path.startswith(expected_prefix) or not selfie_path.startswith(expected_prefix):
        raise HTTPException(
            status_code=400,
            detail="KYC files must be uploaded under your own private kyc/{uid}/ path.",
        )

    existing_user = store.get_doc("users", uid) or {}
    existing_status = str(existing_user.get("kycStatus", "")).strip().lower()
    if existing_status == "verified":
        raise HTTPException(
            status_code=403,
            detail="Your KYC is already verified and locked. Contact support to request re-verification.",
        )
    if existing_status in ("pending", "pending_kyc", "under_review") or bool(existing_user.get("kycSubmittedOnce")):
        raise HTTPException(
            status_code=409,
            detail="KYC verification can only be submitted once per account. Contact support if you need assistance.",
        )

    now = now_iso()
    history = list(existing_user.get("kycHistory") or [])
    history.append(
        {
            "action": "submitted",
            "status": "pending",
            "aadhaarLast4": payload.aadhaarLast4,
            "frontStoragePath": front_path,
            "selfieStoragePath": selfie_path,
            "timestamp": now,
        }
    )
    updated = store.update_doc(
        "users",
        uid,
        {
            "aadhaarLast4": payload.aadhaarLast4,
            "kycPaths": {
                "front": front_path,
                "selfie": selfie_path,
            },
            "kycStatus": "pending",
            "kycSubmittedOnce": True,
            "kycSubmittedAt": existing_user.get("kycSubmittedAt") or now,
            "kycRejectedReason": "",
            "kycHistory": history,
            "updatedAt": now,
        },
    )
    if not updated:
        raise HTTPException(status_code=404, detail="User profile not found")

    store.add_audit(
        f"User {updated.get('name', uid)} submitted one-time Aadhaar KYC (••••{payload.aadhaarLast4})",
        admin_id=uid,
        action="user_kyc_submit",
        collection="users",
        doc_id=uid,
        previous_status=existing_status or "not_submitted",
        new_status="pending",
    )
    return {
        "kycStatus": "pending",
        "kycSubmittedOnce": True,
        "aadhaarLast4": payload.aadhaarLast4,
        "submittedAt": existing_user.get("kycSubmittedAt") or now,
    }


@router.get("/admin/kyc/{uid}/docs")
def get_kyc_signed_urls(
    uid: str,
    target: str = Query(default="user"),
    admin: Dict = Depends(require_roles(["kyc_officer"])),
):
    """Return short-lived signed URLs for user KYC or masked GSTIN/bank details for provider KYC."""
    actor = str(admin.get("email") or admin.get("uid") or "admin")
    if target == "provider":
        from app.routers.provider_ops import mask_account_number
        from app.routers.providers import missing_provider_kyc_fields

        prov_doc = store.get_doc("providers", uid)
        if not prov_doc:
            raise HTTPException(status_code=404, detail="Provider not found")
        bank = prov_doc.get("bankAccount") or prov_doc.get("bankDetails") or {}
        if not isinstance(bank, dict):
            bank = {}
        raw_masked = str(bank.get("accountNumberMasked") or "").strip()
        if not raw_masked:
            raw_acc = str(bank.get("accountNumber") or "").strip()
            last4 = str(bank.get("accountLast4") or "").strip()
            if raw_acc:
                raw_masked = mask_account_number(raw_acc)
            elif last4:
                raw_masked = f"XXXXXX{last4[-4:]}"
        store.add_audit(f"Admin {actor} viewed KYC details for provider {uid}")
        return {
            "uid": uid,
            "target": "provider",
            "businessName": str(prov_doc.get("businessName") or "").strip(),
            "ownerName": str(prov_doc.get("ownerName") or "").strip(),
            "gstin": str(prov_doc.get("gstin") or "").strip(),
            "kycStatus": str(prov_doc.get("kycStatus") or "not_uploaded").strip(),
            "kycRejectedReason": str(prov_doc.get("kycRejectedReason") or "").strip(),
            "bankAccount": {
                "accountNumberMasked": raw_masked,
                "bankName": str(bank.get("bankName") or "").strip(),
                "holderName": str(bank.get("holderName") or bank.get("accountHolderName") or "").strip(),
                "ifscCode": str(bank.get("ifscCode") or bank.get("ifsc") or "").strip().upper(),
                "upiId": str(bank.get("upiId") or "").strip(),
            },
            "missingFields": missing_provider_kyc_fields(prov_doc),
        }

    user_doc = store.get_doc("users", uid) or {}
    paths = user_doc.get("kycPaths") or {}
    urls: Dict[str, str] = {}
    for key in ("front", "selfie"):
        p = str(paths.get(key, "")).strip()
        if p:
            try:
                urls[key] = generate_signed_kyc_url(p)
            except Exception:
                urls[key] = ""
        else:
            urls[key] = ""

    store.add_audit(f"Admin {actor} viewed KYC docs for user {uid}")
    return {
        "uid": uid,
        "target": "user",
        "aadhaarLast4": user_doc.get("aadhaarLast4", ""),
        "kycStatus": user_doc.get("kycStatus", "not_submitted"),
        "frontUrl": urls.get("front", ""),
        "selfieUrl": urls.get("selfie", ""),
    }


@router.patch("/admin/kyc/{uid}")
def decide_kyc(
    uid: str,
    payload: AdminKycDecisionRequest,
    admin: Dict = Depends(require_roles(["kyc_officer"])),
):
    """Approve or reject user Aadhaar KYC or provider GSTIN KYC and push notification."""
    now = now_iso()
    actor = str(admin.get("email") or admin.get("uid") or "admin")
    admin_uid = str(admin.get("uid") or actor)
    if payload.target == "provider":
        from app.routers.providers import missing_provider_kyc_fields

        existing_prov = store.get_doc("providers", uid)
        if not existing_prov:
            raise HTTPException(status_code=404, detail="Provider not found")
        prev_status = str(existing_prov.get("kycStatus", existing_prov.get("status", "pending"))).strip().lower()
        if prev_status in ("verified", "gstin_verified", "approved"):
            raise HTTPException(
                status_code=409,
                detail="Provider KYC is already approved and permanently locked.",
            )
        missing = missing_provider_kyc_fields(existing_prov)
        if missing:
            raise HTTPException(
                status_code=400,
                detail=f"All provider details are required before approving or rejecting KYC. Missing: {', '.join(missing)}.",
            )
        reason_clean = str(payload.reason or "").strip()
        if not payload.approved and not reason_clean:
            raise HTTPException(status_code=400, detail="Rejection reason is required.")
        history = list(existing_prov.get("kycHistory") or [])
        history.append(
            {
                "action": "approved" if payload.approved else "rejected",
                "status": "gstin_verified" if payload.approved else "rejected",
                "adminId": admin_uid,
                "adminEmail": actor,
                "reason": "" if payload.approved else reason_clean[:300],
                "timestamp": now,
            }
        )
        updates = (
            {
                "kycStatus": "gstin_verified",
                "kycSubmittedOnce": True,
                "status": "live",
                "kycRejectedReason": "",
                "kycRejectedAt": "",
                "kycHistory": history,
                "docs": {"gstinCert": True, "panCard": True, "bankProof": True},
                "controls": {
                    "storefrontLive": True,
                    "autoApproveListings": True,
                    "featuredPartner": False,
                    "payoutsEnabled": True,
                },
                "updatedAt": now,
            }
            if payload.approved
            else {
                "kycStatus": "rejected",
                "status": "paused",
                "kycRejectedReason": reason_clean[:300],
                "kycRejectedAt": now,
                "kycHistory": history,
                "updatedAt": now,
            }
        )
        updated = store.update_doc("providers", uid, {**updates, "kycVerifiedAt": now} if payload.approved else updates)
        owner_uid = str(updated.get("ownerUid") or uid)
        if store.get_doc("users", owner_uid):
            store.update_doc(
                "users",
                owner_uid,
                {
                    "kycStatus": "verified" if payload.approved else "rejected",
                    "kycRejectedReason": "" if payload.approved else reason_clean[:300],
                    "kycRejectedAt": "" if payload.approved else now,
                    **({"kycVerifiedAt": now} if payload.approved else {}),
                    "updatedAt": now,
                },
            )
        create_and_push_notification(
            recipient_uid=owner_uid,
            target_role="provider",
            category="product",
            title="Provider KYC Approved" if payload.approved else "Provider KYC Rejected",
            body=(
                f"{updated.get('businessName', 'Your storefront')} is now verified and live."
                if payload.approved
                else f"Reason: {reason_clean[:200]}"
            ),
            target_route="/provider-business-details",
            ref_id=uid,
        )
        store.add_audit(
            f"{actor} {'approved' if payload.approved else 'rejected'} provider KYC for {updated.get('businessName', uid)}",
            admin_id=admin_uid,
            action="provider_kyc_approve" if payload.approved else "provider_kyc_reject",
            collection="providers",
            doc_id=uid,
            previous_status=prev_status,
            new_status="gstin_verified" if payload.approved else "rejected",
        )
        return updated

    existing_user = store.get_doc("users", uid)
    if not existing_user:
        raise HTTPException(status_code=404, detail="User not found")
    prev_user_status = str(existing_user.get("kycStatus", "pending"))
    if prev_user_status.lower() == "verified":
        raise HTTPException(
            status_code=409,
            detail="User KYC is already verified and permanently locked.",
        )
    user_reason = str(payload.reason or "").strip()
    if not payload.approved and not user_reason:
        raise HTTPException(status_code=400, detail="Rejection reason is required.")
    new_status = "verified" if payload.approved else "rejected"
    history = list(existing_user.get("kycHistory") or [])
    history.append(
        {
            "action": "approved" if payload.approved else "rejected",
            "status": new_status,
            "adminId": admin_uid,
            "adminEmail": actor,
            "reason": "" if payload.approved else user_reason[:300],
            "timestamp": now,
        }
    )
    user_updates = {
        "kycStatus": new_status,
        "kycRejectedReason": "" if payload.approved else user_reason[:300],
        "kycRejectedAt": "" if payload.approved else now,
        "kycHistory": history,
        "updatedAt": now,
    }
    if payload.approved:
        user_updates["kycVerifiedAt"] = now
    updated_user = store.update_doc("users", uid, user_updates)

    create_and_push_notification(
        recipient_uid=uid,
        target_role="user",
        category="booking",
        title="KYC Verified ✓" if payload.approved else "KYC Rejected",
        body=(
            "Your Aadhaar & selfie verification is complete. You can book all Rentiq items."
            if payload.approved
            else f"KYC needs attention: {payload.reason or 'Please re-upload Aadhaar & selfie.'}"
        ),
        target_route="/kyc-verification",
        ref_id=uid,
    )
    store.add_audit(
        f"{actor} set user KYC {new_status} for {updated_user.get('name', uid)}",
        admin_id=admin_uid,
        action="user_kyc_approve" if payload.approved else "user_kyc_reject",
        collection="users",
        doc_id=uid,
        previous_status=prev_user_status,
        new_status=new_status,
    )
    return updated_user


@router.post("/kyc/request-change")
def request_kyc_reverification(body: Dict[str, str], user: Dict = Depends(verify_user_token)):
    """Allow a verified user/provider to open a support ticket requesting KYC detail change."""
    uid = str(user["uid"])
    reason = str(body.get("reason") or "Requesting KYC re-verification").strip()[:1000]
    now = now_iso()
    ticket = store.create_doc(
        "support_tickets",
        {
            "userId": uid,
            "subject": "KYC Re-verification Request",
            "message": reason,
            "category": "kyc_change",
            "status": "open",
            "createdAt": now,
            "updatedAt": now,
        },
    )
    store.add_audit(f"User {uid} requested KYC re-verification (ticket {ticket.get('id', '')})")
    return {"ticketId": ticket.get("id", ""), "status": "open"}
