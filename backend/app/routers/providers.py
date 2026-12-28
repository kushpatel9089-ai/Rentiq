from typing import Dict, Optional
from fastapi import APIRouter, Body, Depends, HTTPException, Query

from app.core.config import get_settings
from app.core.firebase import get_auth
from app.core.security import require_roles, verify_admin_token
from app.models.schemas import ProviderControlsUpdate, ProviderCreate, StatusActionRequest
from app.services.notifications_service import create_and_push_notification
from app.services.store import now_iso, paginate_items, store

router = APIRouter(prefix="/providers", tags=["Providers"])


def missing_provider_kyc_fields(provider: Dict) -> list[str]:
    """Return labels of required GSTIN & bank fields missing on a provider document."""
    bank = provider.get("bankAccount") or provider.get("bankDetails") or {}
    if not isinstance(bank, dict):
        bank = {}
    missing: list[str] = []
    if not str(provider.get("gstin") or "").strip():
        missing.append("GSTIN Number")
    acc = (
        str(bank.get("accountNumberMasked") or "").strip()
        or str(bank.get("accountLast4") or "").strip()
        or str(bank.get("accountNumber") or "").strip()
    )
    if not acc:
        missing.append("Bank Account")
    if not str(bank.get("bankName") or "").strip():
        missing.append("Bank Name")
    holder = str(bank.get("holderName") or bank.get("accountHolderName") or "").strip()
    if not holder:
        missing.append("Account Holder")
    ifsc = str(bank.get("ifscCode") or bank.get("ifsc") or "").strip()
    if not ifsc:
        missing.append("IFSC Code")
    if not str(bank.get("upiId") or "").strip():
        missing.append("UPI ID")
    return missing


@router.get("")
def list_providers(
    tab: str = Query(default="all"),
    search: str = Query(default=""),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=10, ge=1, le=100),
    _admin: Dict = Depends(verify_admin_token),
):
    all_providers = store.list_collection("providers")
    items = list(all_providers)
    if tab == "kyc_queue":
        items = [p for p in items if p.get("kycStatus") in ("pending", "kyc_pending", "under_review") or p.get("status") == "pending"]
    elif tab == "top_rated":
        items = [p for p in items if (p.get("rating") or 0) >= 4.7]
    elif tab == "paused":
        items = [p for p in items if p.get("status") == "paused"]
    elif tab == "frozen":
        items = [p for p in items if p.get("status") == "frozen"]

    if search:
        q = search.lower()
        items = [
            p for p in items
            if q in p.get("businessName", "").lower()
            or q in p.get("ownerName", "").lower()
            or q in p.get("gstin", "").lower()
        ]

    paged = paginate_items(items, page=page, limit=limit)
    avg_comm = int(sum(int(p.get("commissionRate", 12)) for p in all_providers) / max(1, len(all_providers)))
    return {
        **paged,
        "kpis": {
            "verifiedProviders": sum(1 for p in all_providers if p.get("status") == "live"),
            "pendingApproval": sum(1 for p in all_providers if p.get("kycStatus") in ("pending", "kyc_pending", "under_review") or p.get("status") == "pending"),
            "avgCommissionLabel": f"{avg_comm}% avg rate",
            "frozenPayouts": sum(1 for p in all_providers if p.get("status") == "frozen" or not p.get("controls", {}).get("payoutsEnabled", True)),
        },
    }


@router.post("")
def onboard_provider(payload: ProviderCreate, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    if payload.city:
        store.assert_valid_city(payload.city)
    provider = store.create_doc("providers", {
        **payload.model_dump(),
        "kycStatus": "kyc_pending",
        "listingsCount": 0,
        "rating": None,
        "status": "pending",
        "docs": {"gstinCert": True, "panCard": False, "bankProof": False},
        "controls": {"storefrontLive": True, "autoApproveListings": True, "featuredPartner": True, "payoutsEnabled": True},
    })
    store.add_audit(f"Onboarded provider {provider['businessName']}")
    return provider


@router.patch("/{provider_id}/controls")
def update_provider_controls(
    provider_id: str,
    payload: ProviderControlsUpdate,
    admin: Dict = Depends(require_roles(["kyc_officer", "finance_ops"])),
):
    existing = store.get_doc("providers", provider_id)
    if not existing:
        raise HTTPException(status_code=404, detail="Provider not found")

    updates = {k: v for k, v in payload.model_dump().items() if v is not None}
    if "city" in updates and updates["city"]:
        store.assert_valid_city(updates["city"])
    if "email" in updates:
        for p in store.list_collection("providers"):
            if p.get("id") != provider_id and str(p.get("email", "")).lower() == str(updates["email"]).lower():
                raise HTTPException(status_code=409, detail="Email is already used by another provider")
        uid = existing.get("ownerUid") or existing.get("uid") or existing.get("userId") or provider_id
        if uid and not get_settings().demo_mode:
            try:
                get_auth().update_user(uid, email=updates["email"])
            except Exception as exc:
                raise HTTPException(status_code=400, detail=f"Firebase Auth email update failed: {exc}") from exc

    updates["updatedAt"] = now_iso()
    updated = store.update_doc("providers", provider_id, updates)
    actor = admin.get("email") or admin.get("uid", "admin")
    store.add_audit(f"{actor} updated provider {updated['businessName']}")
    return updated


def _sync_provider_products_status(provider_id: str, provider_status: str) -> None:
    for prod in store.list_collection("products"):
        if prod.get("providerId") == provider_id:
            store.update_doc("products", prod["id"], {"providerStatus": provider_status})


@router.post("/{provider_id}/suspend")
def suspend_provider(
    provider_id: str,
    payload: Optional[StatusActionRequest] = None,
    admin: Dict = Depends(require_roles(["kyc_officer", "finance_ops"])),
):
    existing = store.get_doc("providers", provider_id)
    if not existing:
        raise HTTPException(status_code=404, detail="Provider not found")
    target_status = payload.status if payload and payload.status in ("suspended", "banned") else "suspended"
    reason = (payload.reason if payload else "") or f"Provider {target_status} by admin"
    actor = admin.get("email") or admin.get("uid", "admin")
    ts = now_iso()

    controls = dict(existing.get("controls", {}))
    controls["storefrontLive"] = False
    controls["payoutsEnabled"] = False

    updated = store.update_doc("providers", provider_id, {
        "status": target_status,
        "statusReason": reason,
        "actedBy": actor,
        "actedAt": ts,
        "controls": controls,
        "updatedAt": ts,
    })
    _sync_provider_products_status(provider_id, target_status)

    uid = existing.get("ownerUid") or existing.get("uid") or existing.get("userId") or provider_id
    if uid and not get_settings().demo_mode:
        try:
            get_auth().update_user(uid, disabled=True)
            get_auth().revoke_refresh_tokens(uid)
        except Exception:
            pass

    store.add_audit(f"{actor} {target_status} provider {existing['businessName']}: {reason}")
    return updated


@router.post("/{provider_id}/unsuspend")
def unsuspend_provider(
    provider_id: str,
    payload: Optional[StatusActionRequest] = None,
    admin: Dict = Depends(require_roles(["kyc_officer", "finance_ops"])),
):
    existing = store.get_doc("providers", provider_id)
    if not existing:
        raise HTTPException(status_code=404, detail="Provider not found")
    reason = (payload.reason if payload else "") or "Provider reinstated by admin"
    actor = admin.get("email") or admin.get("uid", "admin")
    ts = now_iso()

    controls = dict(existing.get("controls", {}))
    controls["storefrontLive"] = True
    controls["payoutsEnabled"] = True

    updated = store.update_doc("providers", provider_id, {
        "status": "live",
        "statusReason": reason,
        "actedBy": actor,
        "actedAt": ts,
        "controls": controls,
        "updatedAt": ts,
    })
    _sync_provider_products_status(provider_id, "live")

    uid = existing.get("ownerUid") or existing.get("uid") or existing.get("userId") or provider_id
    if uid and not get_settings().demo_mode:
        try:
            get_auth().update_user(uid, disabled=False)
        except Exception:
            pass

    store.add_audit(f"{actor} unsuspended provider {existing['businessName']}: {reason}")
    return updated


@router.post("/{provider_id}/kyc-approve")
def approve_provider_kyc(provider_id: str, admin: Dict = Depends(require_roles(["kyc_officer"]))):
    existing = store.get_doc("providers", provider_id)
    if not existing:
        raise HTTPException(status_code=404, detail="Provider not found")
    prev_status = str(existing.get("kycStatus", existing.get("status", "pending"))).strip().lower()
    if prev_status in ("verified", "gstin_verified", "approved"):
        raise HTTPException(
            status_code=409,
            detail="Provider KYC is already approved and permanently locked.",
        )
    missing = missing_provider_kyc_fields(existing)
    if missing:
        raise HTTPException(
            status_code=400,
            detail=f"All provider details are required before approving KYC. Missing: {', '.join(missing)}.",
        )
    ts = now_iso()
    actor = str(admin.get("email") or admin.get("uid") or "admin")
    admin_uid = str(admin.get("uid") or actor)
    history = list(existing.get("kycHistory") or [])
    history.append(
        {
            "action": "approved",
            "status": "gstin_verified",
            "adminId": admin_uid,
            "adminEmail": actor,
            "timestamp": ts,
        }
    )
    updated = store.update_doc("providers", provider_id, {
        "kycStatus": "gstin_verified",
        "kycSubmittedOnce": True,
        "kycRejectedReason": "",
        "kycRejectedAt": "",
        "kycVerifiedAt": ts,
        "kycHistory": history,
        "status": "live",
        "docs": {"gstinCert": True, "panCard": True, "bankProof": True},
        "controls": {"storefrontLive": True, "autoApproveListings": True, "featuredPartner": False, "payoutsEnabled": True},
        "updatedAt": ts,
    })
    owner_uid = str(existing.get("ownerUid") or provider_id)
    if store.get_doc("users", owner_uid):
        store.update_doc("users", owner_uid, {"kycStatus": "verified", "kycRejectedReason": "", "kycRejectedAt": "", "kycVerifiedAt": ts, "updatedAt": ts})
    create_and_push_notification(
        recipient_uid=owner_uid,
        target_role="provider",
        category="product",
        title="Provider KYC Approved",
        body=f"{updated['businessName']} is now verified and live.",
        target_route="/provider-business-details",
        ref_id=provider_id,
    )
    store.add_audit(
        f"{actor} approved KYC for {updated['businessName']}",
        admin_id=admin_uid,
        action="provider_kyc_approve",
        collection="providers",
        doc_id=provider_id,
        previous_status=prev_status,
        new_status="gstin_verified",
    )
    return updated


@router.post("/{provider_id}/kyc-reject")
def reject_provider_kyc(
    provider_id: str,
    payload: Dict = Body(default={}),
    admin: Dict = Depends(require_roles(["kyc_officer"])),
):
    existing = store.get_doc("providers", provider_id)
    if not existing:
        raise HTTPException(status_code=404, detail="Provider not found")
    prev_status = str(existing.get("kycStatus", existing.get("status", "pending"))).strip().lower()
    if prev_status in ("verified", "gstin_verified", "approved"):
        raise HTTPException(
            status_code=409,
            detail="Provider KYC is already approved and permanently locked.",
        )
    missing = missing_provider_kyc_fields(existing)
    if missing:
        raise HTTPException(
            status_code=400,
            detail=f"All provider details are required before rejecting KYC. Missing: {', '.join(missing)}.",
        )
    reason = str((payload or {}).get("reason", "")).strip()
    if not reason:
        raise HTTPException(status_code=400, detail="Rejection reason is required.")
    ts = now_iso()
    actor = str(admin.get("email") or admin.get("uid") or "admin")
    admin_uid = str(admin.get("uid") or actor)
    history = list(existing.get("kycHistory") or [])
    history.append(
        {
            "action": "rejected",
            "status": "rejected",
            "adminId": admin_uid,
            "adminEmail": actor,
            "reason": reason[:300],
            "timestamp": ts,
        }
    )
    updated = store.update_doc("providers", provider_id, {
        "kycStatus": "rejected",
        "kycRejectedReason": reason[:300],
        "kycRejectedAt": ts,
        "kycHistory": history,
        "status": "paused",
        "updatedAt": ts,
    })
    owner_uid = str(existing.get("ownerUid") or provider_id)
    if store.get_doc("users", owner_uid):
        store.update_doc("users", owner_uid, {"kycStatus": "rejected", "kycRejectedReason": reason[:300], "kycRejectedAt": ts, "updatedAt": ts})
    create_and_push_notification(
        recipient_uid=owner_uid,
        target_role="provider",
        category="product",
        title="Provider KYC Rejected",
        body=f"Reason: {reason[:200]}",
        target_route="/provider-business-details",
        ref_id=provider_id,
    )
    store.add_audit(
        f"{actor} rejected KYC for {updated['businessName']}: {reason[:160]}",
        admin_id=admin_uid,
        action="provider_kyc_reject",
        collection="providers",
        doc_id=provider_id,
        previous_status=prev_status,
        new_status="rejected",
    )
    return updated


@router.delete("/{provider_id}")
def delete_provider(provider_id: str, _admin: Dict = Depends(require_roles(["super_admin"]))):
    deleted = store.delete_doc("providers", provider_id)
    if not deleted:
        raise HTTPException(status_code=404, detail="Provider not found")
    store.add_audit(f"Deleted provider {provider_id}")
    return {"deleted": True, "id": provider_id}
