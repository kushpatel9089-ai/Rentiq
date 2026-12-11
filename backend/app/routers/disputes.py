from typing import Dict
from fastapi import APIRouter, Depends, HTTPException, Query

from app.core.security import require_roles, verify_admin_token
from app.models.schemas import DisputeResolveRequest
from app.services.store import paginate_items, store

router = APIRouter(prefix="/disputes", tags=["Disputes & Claims"])


@router.get("")
def list_disputes(
    status: str = Query(default="all"),
    search: str = Query(default=""),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=10, ge=1, le=50),
    _admin: Dict = Depends(verify_admin_token),
):
    all_disputes = store.list_collection("disputes")
    items = list(all_disputes)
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
    paged = paginate_items(items, page=page, limit=limit)
    return {
        **paged,
        "kpis": {
            "openCount": sum(1 for d in all_disputes if d.get("status") == "open"),
            "investigatingCount": sum(1 for d in all_disputes if d.get("status") == "investigating"),
            "resolvedCount": sum(1 for d in all_disputes if d.get("status") == "resolved"),
            "escrowProtected": sum(int(d.get("escrowHeld", 0)) for d in all_disputes if d.get("status") != "resolved"),
        },
    }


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
