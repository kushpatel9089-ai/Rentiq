import csv
import io
from datetime import datetime, timedelta, timezone
from typing import Any, Dict, List, Optional, Tuple
from fastapi import APIRouter, Depends, HTTPException, Query
from fastapi.responses import StreamingResponse

from app.core.firebase import get_db
from app.core.security import require_roles, verify_admin_token
from app.models.schemas import FinancialRulesUpdate, TransactionActionRequest
from app.services.store import IST, filter_by_month, now_iso, paginate_items, store

router = APIRouter(prefix="/finance", tags=["Finance & Escrow"])

PENDING_PAYOUT_STATUSES = {"ready", "pending"}
LOCKED_PAYOUT_STATUSES = {"approved", "approved_processing", "processing", "completed", "released"}


def _resolve_payout_source(cols: Dict[str, List[Dict[str, Any]]]) -> Tuple[str, List[Dict[str, Any]]]:
    """Use payouts collection if present, else transactions of type provider_payout."""
    payouts = cols.get("payouts") or []
    if payouts:
        return "payouts", payouts
    txs = [t for t in (cols.get("transactions") or []) if t.get("type") == "provider_payout"]
    return "transactions", txs


def _verify_payout_eligibility(
    item: Dict[str, Any],
    bookings_by_id: Dict[str, Dict[str, Any]],
    bookings_by_code: Dict[str, Dict[str, Any]],
    payments_by_booking: Dict[str, Dict[str, Any]],
) -> Tuple[bool, str, str, str]:
    """Return (eligible, block_reason, booking_status, payment_status)."""
    status = str(item.get("status", "")).lower()
    if status in LOCKED_PAYOUT_STATUSES:
        return False, f"Already {status.replace('_', ' ')}", "", ""
    if status not in PENDING_PAYOUT_STATUSES:
        return False, f"Status '{status}' is not pending approval", "", ""

    bid = str(item.get("bookingId", "")).strip()
    ocode = str(item.get("orderCode", "")).strip()
    booking = bookings_by_id.get(bid) or bookings_by_code.get(ocode)
    booking_status = str(booking.get("stage", "")).lower() if booking else "unlinked"
    if booking and booking_status in ("cancelled", "refunded"):
        return False, f"Booking is {booking_status}", booking_status, ""

    payment = payments_by_booking.get(bid) if bid else None
    payment_status = str(payment.get("status", "")).lower() if payment else ("verified_via_booking" if booking else "not_found")
    if payment and payment_status in ("failed", "refunded", "cancelled"):
        return False, f"Payment status is {payment_status}", booking_status, payment_status

    return True, "", booking_status, payment_status


def _build_payout_lookups(cols: Dict[str, List[Dict[str, Any]]]):
    bookings_by_id = {str(b.get("id", "")).strip(): b for b in (cols.get("bookings") or []) if b.get("id")}
    bookings_by_code = {str(b.get("orderCode", "")).strip(): b for b in (cols.get("bookings") or []) if b.get("orderCode")}
    payments_by_booking: Dict[str, Dict[str, Any]] = {}
    for p in cols.get("payments") or []:
        bid = str(p.get("bookingId", "")).strip()
        if bid and bid not in payments_by_booking:
            payments_by_booking[bid] = p
    return bookings_by_id, bookings_by_code, payments_by_booking


def _approve_payout_doc(
    collection: str,
    doc_id: str,
    admin: Dict[str, Any],
    action_name: str,
    bookings_by_id: Dict[str, Dict[str, Any]],
    bookings_by_code: Dict[str, Dict[str, Any]],
    payments_by_booking: Dict[str, Dict[str, Any]],
    note: str = "",
) -> Tuple[Optional[Dict[str, Any]], str]:
    """Atomically transition a pending provider payout to approved_processing (never completed)."""
    actor = str(admin.get("email") or admin.get("uid") or "admin")
    admin_uid = str(admin.get("uid") or actor)
    ts = now_iso()

    def _compute_next(current: Dict[str, Any]) -> Tuple[Optional[Dict[str, Any]], str, str]:
        if collection == "transactions" and current.get("type") != "provider_payout":
            return None, "Not a provider payout transaction", ""
        eligible, block_reason, _, _ = _verify_payout_eligibility(
            current, bookings_by_id, bookings_by_code, payments_by_booking
        )
        if not eligible:
            return None, block_reason, ""
        prev_status = str(current.get("status", "pending"))
        history = list(current.get("payoutHistory") or [])
        history.append({
            "action": action_name,
            "previousStatus": prev_status,
            "newStatus": "approved_processing",
            "adminId": admin_uid,
            "adminEmail": actor,
            "note": note or "Approved for server-side bank/gateway settlement",
            "timestamp": ts,
        })
        updates = {
            "status": "approved_processing",
            "settlementStatus": "awaiting_gateway_settlement",
            "approvedBy": actor,
            "approvedByUid": admin_uid,
            "approvedAt": ts,
            "payoutHistory": history,
            "updatedAt": ts,
        }
        return updates, "", prev_status

    if store.is_demo:
        existing = store.get_doc(collection, doc_id)
        if not existing:
            return None, "Payout record not found"
        updates, err, prev_status = _compute_next(existing)
        if err or updates is None:
            return None, err
        updated = store.update_doc(collection, doc_id, updates)
    else:
        from google.cloud import firestore as fs_mod

        db = get_db()
        ref = db.collection(collection).document(doc_id)
        outcome: Dict[str, Any] = {"err": "", "prev": "", "doc": None}

        @fs_mod.transactional
        def _txn(transaction):
            snap = ref.get(transaction=transaction)
            if not snap.exists:
                outcome["err"] = "Payout record not found"
                return
            current = snap.to_dict() or {}
            current.setdefault("id", snap.id)
            updates, err, prev_status = _compute_next(current)
            if err or updates is None:
                outcome["err"] = err
                return
            transaction.update(ref, updates)
            outcome["prev"] = prev_status
            outcome["doc"] = {**current, **updates}

        _txn(db.transaction())
        if outcome["err"]:
            return None, outcome["err"]
        store.invalidate_cache(f"col:{collection}")
        store.invalidate_cache(f"doc:{collection}:{doc_id}")
        updated = outcome["doc"]
        prev_status = outcome["prev"]

    if updated:
        amt = int(updated.get("netAmount", updated.get("amount", 0)) or 0)
        ref_code = updated.get("refCode") or doc_id
        store.add_audit(
            f"{actor} approved payout {ref_code} (₹{amt:,}) for server-side settlement",
            admin_id=admin_uid,
            action=action_name,
            collection=collection,
            doc_id=doc_id,
            previous_status=prev_status,
            new_status="approved_processing",
            details={"amount": amt, "refCode": ref_code, "settlementStatus": "awaiting_gateway_settlement"},
        )
    return updated, ""


def _compute_next_batch_label(now_dt: Optional[datetime] = None) -> str:
    """Compute next upcoming 15th-of-month 10:00 AM IST disbursement schedule dynamically."""
    now_ist = (now_dt or datetime.now(timezone.utc)).astimezone(IST)
    target = datetime(now_ist.year, now_ist.month, 15, 10, 0, 0, tzinfo=IST)
    if now_ist >= target:
        year = now_ist.year + (1 if now_ist.month == 12 else 0)
        month = 1 if now_ist.month == 12 else now_ist.month + 1
        target = datetime(year, month, 15, 10, 0, 0, tzinfo=IST)
    days_left = max(0, (target.date() - now_ist.date()).days)
    suffix = "today" if days_left == 0 else (f"in 1 day" if days_left == 1 else f"in {days_left} days")
    return f"Next batch: {target.strftime('%d %b %Y, %I:%M %p')} IST ({suffix})"


def auto_release_due_deposits() -> Dict[str, Any]:
    """Release eligible user deposit holds 24h after booking return completion when enabled."""
    settings_doc = store.get_doc("settings", "global") or {}
    rules = settings_doc.get("financialRules") or {}
    if not bool(rules.get("autoReleaseDeposit24h", True)):
        return {"enabled": False, "released": 0}

    cutoff = datetime.now(timezone.utc) - timedelta(hours=24)
    bookings_by_code = {
        str(b.get("orderCode") or "").strip(): b
        for b in store.list_collection("bookings")
        if b.get("orderCode")
    }
    released = 0
    now = now_iso()
    for tx in store.list_collection("transactions"):
        if tx.get("type") != "user_refund" or str(tx.get("status", "")).lower() not in ("held", "pending", "approved"):
            continue
        order_ref = str(tx.get("orderCode") or "").replace("Order ", "").strip()
        booking = bookings_by_code.get(order_ref)
        if not booking or str(booking.get("stage", "")).lower() not in ("completed", "returned"):
            continue
        done_raw = str(booking.get("returnedAt") or booking.get("completedAt") or booking.get("updatedAt") or "")
        if not done_raw or "T" not in done_raw:
            continue
        try:
            done_dt = datetime.fromisoformat(done_raw.replace("Z", "+00:00"))
            if done_dt.tzinfo is None:
                done_dt = done_dt.replace(tzinfo=timezone.utc)
        except ValueError:
            continue
        if done_dt <= cutoff:
            store.update_doc("transactions", str(tx["id"]), {"status": "released", "autoReleasedAt": now, "updatedAt": now})
            store.add_audit(
                f"Auto-released deposit {tx.get('refCode', tx['id'])} after 24h post-return",
                admin_id="system_auto_release",
                action="deposit_auto_release",
                collection="transactions",
                doc_id=str(tx["id"]),
                previous_status=str(tx.get("status", "")),
                new_status="released",
            )
            released += 1
    return {"enabled": True, "released": released}


@router.get("/summary")
def get_finance_summary(
    month: str = Query(default="all"),
    _admin: Dict = Depends(verify_admin_token),
):
    settings_doc = store.get_doc("settings", "global") or {}
    rules = settings_doc.get("financialRules", {})
    commission_rate = int(rules.get("defaultCommission", 12))

    cols = store.list_collections_parallel(["transactions", "bookings", "payouts"])
    txs = filter_by_month(cols["transactions"], month)
    bookings = filter_by_month(cols["bookings"], month)
    payouts = filter_by_month(cols["payouts"], month)

    escrow_held = sum(
        int(b.get("escrowAmount", 0) or 0)
        for b in bookings
        if str(b.get("stage", "")).lower() not in ("completed", "cancelled", "returned")
    )
    gross_booking_total = sum(int(b.get("totalAmount", 0) or 0) for b in bookings)
    commission_earned = int(gross_booking_total * (commission_rate / 100.0))

    _, payout_source = _resolve_payout_source({"payouts": payouts, "transactions": txs})
    pending_items = [t for t in payout_source if str(t.get("status", "")).lower() in PENDING_PAYOUT_STATUSES]
    pending_payouts = sum(int(t.get("netAmount", t.get("amount", 0)) or 0) for t in pending_items)
    ready_to_release = len(pending_items)
    refunds_queue = sum(
        int(t.get("netAmount", 0) or 0)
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
            "activeHolds": sum(1 for b in bookings if str(b.get("stage", "")).lower() not in ("completed", "cancelled", "returned")),
            "pendingPayouts": pending_payouts,
            "readyToRelease": ready_to_release,
            "refundsQueue": refunds_queue,
            "awaitingRefunds": awaiting_refunds,
        },
        "rules": rules,
        "nextBatch": _compute_next_batch_label(),
    }


@router.get("/pending-batch")
def get_pending_payout_batch(_admin: Dict = Depends(verify_admin_token)):
    """Return pending provider payouts with payment verification checks and history."""
    settings_doc = store.get_doc("settings", "global") or {}
    instant_threshold = int((settings_doc.get("financialRules") or {}).get("instantPayoutThreshold", 50000) or 0)
    cols = store.list_collections_parallel(["payouts", "transactions", "bookings", "payments"])
    source_col, source_items = _resolve_payout_source(cols)
    bookings_by_id, bookings_by_code, payments_by_booking = _build_payout_lookups(cols)

    batch_items = []
    eligible_total = 0
    for item in source_items:
        st = str(item.get("status", "")).lower()
        if st not in (PENDING_PAYOUT_STATUSES | {"approved_processing"}):
            continue
        eligible, block_reason, booking_status, payment_status = _verify_payout_eligibility(
            item, bookings_by_id, bookings_by_code, payments_by_booking
        )
        amt = int(item.get("netAmount", item.get("amount", 0)) or 0)
        if eligible:
            eligible_total += amt
        batch_items.append({
            "id": item.get("id"),
            "collection": source_col,
            "refCode": item.get("refCode") or item.get("id"),
            "recipientName": item.get("recipientName") or item.get("providerName") or "Provider",
            "orderCode": item.get("orderCode") or item.get("bookingId") or "—",
            "amount": amt,
            "status": item.get("status", "pending"),
            "settlementStatus": item.get("settlementStatus", ""),
            "bookingStatus": booking_status,
            "paymentStatus": payment_status,
            "eligible": eligible,
            "eligibleForInstantPayout": bool(eligible and amt <= instant_threshold),
            "blockReason": block_reason,
            "approvedBy": item.get("approvedBy", ""),
            "approvedAt": item.get("approvedAt", ""),
            "payoutHistory": item.get("payoutHistory", []),
        })

    return {
        "sourceCollection": source_col,
        "items": batch_items,
        "eligibleCount": sum(1 for x in batch_items if x["eligible"]),
        "eligibleTotal": eligible_total,
        "gatewayConfigured": False,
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

    if status == "pending":
        items = [t for t in items if str(t.get("status", "")).lower() in ("pending", "ready")]
    elif status != "all":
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


@router.post("/payouts/{payout_id}/approve")
def approve_single_payout(
    payout_id: str,
    admin: Dict = Depends(require_roles(["finance_ops"])),
):
    """Idempotently approve a single provider payout after verifying linked payment/booking."""
    cols = store.list_collections_parallel(["payouts", "transactions", "bookings", "payments"])
    source_col = "payouts" if any(p.get("id") == payout_id for p in cols["payouts"]) else "transactions"
    bookings_by_id, bookings_by_code, payments_by_booking = _build_payout_lookups(cols)

    updated, err = _approve_payout_doc(
        source_col,
        payout_id,
        admin,
        "payout_approve",
        bookings_by_id,
        bookings_by_code,
        payments_by_booking,
    )
    if err:
        code = 404 if "not found" in err.lower() else 409
        raise HTTPException(status_code=code, detail=err)
    return updated


@router.post("/transactions/{tx_id}/action")
def transaction_action(
    tx_id: str,
    payload: TransactionActionRequest,
    admin: Dict = Depends(require_roles(["finance_ops"])),
):
    tx = store.get_doc("transactions", tx_id)
    if not tx:
        raise HTTPException(status_code=404, detail="Transaction not found")
    actor = str(admin.get("email") or admin.get("uid") or "admin")
    admin_uid = str(admin.get("uid") or actor)
    prev_status = str(tx.get("status", ""))

    if tx.get("type") == "provider_payout" and payload.action == "release":
        # Never mark provider payout completed simply on admin click; run verified approval flow.
        cols = store.list_collections_parallel(["bookings", "payments"])
        bookings_by_id, bookings_by_code, payments_by_booking = _build_payout_lookups(cols)
        updated, err = _approve_payout_doc(
            "transactions",
            tx_id,
            admin,
            "payout_approve",
            bookings_by_id,
            bookings_by_code,
            payments_by_booking,
            note=payload.note or "",
        )
        if err:
            raise HTTPException(status_code=409, detail=err)
        return updated

    status_map = {
        "release": "released",
        "hold": "held",
        "refund": "released",
        "inspect": "under_review",
    }
    new_status = status_map[payload.action]
    updated = store.update_doc("transactions", tx_id, {"status": new_status, "updatedAt": now_iso()})
    store.add_audit(
        f"{actor} updated escrow ₹{int(tx.get('netAmount', 0) or 0):,} {payload.action} ({tx.get('refCode', tx_id)})",
        admin_id=admin_uid,
        action=f"tx_{payload.action}",
        collection="transactions",
        doc_id=tx_id,
        previous_status=prev_status,
        new_status=new_status,
    )
    return updated


@router.post("/batch-payout")
def process_batch_payouts(admin: Dict = Depends(require_roles(["finance_ops"]))):
    """Approve eligible pending provider payouts atomically without prematurely marking them paid."""
    cols = store.list_collections_parallel(["payouts", "transactions", "bookings", "payments"])
    source_col, source_items = _resolve_payout_source(cols)
    bookings_by_id, bookings_by_code, payments_by_booking = _build_payout_lookups(cols)

    approved = 0
    skipped = 0
    total_amount = 0
    for item in source_items:
        st = str(item.get("status", "")).lower()
        if st not in PENDING_PAYOUT_STATUSES:
            continue
        updated, err = _approve_payout_doc(
            source_col,
            str(item["id"]),
            admin,
            "payout_batch_approve",
            bookings_by_id,
            bookings_by_code,
            payments_by_booking,
        )
        if updated and not err:
            approved += 1
            total_amount += int(updated.get("netAmount", updated.get("amount", 0)) or 0)
        else:
            skipped += 1

    actor = str(admin.get("email") or admin.get("uid") or "admin")
    store.add_audit(
        f"{actor} submitted payout batch: {approved} approved for processing, {skipped} skipped (₹{total_amount:,})",
        admin_id=str(admin.get("uid") or actor),
        action="payout_batch_submit",
        collection=source_col,
        new_status="approved_processing",
        details={"approved": approved, "skipped": skipped, "totalAmount": total_amount},
    )
    return {
        "approved": approved,
        "released": 0,
        "skipped": skipped,
        "totalAmount": total_amount,
        "settlementStatus": "awaiting_gateway_settlement",
    }


@router.patch("/rules")
def update_financial_rules(payload: FinancialRulesUpdate, admin: Dict = Depends(require_roles(["finance_ops"]))):
    settings_doc = store.get_doc("settings", "global") or {}
    prev_rules = dict(settings_doc.get("financialRules", {}))
    rules = dict(prev_rules)
    changed = {k: v for k, v in payload.model_dump().items() if v is not None}
    rules.update(changed)
    store.set_doc("settings", "global", {"financialRules": rules}, merge=True)
    store.sync_public_config()
    actor = str(admin.get("email") or admin.get("uid") or "admin")
    store.add_audit(
        f"{actor} updated Global Pricing & Commission Rules",
        admin_id=str(admin.get("uid") or actor),
        action="financial_rules_update",
        collection="settings",
        doc_id="global",
        details={"previous": prev_rules, "updated": rules},
    )
    return {"rules": rules, "nextBatch": _compute_next_batch_label()}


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
