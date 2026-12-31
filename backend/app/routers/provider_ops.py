import re
import secrets
from concurrent.futures import ThreadPoolExecutor
from typing import Dict

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query
from firebase_admin import firestore as fb_firestore

from app.core.config import get_settings
from app.core.firebase import get_db
from app.core.security import require_roles, verify_user_token
from app.models.schemas import (
    AdminWithdrawalUpdate,
    ProviderProductCreateRequest,
    ProviderProductUpdateRequest,
    ProviderProfileMeUpdate,
    WithdrawalCreateRequest,
)
from app.services.notifications_service import create_and_push_notification
from app.services.pricing_service import build_search_keywords
from app.services.store import now_iso, store

IFSC_PATTERN = re.compile(r"^[A-Z]{4}0[A-Z0-9]{6}$")


def mask_account_number(account_number: str) -> str:
    digits = re.sub(r"\D", "", account_number or "")
    if not digits:
        return ""
    if len(digits) <= 4:
        return digits
    return ("X" * (len(digits) - 4)) + digits[-4:]

router = APIRouter(tags=["Provider Operations & Withdrawals"])


@router.post("/provider/products")
def create_provider_product(payload: ProviderProductCreateRequest, user: Dict = Depends(verify_user_token)):
    """Create a product listing as authenticated provider (starts pending_review unless auto-approve)."""
    uid = user["uid"]
    provider = store.get_doc("providers", uid)
    if not provider:
        raise HTTPException(status_code=403, detail="Only registered providers can add listings.")

    settings_doc = store.get_doc("settings", "global") or {}
    auto_approve = bool(settings_doc.get("platformControls", {}).get("providerAutoApprove", False))
    provider_auto = bool((provider.get("controls") or {}).get("autoApproveListings", False))

    status_val = "draft" if payload.isDraft else ("live" if (auto_approve or provider_auto) else "pending_review")
    now = now_iso()
    sku = f"RTQ-{secrets.token_hex(3).upper()}"
    keywords = build_search_keywords(payload.title, payload.categoryName, provider.get("businessName", ""))

    product = store.create_doc(
        "products",
        {
            "title": payload.title,
            "shortName": payload.title.split("(")[0].strip()[:24],
            "sku": sku,
            "providerId": uid,
            "providerName": provider.get("businessName", "Provider"),
            "ownerLocation": provider.get("pickupZone", "India"),
            "categoryId": payload.categoryId,
            "categoryName": payload.categoryName,
            "customCategory": payload.customCategory,
            "description": payload.description,
            "specifications": payload.specifications,
            "tags": [
                t
                for t in [
                    payload.customCategory or payload.categoryName,
                    provider.get("businessName", ""),
                ]
                if t
            ],
            "searchKeywords": keywords,
            "pricePerDay": payload.pricePerDay,
            "pricePerWeek": payload.pricePerWeek if payload.pricePerWeek is not None else min(999999, payload.pricePerDay * 6),
            "pricePerMonth": payload.pricePerMonth if payload.pricePerMonth is not None else min(999999, payload.pricePerDay * 22),
            "depositAmount": payload.depositAmount,
            "stock": max(0, int(payload.quantity if payload.quantity is not None else payload.stock)),
            "quantity": max(0, int(payload.quantity if payload.quantity is not None else payload.stock)),
            "available": not payload.isDraft and max(0, int(payload.quantity if payload.quantity is not None else payload.stock)) > 0,
            "instantBooking": payload.instantBooking,
            "images": payload.images,
            "imageUrl": payload.images[0] if payload.images else "",
            "blockedDates": [],
            "bookedDates": [],
            "status": status_val,
            "featured": False,
            "rating": 5.0,
            "reviewCount": 0,
            "bookingCount": 0,
            "createdAt": now,
            "updatedAt": now,
        },
    )
    store.update_doc("providers", uid, {"listingsCount": int(provider.get("listingsCount", 0)) + 1})
    store.add_audit(f"Provider {provider.get('businessName')} submitted listing '{payload.title}' ({status_val})")
    return product


@router.patch("/provider/products/{product_id}")
def update_provider_product(
    product_id: str,
    payload: ProviderProductUpdateRequest,
    user: Dict = Depends(verify_user_token),
):
    product = store.get_doc("products", product_id)
    if not product:
        raise HTTPException(status_code=404, detail="Product not found")
    if product.get("providerId") != user["uid"]:
        raise HTTPException(status_code=403, detail="You can only edit your own listings.")

    updates = {k: v for k, v in payload.model_dump().items() if v is not None}
    if "quantity" in updates and "stock" not in updates:
        updates["stock"] = max(0, int(updates["quantity"]))
    elif "stock" in updates:
        updates["quantity"] = max(0, int(updates["stock"]))
    if "title" in updates or "categoryName" in updates:
        updates["searchKeywords"] = build_search_keywords(
            updates.get("title", product.get("title", "")),
            updates.get("categoryName", product.get("categoryName", "")),
            product.get("providerName", ""),
        )
    if "images" in updates and updates["images"]:
        updates["imageUrl"] = updates["images"][0]
    if "available" in updates and product.get("status") not in ("pending_review", "rejected", "taken_down", "flagged"):
        updates["status"] = "live" if updates["available"] else "draft"

    updates["updatedAt"] = now_iso()

    updated = store.update_doc("products", product_id, updates)
    return updated


@router.get("/providers/me/bank-account")
def get_my_bank_account(user: Dict = Depends(verify_user_token)):
    """Return ONLY masked bank account summary for the authenticated provider."""
    uid = user["uid"]
    provider = store.get_doc("providers", uid)
    if not provider:
        raise HTTPException(status_code=404, detail="Provider profile not found")
    bank = provider.get("bankAccount") or {}
    last4 = str(bank.get("accountLast4") or "").strip()
    masked = str(bank.get("accountNumberMasked") or "").strip()
    if not masked and last4:
        masked = f"XXXXXX{last4}"
    return {
        "bankName": str(bank.get("bankName") or ""),
        "holderName": str(bank.get("holderName") or ""),
        "accountLast4": last4,
        "accountNumberMasked": masked,
        "ifscCode": str(bank.get("ifscCode") or ""),
        "upiId": str(bank.get("upiId") or ""),
        "hasBankAccount": bool(
            bank.get("bankName") and bank.get("holderName") and last4 and bank.get("ifscCode")
        ),
    }


@router.patch("/providers/me")
def update_my_provider_profile(payload: ProviderProfileMeUpdate, user: Dict = Depends(verify_user_token)):
    uid = user["uid"]
    provider = store.get_doc("providers", uid)
    if not provider:
        raise HTTPException(status_code=404, detail="Provider profile not found")

    updates = {k: v for k, v in payload.model_dump().items() if v is not None}
    # Email is immutable after account creation.
    updates.pop("email", None)
    now = now_iso()

    if "bankAccount" in updates:
        incoming_bank = dict(updates["bankAccount"] or {})
        existing_bank = dict(provider.get("bankAccount") or {})
        raw_acc = str(incoming_bank.pop("accountNumber", "") or "").strip()
        digits = re.sub(r"\D", "", raw_acc)
        ifsc = str(incoming_bank.get("ifscCode") or existing_bank.get("ifscCode") or "").strip().upper()
        bank_name = str(incoming_bank.get("bankName") or existing_bank.get("bankName") or "").strip()
        holder_name = str(incoming_bank.get("holderName") or existing_bank.get("holderName") or "").strip()
        upi_id = str(incoming_bank.get("upiId") if "upiId" in incoming_bank else existing_bank.get("upiId") or "").strip()

        if ifsc and not IFSC_PATTERN.match(ifsc):
            raise HTTPException(
                status_code=400,
                detail="Invalid IFSC code. Expected 11 characters like SBIN0001234.",
            )

        last4 = str(incoming_bank.get("accountLast4") or existing_bank.get("accountLast4") or "").strip()
        masked = str(existing_bank.get("accountNumberMasked") or "").strip()

        if raw_acc:
            if len(digits) < 9 or len(digits) > 18:
                raise HTTPException(
                    status_code=400,
                    detail="Account number must be between 9 and 18 digits.",
                )
            last4 = digits[-4:]
            masked = mask_account_number(digits)
            # Store account number ONLY in private owner/admin subcollection (never public doc).
            if not get_settings().demo_mode:
                get_db().collection("providers").document(uid).collection("private").document("bank").set(
                    {
                        "accountNumber": digits,
                        "accountLast4": last4,
                        "accountNumberMasked": masked,
                        "bankName": bank_name,
                        "holderName": holder_name,
                        "ifscCode": ifsc,
                        "upiId": upi_id,
                        "updatedAt": now,
                    }
                )
        elif last4 and not masked:
            masked = f"XXXXXX{last4}"

        # Public provider doc stores ONLY non-sensitive masked summary.
        updates["bankAccount"] = {
            "bankName": bank_name,
            "holderName": holder_name,
            "accountLast4": last4,
            "accountNumberMasked": masked,
            "ifscCode": ifsc,
            "upiId": upi_id,
            "hasBankAccount": bool(bank_name and holder_name and last4 and ifsc),
            "updatedAt": now,
        }

    if "gstin" in updates:
        incoming_gstin = str(updates.get("gstin") or "").strip().upper()
        existing_gstin = str(provider.get("gstin") or "").strip().upper()
        cur_kyc = str(provider.get("kycStatus") or "not_uploaded").strip().lower()
        updates["gstin"] = incoming_gstin

        if cur_kyc in ("verified", "gstin_verified", "approved"):
            if incoming_gstin != existing_gstin:
                raise HTTPException(
                    status_code=403,
                    detail="Your KYC is already approved and permanently locked. Contact support for changes.",
                )
            updates.pop("gstin", None)
        elif cur_kyc in ("pending", "kyc_pending", "under_review"):
            if incoming_gstin != existing_gstin:
                raise HTTPException(
                    status_code=409,
                    detail="Your KYC verification is already pending review. Duplicate submissions are not allowed.",
                )
            updates.pop("gstin", None)
        elif incoming_gstin:
            if len(incoming_gstin) != 15 or not re.match(r"^[A-Z0-9]{15}$", incoming_gstin):
                raise HTTPException(
                    status_code=400,
                    detail="GSTIN must be 15 alphanumeric characters.",
                )
            history = list(provider.get("kycHistory") or [])
            history.append(
                {
                    "action": "resubmitted" if cur_kyc == "rejected" else "submitted",
                    "status": "kyc_pending",
                    "gstin": incoming_gstin,
                    "timestamp": now,
                }
            )
            updates["kycStatus"] = "kyc_pending"
            updates["kycSubmittedOnce"] = True
            updates["kycSubmittedAt"] = provider.get("kycSubmittedAt") or now
            updates["kycRejectedReason"] = ""
            updates["kycRejectedAt"] = ""
            updates["kycHistory"] = history

    if "pickupZone" in updates and updates["pickupZone"]:
        store.assert_valid_city(updates["pickupZone"])

    updates["updatedAt"] = now
    updated = store.update_doc("providers", uid, updates)

    user_updates: Dict = {"updatedAt": now}
    if "ownerName" in updates:
        user_updates["name"] = updates["ownerName"]
    if "avatarUrl" in updates:
        user_updates["avatar"] = updates["avatarUrl"]
    if "kycStatus" in updates:
        user_updates["kycStatus"] = "pending"
        user_updates["kycRejectedReason"] = ""
        user_updates["kycRejectedAt"] = ""
    if len(user_updates) > 1:
        store.update_doc("users", uid, user_updates)

    return updated


@router.post("/withdrawals")
def request_withdrawal(
    payload: WithdrawalCreateRequest,
    background_tasks: BackgroundTasks,
    user: Dict = Depends(verify_user_token),
):
    """Validate available balance & minimum withdrawal atomically and queue payout."""
    store.assert_not_in_maintenance()
    uid = user["uid"]
    with ThreadPoolExecutor(max_workers=2) as pool:
        prov_future = pool.submit(store.get_doc, "providers", uid)
        settings_future = pool.submit(store.get_doc, "settings", "global")
        provider = prov_future.result()
        settings_doc = settings_future.result() or {}

    if not provider:
        raise HTTPException(status_code=403, detail="Provider profile required")
    if not (provider.get("controls") or {}).get("payoutsEnabled", True):
        raise HTTPException(status_code=403, detail="Payouts are currently frozen for this account.")

    min_withdrawal = int((settings_doc.get("appConfig") or {}).get("minWithdrawalAmount", 500))
    if payload.amount < min_withdrawal:
        raise HTTPException(status_code=400, detail=f"Minimum withdrawal amount is ₹{min_withdrawal:,}.")

    bank = provider.get("bankAccount") or {}
    if payload.destinationKind == "upi":
        if not str(bank.get("upiId") or "").strip():
            raise HTTPException(
                status_code=400,
                detail="Please add your UPI ID in Bank & Payout Accounts before withdrawing.",
            )
    else:
        if not (
            str(bank.get("bankName") or "").strip()
            and str(bank.get("holderName") or "").strip()
            and str(bank.get("accountLast4") or "").strip()
            and str(bank.get("ifscCode") or "").strip()
        ):
            raise HTTPException(
                status_code=400,
                detail="Please add your bank account details before requesting a withdrawal.",
            )
    destination = (
        bank.get("upiId") or "UPI not linked"
        if payload.destinationKind == "upi"
        else f"{bank.get('bankName', 'Bank')} ••{bank.get('accountLast4', '0000')}"
    )
    tx_code = f"WDL-2026-{secrets.randbelow(9000) + 1000}"
    wd_id = f"wd_{secrets.token_hex(4)}"
    now = now_iso()

    def _build_record() -> Dict:
        return {
            "id": wd_id,
            "transactionId": tx_code,
            "providerId": uid,
            "providerName": provider.get("businessName", "Provider"),
            "amount": payload.amount,
            "destination": destination,
            "destinationKind": payload.destinationKind,
            "bankSnapshot": bank,
            "status": "pending",
            "estimatedArrival": (
                "Instant credit (under 15 mins upon approval)"
                if payload.destinationKind == "upi"
                else "2–4 hours via IMPS upon approval"
            ),
            "failureReason": "",
            "utrNumber": "",
            "createdAt": now,
        }

    if get_settings().demo_mode:
        wallet = store.get_doc("wallets", uid) or {"availableBalance": 0, "totalWithdrawn": 0}
        avail = int(wallet.get("availableBalance", 0))
        if payload.amount > avail:
            raise HTTPException(status_code=400, detail=f"Insufficient available balance (₹{avail:,}).")
        store.set_doc(
            "wallets",
            uid,
            {
                "availableBalance": avail - payload.amount,
                "totalWithdrawn": int(wallet.get("totalWithdrawn", 0)) + payload.amount,
                "updatedAt": now,
            },
            merge=True,
        )
        record = _build_record()
        store.create_doc("withdrawals", record, doc_id=wd_id)
    else:
        db = get_db()
        wallet_ref = db.collection("wallets").document(uid)
        wd_ref = db.collection("withdrawals").document(wd_id)
        ledger_ref = wallet_ref.collection("ledger").document(wd_id)
        tx = db.transaction()

        @fb_firestore.transactional
        def _txn_withdraw(transaction):
            w_snap = wallet_ref.get(transaction=transaction)
            wallet = w_snap.to_dict() if w_snap.exists else {"availableBalance": 0, "totalWithdrawn": 0}
            avail = int((wallet or {}).get("availableBalance", 0))
            if payload.amount > avail:
                raise HTTPException(status_code=400, detail=f"Insufficient available balance (₹{avail:,}).")
            transaction.set(
                wallet_ref,
                {
                    "providerId": uid,
                    "availableBalance": avail - payload.amount,
                    "totalWithdrawn": int((wallet or {}).get("totalWithdrawn", 0)) + payload.amount,
                    "updatedAt": now,
                },
                merge=True,
            )
            record = _build_record()
            transaction.set(wd_ref, record)
            transaction.set(
                ledger_ref,
                {
                    "id": wd_id,
                    "title": f"{destination} Withdrawal",
                    "kind": "withdrawal",
                    "amount": -payload.amount,
                    "createdAt": now,
                },
            )
            return record

        record = _txn_withdraw(tx)
        store.invalidate_cache("col:withdrawals")
        store.invalidate_cache(f"doc:wallets:{uid}")

    background_tasks.add_task(
        create_and_push_notification,
        recipient_uid=uid,
        target_role="provider",
        category="withdrawalUpdate",
        title="Withdrawal Requested",
        body=f"₹{payload.amount:,} withdrawal ({tx_code}) submitted to {destination}.",
        target_route="/withdraw-funds",
        ref_id=wd_id,
    )
    background_tasks.add_task(
        store.add_audit,
        f"Provider {provider.get('businessName')} requested withdrawal ₹{payload.amount:,} ({tx_code})",
    )
    return record


@router.get("/admin/withdrawals")
def list_withdrawals(
    status_filter: str = Query(default="all", alias="status"),
    _admin: Dict = Depends(require_roles(["finance_ops"])),
):
    items = store.list_collection("withdrawals", limit=200, order_by_desc="createdAt")
    if status_filter != "all":
        items = [w for w in items if w.get("status") == status_filter]
    items.sort(key=lambda x: str(x.get("createdAt", "")), reverse=True)
    return {"items": items}


@router.patch("/admin/withdrawals/{withdrawal_id}")
def admin_process_withdrawal(
    withdrawal_id: str,
    payload: AdminWithdrawalUpdate,
    admin: Dict = Depends(require_roles(["finance_ops"])),
):
    """Admin marks withdrawal processing/completed/failed; completed status is permanent and immutable."""
    wd = store.get_doc("withdrawals", withdrawal_id)
    if not wd:
        raise HTTPException(status_code=404, detail="Withdrawal request not found")

    prev_status = str(wd.get("status") or "").strip().lower()
    if prev_status == "completed":
        raise HTTPException(
            status_code=409,
            detail="Completed withdrawals are permanent and cannot be changed.",
        )

    now = now_iso()
    updates = {
        "status": payload.status,
        "utrNumber": payload.utrNumber or wd.get("utrNumber", ""),
        "failureReason": "" if payload.status == "completed" else (payload.failureReason or ""),
        "processedBy": admin.get("email", admin.get("uid", "admin")),
        "processedAt": now,
    }

    prov_id = str(wd.get("providerId", ""))
    amt = int(wd.get("amount", 0))
    refunded_wallet = False

    if not get_settings().demo_mode:
        db = get_db()
        wd_ref = db.collection("withdrawals").document(withdrawal_id)
        wallet_ref = db.collection("wallets").document(prov_id)
        ledger_entry = {
            "id": f"LDG-REF-{withdrawal_id}",
            "type": "credit",
            "category": "withdrawal_refund",
            "title": f"Refund: Failed Withdrawal ({wd.get('transactionId', withdrawal_id)})",
            "amount": amt,
            "status": "completed",
            "createdAt": now,
        }
        ledger_ref = wallet_ref.collection("ledger").document(ledger_entry["id"])

        @fb_firestore.transactional
        def _update_txn(transaction):
            nonlocal refunded_wallet
            snap = wd_ref.get(transaction=transaction)
            if not snap.exists:
                raise HTTPException(status_code=404, detail="Withdrawal request not found")
            cur_wd = snap.to_dict() or {}
            cur_status = str(cur_wd.get("status") or "").strip().lower()
            if cur_status == "completed":
                raise HTTPException(
                    status_code=409,
                    detail="Completed withdrawals are permanent and cannot be changed.",
                )
            if payload.status == "failed" and cur_status == "failed":
                return cur_wd
            if payload.status == "failed" and cur_status != "failed":
                w_snap = wallet_ref.get(transaction=transaction)
                w_data = w_snap.to_dict() or {} if w_snap.exists else {}
                transaction.set(
                    wallet_ref,
                    {
                        "availableBalance": int(w_data.get("availableBalance", 0)) + amt,
                        "totalWithdrawn": max(0, int(w_data.get("totalWithdrawn", 0)) - amt),
                        "updatedAt": now,
                    },
                    merge=True,
                )
                transaction.set(ledger_ref, ledger_entry, merge=True)
                refunded_wallet = True
            transaction.update(wd_ref, updates)
            return {**cur_wd, **updates}

        updated = _update_txn(db.transaction())
        store.invalidate_cache("col:withdrawals")
        store.invalidate_cache(f"doc:withdrawals:{withdrawal_id}")
        if refunded_wallet:
            store.invalidate_cache(f"doc:wallets:{prov_id}")
    else:
        if payload.status == "failed" and prev_status != "failed":
            wallet = store.get_doc("wallets", prov_id) or {"availableBalance": 0, "totalWithdrawn": 0}
            store.set_doc(
                "wallets",
                prov_id,
                {
                    "availableBalance": int(wallet.get("availableBalance", 0)) + amt,
                    "totalWithdrawn": max(0, int(wallet.get("totalWithdrawn", 0)) - amt),
                    "updatedAt": now,
                },
                merge=True,
            )
            updated = store.update_doc("withdrawals", withdrawal_id, updates)
        elif payload.status == "failed" and prev_status == "failed":
            updated = wd
        else:
            updated = store.update_doc("withdrawals", withdrawal_id, updates)
    create_and_push_notification(
        recipient_uid=prov_id,
        target_role="provider",
        category="withdrawalUpdate",
        title=f"Withdrawal {payload.status.title()}",
        body=(
            f"₹{wd['amount']:,} credited to {wd['destination']} (UTR: {updates['utrNumber'] or 'Processed'})."
            if payload.status == "completed"
            else (
                f"Withdrawal {wd['transactionId']} failed & refunded to wallet: {updates['failureReason'] or 'Bank check failed'}."
                if payload.status == "failed"
                else f"Withdrawal {wd['transactionId']} is now being processed."
            )
        ),
        target_route="/withdraw-funds",
        ref_id=withdrawal_id,
    )
    store.add_audit(f"Withdrawal {wd['transactionId']} marked {payload.status} (from {prev_status})")
    return updated
