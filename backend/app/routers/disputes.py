from typing import Dict
from fastapi import APIRouter, Depends, HTTPException, Query

from app.core.security import require_roles, verify_admin_token
from app.models.schemas import DisputeResolveRequest
from app.services.store import store

router = APIRouter(prefix="/disputes", tags=["Disputes & Claims"])


@router.get("")
def list_disputes(
    status: str = Query(default="all"),
    search: str = Query(default=""),
    _admin: Dict = Depends(verify_admin_token),
):
    items = store.list_collection("disputes")
    if status != "all":
        items = [d for d in items if d.get("status") == status]
    if search:
        q = search.lower()
        items = [
            d for d in items
            if q in d.get("id", "").lower()
            or q in d.get("orderCode", "").lower()
            or q in d.get("userName", "").lower()
            or q in d.get("providerName", "").lower()
        ]
    return {"items": items}


@router.patch("/{dispute_id}/resolve")
def resolve_dispute(
    dispute_id: str,
    payload: DisputeResolveRequest,
    _admin: Dict = Depends(require_roles(["support_lead", "finance_ops"])),
):
    updated = store.update_doc("disputes", dispute_id, payload.model_dump())
    if not updated:
        raise HTTPException(status_code=404, detail="Dispute not found")
    store.add_audit(f"Dispute {dispute_id} marked {payload.status}")
    return updated
