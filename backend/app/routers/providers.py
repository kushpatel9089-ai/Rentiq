from typing import Dict
from fastapi import APIRouter, Depends, HTTPException, Query

from app.core.security import require_roles, verify_admin_token
from app.models.schemas import ProviderControlsUpdate, ProviderCreate
from app.services.store import paginate_items, store

router = APIRouter(prefix="/providers", tags=["Providers"])


@router.get("")
def list_providers(
    tab: str = Query(default="all"),
    search: str = Query(default=""),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=10, ge=1, le=50),
    _admin: Dict = Depends(verify_admin_token),
):
    all_providers = store.list_collection("providers")
    items = list(all_providers)
    if tab == "kyc_queue":
        items = [p for p in items if p.get("kycStatus") in ("kyc_pending", "under_review") or p.get("status") == "pending"]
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
            "pendingApproval": sum(1 for p in all_providers if p.get("kycStatus") in ("kyc_pending", "under_review") or p.get("status") == "pending"),
            "avgCommissionLabel": f"{avg_comm}% avg rate",
            "frozenPayouts": sum(1 for p in all_providers if p.get("status") == "frozen" or not p.get("controls", {}).get("payoutsEnabled", True)),
        },
    }


@router.post("")
def onboard_provider(payload: ProviderCreate, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    provider = store.create_doc("providers", {
        **payload.model_dump(),
        "kycStatus": "kyc_pending",
        "listingsCount": 0,
        "rating": None,
        "status": "pending",
        "docs": {"gstinCert": True, "panCard": False, "bankProof": False},
        "controls": {"storefrontLive": False, "autoApproveListings": False, "featuredPartner": False, "payoutsEnabled": False},
    })
    store.add_audit(f"Onboarded provider {provider['businessName']}")
    return provider


@router.patch("/{provider_id}/controls")
def update_provider_controls(
    provider_id: str,
    payload: ProviderControlsUpdate,
    _admin: Dict = Depends(require_roles(["kyc_officer", "finance_ops"])),
):
    updates = {k: v for k, v in payload.model_dump().items() if v is not None}
    updated = store.update_doc("providers", provider_id, updates)
    if not updated:
        raise HTTPException(status_code=404, detail="Provider not found")
    store.add_audit(f"Updated controls for {updated['businessName']}")
    return updated


@router.post("/{provider_id}/kyc-approve")
def approve_provider_kyc(provider_id: str, _admin: Dict = Depends(require_roles(["kyc_officer"]))):
    updated = store.update_doc("providers", provider_id, {
        "kycStatus": "gstin_verified",
        "status": "live",
        "docs": {"gstinCert": True, "panCard": True, "bankProof": True},
        "controls": {"storefrontLive": True, "autoApproveListings": True, "featuredPartner": False, "payoutsEnabled": True},
    })
    if not updated:
        raise HTTPException(status_code=404, detail="Provider not found")
    store.add_audit(f"Admin approved {updated['businessName']} GSTIN")
    return updated
