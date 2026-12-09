import csv
import io
from typing import Dict
from fastapi import APIRouter, Depends, HTTPException, Query
from fastapi.responses import StreamingResponse

from app.core.security import require_roles, verify_admin_token
from app.models.schemas import FinancialRulesUpdate, TransactionActionRequest
from app.services.store import store

router = APIRouter(prefix="/finance", tags=["Finance & Escrow"])


@router.get("/summary")
def get_finance_summary(_admin: Dict = Depends(verify_admin_token)):
    settings_doc = store.get_doc("settings", "global") or {}
    return {
        "kpis": {
            "commissionEarned": 684200,
            "commissionGrowth": "+19.2% this month",
            "escrowHeld": 1485000,
            "activeHolds": 297,
            "pendingPayouts": 324600,
            "readyToRelease": 18,
            "refundsQueue": 45000,
            "awaitingRefunds": 9,
        },
        "rules": settings_doc.get("financialRules", {}),
        "nextBatch": "Scheduled 15 Dec 2026, 10:00 AM",
    }


@router.get("/transactions")
def list_transactions(
    tab: str = Query(default="provider_payouts"),
    status: str = Query(default="all"),
    search: str = Query(default=""),
    _admin: Dict = Depends(verify_admin_token),
):
    items = store.list_collection("transactions")
    if tab == "provider_payouts":
        items = [t for t in items if t.get("type") == "provider_payout"]
    elif tab == "user_refunds":
        items = [t for t in items if t.get("type") == "user_refund"]

    if status != "all":
        items = [t for t in items if t.get("status") == status]

    if search:
        q = search.lower()
        items = [
            t for t in items
            if q in t.get("refCode", "").lower()
            or q in t.get("recipientName", "").lower()
            or q in t.get("orderCode", "").lower()
        ]
    return {"items": items}


@router.post("/transactions/{tx_id}/action")
def transaction_action(
    tx_id: str,
    payload: TransactionActionRequest,
    _admin: Dict = Depends(require_roles(["finance_ops"])),
):
    tx = store.get_doc("transactions", tx_id)
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")
    status_map = {
        "release": "released",
        "hold": "held",
        "refund": "released",
        "inspect": "under_review",
    }
    updated = store.update_doc("transactions", tx_id, {"status": status_map[payload.action]})
    store.add_audit(f"Escrow ₹{tx['netAmount']:,} {payload.action} ({tx['refCode']})")
    return updated


@router.post("/batch-payout")
def process_batch_payouts(_admin: Dict = Depends(require_roles(["finance_ops"]))):
    items = store.list_collection("transactions")
    released = 0
    for t in items:
        if t.get("status") == "ready":
            store.update_doc("transactions", t["id"], {"status": "released"})
            released += 1
    store.add_audit(f"Processed batch payout for {released} ready items")
    return {"released": released}


@router.patch("/rules")
def update_financial_rules(payload: FinancialRulesUpdate, _admin: Dict = Depends(require_roles(["finance_ops"]))):
    settings_doc = store.get_doc("settings", "global") or {}
    rules = dict(settings_doc.get("financialRules", {}))
    rules.update({k: v for k, v in payload.model_dump().items() if v is not None})
    store.update_doc("settings", "global", {"financialRules": rules})
    store.add_audit("Updated Global Pricing & Commission Rules")
    return {"rules": rules}


@router.get("/gst-report")
def download_gst_report(_admin: Dict = Depends(verify_admin_token)):
    items = store.list_collection("transactions")
    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(["Reference", "Recipient", "Role", "Order", "Net Amount (INR)", "Status"])
    for t in items:
        writer.writerow([t.get("refCode"), t.get("recipientName"), t.get("recipientRole"), t.get("orderCode"), t.get("netAmount"), t.get("status")])
    buf.seek(0)
    return StreamingResponse(
        iter([buf.getvalue()]),
        media_type="text/csv",
        headers={"Content-Disposition": "attachment; filename=rentlux_gst_report_dec_2026.csv"},
    )
