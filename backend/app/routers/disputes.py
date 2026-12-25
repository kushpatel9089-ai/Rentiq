from typing import Dict
from fastapi import APIRouter, Depends, HTTPException, Query

from app.core.security import require_roles, verify_admin_token
from app.models.schemas import DisputeResolveRequest
from app.services.store import now_iso, paginate_items, store

router = APIRouter(prefix="/disputes", tags=["Disputes & Claims"])


@router.get("")
def list_disputes(
    status: str = Query(default="all"),
    search: str = Query(default=""),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=10, ge=1, le=50),
    _admin: Dict = Depends(verify_admin_token),
):
    cols = store.list_collections_parallel(["disputes", "transactions"])
    all_disputes = cols["disputes"]
    txs = cols["transactions"]
    tx_by_booking = {}
    tx_by_order = {}
    for t in txs:
        bid = str(t.get("bookingId", "")).strip()
        ocode = str(t.get("orderCode", "")).strip()
        if bid and bid not in tx_by_booking:
            tx_by_booking[bid] = t
        if ocode and ocode not in tx_by_order:
            tx_by_order[ocode] = t

    items = list(all_disputes)
    if status == "unresolved":
        items = [d for d in items if d.get("status") != "resolved"]
    elif status != "all":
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
    enriched = []
    for d in items:
        tx = tx_by_booking.get(str(d.get("bookingId", "")).strip()) or tx_by_order.get(str(d.get("orderCode", "")).strip())
        row = dict(d)
        if tx:
            row["relatedTransaction"] = {
                "id": tx.get("id"),
                "refCode": tx.get("refCode", tx.get("id")),
                "netAmount": tx.get("netAmount", tx.get("amount", 0)),
                "status": tx.get("status", "unknown"),
                "type": tx.get("type", ""),
            }
        enriched.append(row)

    paged = paginate_items(enriched, page=page, limit=limit)
    return {
        **paged,
        "kpis": {
            "openCount": sum(1 for d in all_disputes if d.get("status") == "open"),
            "investigatingCount": sum(1 for d in all_disputes if d.get("status") == "investigating"),
            "resolvedCount": sum(1 for d in all_disputes if d.get("status") == "resolved"),
            "unresolvedCount": sum(1 for d in all_disputes if d.get("status") != "resolved"),
            "escrowProtected": sum(int(d.get("escrowHeld", 0)) for d in all_disputes if d.get("status") != "resolved"),
        },
    }


@router.patch("/{dispute_id}/resolve")
def resolve_dispute(
    dispute_id: str,
    payload: DisputeResolveRequest,
    admin: Dict = Depends(require_roles(["support_lead", "finance_ops"])),
):
    existing = store.get_doc("disputes", dispute_id)
    if not existing:
        raise HTTPException(status_code=404, detail="Dispute not found")
    prev_status = str(existing.get("status", "open"))
    ts = now_iso()
    actor = str(admin.get("email") or admin.get("uid") or "admin")
    updates = {
        **payload.model_dump(),
        "updatedAt": ts,
        "updatedBy": actor,
    }
    if payload.status == "resolved":
        updates["resolvedAt"] = ts
        updates["resolvedBy"] = actor
    updated = store.update_doc("disputes", dispute_id, updates)
    store.add_audit(
        f"{actor} updated dispute {dispute_id} from {prev_status} to {payload.status}",
        admin_id=str(admin.get("uid") or actor),
        action="dispute_resolve" if payload.status == "resolved" else "dispute_update",
        collection="disputes",
        doc_id=dispute_id,
        previous_status=prev_status,
        new_status=payload.status,
    )
    return updated
