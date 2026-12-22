"""Backfill script to repair legacy bookings whose stored totalAmount/subtotal is 0.

SAFETY:
  1. ALWAYS export a Firestore backup before running with --apply!
     Example: gcloud firestore export gs://rentiq-8220f-backups/pre-price-backfill
  2. Default mode is --dry-run (NO writes are performed).
  3. Do NOT run against production without explicit approval.

Usage:
  python backend/tools/backfill_booking_prices.py --dry-run
  python backend/tools/backfill_booking_prices.py --apply
"""

from __future__ import annotations

import argparse
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from app.core.firebase import get_db  # noqa: E402
from app.services.pricing_service import calculate_booking_quote  # noqa: E402


def main() -> int:
    parser = argparse.ArgumentParser(description="Backfill missing booking price fields.")
    parser.add_argument(
        "--apply",
        action="store_true",
        help="Write updates to Firestore. Omit for safe dry-run mode.",
    )
    parser.add_argument(
        "--dry-run",
        action="store_true",
        help="Preview changes without modifying Firestore (default).",
    )
    args = parser.parse_args()
    dry_run = not args.apply

    print("=== Rentiq Booking Price Backfill ===")
    print("REMINDER: Export a Firestore backup before running with --apply!")
    print(f"MODE: {'DRY-RUN (no writes)' if dry_run else 'APPLY (writing to Firestore)'}\n")

    db = get_db()
    bookings = list(db.collection("bookings").stream())
    scanned = 0
    zero_found = 0
    repaired = 0
    skipped = 0

    for snap in bookings:
        scanned += 1
        data = snap.to_dict() or {}
        total = int(data.get("totalAmount") or data.get("total") or 0)
        subtotal = int(data.get("subtotal") or 0)
        if total > 0 and subtotal > 0 and data.get("priceBreakdown"):
            continue

        zero_found += 1
        product_id = str(data.get("productId") or "")
        if not product_id:
            print(f"[SKIP] {snap.id}: missing productId")
            skipped += 1
            continue

        prod_snap = db.collection("products").document(product_id).get()
        if not prod_snap.exists:
            print(f"[SKIP] {snap.id}: product {product_id} not found")
            skipped += 1
            continue

        product = prod_snap.to_dict() or {}
        start_iso = str(data.get("startDateIso") or "")
        end_iso = str(data.get("endDateIso") or "")
        qty = max(1, int(data.get("quantity") or 1))
        plan_type = str(data.get("planType") or "days")

        if not start_iso or not end_iso:
            days = max(1, int(data.get("days") or data.get("durationUnits") or 1))
            daily = int(product.get("pricePerDay") or 0)
            deposit = int(product.get("depositAmount") or 0) * qty
            rent = daily * days * qty
            updates = {
                "subtotal": rent,
                "baseSubtotal": round(rent / 1.18),
                "taxAmount": rent - round(rent / 1.18),
                "escrowAmount": deposit,
                "deliveryFee": 0,
                "totalAmount": rent + deposit,
                "priceBreakdown": {
                    "rent": rent,
                    "baseRent": round(rent / 1.18),
                    "deposit": deposit,
                    "delivery": 0,
                    "taxes": rent - round(rent / 1.18),
                    "discount": int(data.get("discountAmount") or 0),
                    "total": rent + deposit,
                },
            }
        else:
            quote = calculate_booking_quote(
                product=product,
                plan_type=plan_type,
                start_date_iso=start_iso,
                end_date_iso=end_iso,
                quantity=qty,
            )
            updates = {
                "subtotal": quote["subtotal"],
                "baseSubtotal": quote["baseRent"],
                "taxAmount": quote["taxAmount"],
                "escrowAmount": quote["escrowAmount"],
                "deliveryFee": quote["deliveryFee"],
                "totalAmount": quote["totalAmount"],
                "priceBreakdown": quote["priceBreakdown"],
            }

        print(
            f"[{'WOULD UPDATE' if dry_run else 'UPDATED'}] {snap.id}: "
            f"total {total} -> {updates['totalAmount']} (subtotal={updates['subtotal']}, deposit={updates['escrowAmount']})"
        )
        if not dry_run:
            db.collection("bookings").document(snap.id).update(updates)
        repaired += 1

    print("\n=== Summary ===")
    print(f"Scanned : {scanned}")
    print(f"Needs fix: {zero_found}")
    print(f"{'Would repair' if dry_run else 'Repaired'}: {repaired}")
    print(f"Skipped : {skipped}")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
