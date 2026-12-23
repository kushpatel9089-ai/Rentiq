import csv
import io
from typing import Dict
from fastapi import APIRouter, Depends, HTTPException, Query
from fastapi.responses import StreamingResponse

from app.core.security import require_roles, verify_admin_token
from app.models.schemas import FinancialRulesUpdate, TransactionActionRequest
from app.services.store import filter_by_month, paginate_items, store

router = APIRouter(prefix="/finance", tags=["Finance & Escrow"])


@router.get("/summary")
def get_finance_summary(
    month: str = Query(default="all"),
    _admin: Dict = Depends(verify_admin_token),
):
    settings_doc = store.get_doc("settings", "global") or {}
    rules = settings_doc.get("financialRules", {})
    commission_rate = int(rules.get("defaultCommission", 12))

    cols = store.list_collections_parallel(["transactions", "bookings"])
    txs = filter_by_month(cols["transactions"], month)
    bookings = filter_by_month(cols["bookings"], month)

    escrow_held = sum(int(b.get("escrowAmount", 0)) for b in bookings)
    gross_booking_total = sum(int(b.get("totalAmount", 0)) for b in bookings)
    commission_earned = int(gross_booking_total * (commission_rate / 100.0))

    pending_payouts = sum(
        int(t.get("netAmount", 0))
        for t in txs
        if t.get("type") == "provider_payout" and t.get("status") in ("ready", "under_review")
    )
    ready_to_release = sum(
        1 for t in txs if t.get("type") == "provider_payout" and t.get("status") == "ready"
    )
    refunds_queue = sum(
        int(t.get("netAmount", 0))
        for t in txs
        if t.get("type") == "user_refund" and t.get("status") != "released"
    )
    awaiting_refunds = sum(
        1 for t in txs if t.get("type") == "user_refund" and t.get("status") != "released"
    )

    return {
        "kpis": {
            "commissionEarned": commission_earned,
            "commissionGrowth": f"{commission_rate}% system fee" if month == "all" else f"Period: {month}",
            "escrowHeld": escrow_held,
            "activeHolds": len(bookings),
            "pendingPayouts": pending_payouts,
            "readyToRelease": ready_to_release,
            "refundsQueue": refunds_queue,
            "awaitingRefunds": awaiting_refunds,
        },
        "rules": rules,
        "nextBatch": settings_doc.get("nextBatchSchedule", "Auto-scheduled 15th of month, 10:00 AM IST"),
    }


@router.get("/transactions")
def list_transactions(
    tab: str = Query(default="provider_payouts"),
    status: str = Query(default="all"),
    search: str = Query(default=""),
    month: str = Query(default="all"),
    page: int = Query(default=1, ge=1),
    limit: int = Query(default=10, ge=1, le=50),
    _admin: Dict = Depends(verify_admin_token),
):
    items = filter_by_month(store.list_collection("transactions"), month)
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
    return paginate_items(items, page=page, limit=limit)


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
    store.sync_public_config()
    store.add_audit("Updated Global Pricing & Commission Rules")
    return {"rules": rules}


def _csv_safe(val):
    s = "" if val is None else str(val)
    if s and s[0] in ("=", "+", "-", "@", "\t", "\r"):
        return f"'{s}"
    return s


@router.get("/gst-report")
def download_gst_report(
    month: str = Query(default="all"),
    _admin: Dict = Depends(verify_admin_token),
):
    items = filter_by_month(store.list_collection("transactions"), month)
    buf = io.StringIO()
    writer = csv.writer(buf)
    writer.writerow(["Reference", "Recipient", "Role", "Order", "Net Amount (INR)", "Status", "Created At"])
    for t in items:
        writer.writerow([
            _csv_safe(t.get("refCode")), _csv_safe(t.get("recipientName")), _csv_safe(t.get("recipientRole")),
            _csv_safe(t.get("orderCode")), _csv_safe(t.get("netAmount")), _csv_safe(t.get("status")), _csv_safe(t.get("createdAt", "")),
        ])
    buf.seek(0)
    return StreamingResponse(
        iter([buf.getvalue()]),
        media_type="text/csv",
        headers={"Content-Disposition": f"attachment; filename=rentiq_gst_report_{month}.csv"},
    )
