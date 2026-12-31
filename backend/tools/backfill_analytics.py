"""Rebuild or verify Demand & Stock pre-computed monthly summaries.

Usage:
  # Preview counts without writing (default dry-run):
  python backend/tools/backfill_analytics.py --env dev --dry-run

  # Write rebuilt summaries + booking analyticsApplied markers:
  python backend/tools/backfill_analytics.py --env dev --commit

  # Verify stored summaries match a fresh recount from bookings:
  python backend/tools/backfill_analytics.py --env dev --verify

REMINDER: Back up Firestore (gcloud firestore export) BEFORE running --env prod --commit!
"""
from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from app.core.config import get_settings
from app.core.firebase import get_db
from app.services.analytics_service import (
    compare_summaries,
    get_analytics_config,
    recompute_all_summaries,
    refresh_stock_alerts,
)
from app.services.store import store


def _load_all() -> tuple[list[dict], list[dict], dict[str, dict], dict[str, dict]]:
    bookings = store.list_collection("bookings")
    products = store.list_collection("products")
    pm_actual = {str(d["id"]): d for d in store.list_collection("analytics_product_monthly") if d.get("id")}
    cm_actual = {str(d["id"]): d for d in store.list_collection("analytics_city_monthly") if d.get("id")}
    return bookings, products, pm_actual, cm_actual


def _commit_firestore(pm_docs: dict, cm_docs: dict, markers: dict, pm_actual: dict, cm_actual: dict) -> None:
    if get_settings().demo_mode:
        for doc_id in list(pm_actual.keys()):
            if doc_id not in pm_docs:
                store.delete_doc("analytics_product_monthly", doc_id)
        for doc_id in list(cm_actual.keys()):
            if doc_id not in cm_docs:
                store.delete_doc("analytics_city_monthly", doc_id)
        for doc_id, data in pm_docs.items():
            store.set_doc("analytics_product_monthly", doc_id, data, merge=False)
        for doc_id, data in cm_docs.items():
            store.set_doc("analytics_city_monthly", doc_id, data, merge=False)
        for bid, marker in markers.items():
            store.update_doc("bookings", bid, {"analyticsApplied": marker})
        return

    db = get_db()
    batch = db.batch()
    ops = 0

    def flush():
        nonlocal batch, ops
        if ops > 0:
            batch.commit()
            batch = db.batch()
            ops = 0

    for doc_id in set(pm_actual.keys()) - set(pm_docs.keys()):
        batch.delete(db.collection("analytics_product_monthly").document(doc_id))
        ops += 1
        if ops >= 400:
            flush()
    for doc_id in set(cm_actual.keys()) - set(cm_docs.keys()):
        batch.delete(db.collection("analytics_city_monthly").document(doc_id))
        ops += 1
        if ops >= 400:
            flush()
    for doc_id, data in pm_docs.items():
        batch.set(db.collection("analytics_product_monthly").document(doc_id), data, merge=False)
        ops += 1
        if ops >= 400:
            flush()
    for doc_id, data in cm_docs.items():
        batch.set(db.collection("analytics_city_monthly").document(doc_id), data, merge=False)
        ops += 1
        if ops >= 400:
            flush()
    for bid, marker in markers.items():
        batch.update(db.collection("bookings").document(bid), {"analyticsApplied": marker})
        ops += 1
        if ops >= 400:
            flush()
    flush()
    store.invalidate_cache("col:analytics_product_monthly")
    store.invalidate_cache("col:analytics_city_monthly")
    store.invalidate_cache("col:bookings")


def main() -> int:
    parser = argparse.ArgumentParser(description="Backfill or verify Demand & Stock summaries.")
    parser.add_argument("--env", choices=("dev", "prod"), default="dev")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--dry-run", action="store_true", help="Preview only (default).")
    mode.add_argument("--commit", action="store_true", help="Write rebuilt summaries.")
    mode.add_argument("--verify", action="store_true", help="Compare store against fresh recount.")
    parser.add_argument("--confirm-backup", action="store_true", help="Required for --env prod --commit.")
    args = parser.parse_args()

    if args.env == "prod" and args.commit and not args.confirm_backup:
        print(
            "ABORTED: Back up Firestore first (e.g. gcloud firestore export gs://<bucket>/backup), "
            "then re-run with --env prod --commit --confirm-backup.",
            file=sys.stderr,
        )
        return 2

    cfg = get_analytics_config()
    bookings, products, pm_actual, cm_actual = _load_all()
    pm_expected, cm_expected, markers = recompute_all_summaries(bookings, products, cfg)

    if args.verify:
        mm_prod = compare_summaries(pm_expected, pm_actual, kind="product_monthly")
        mm_city = compare_summaries(cm_expected, cm_actual, kind="city_monthly")
        mismatches = mm_prod + mm_city
        print(json.dumps({
            "mode": "verify",
            "env": args.env,
            "bookingsScanned": len(bookings),
            "saleBookingsCounted": len(markers),
            "productMonthlyExpected": len(pm_expected),
            "productMonthlyActual": len(pm_actual),
            "cityMonthlyExpected": len(cm_expected),
            "cityMonthlyActual": len(cm_actual),
            "mismatchCount": len(mismatches),
            "mismatches": mismatches[:25],
        }, indent=2))
        return 1 if mismatches else 0

    if not args.commit:
        print(json.dumps({
            "mode": "dry-run",
            "env": args.env,
            "dateBasis": cfg["dateBasis"],
            "bookingsScanned": len(bookings),
            "saleBookingsCounted": len(markers),
            "productMonthlyDocsToWrite": len(pm_expected),
            "cityMonthlyDocsToWrite": len(cm_expected),
            "staleProductMonthlyDocsToRemove": len(set(pm_actual.keys()) - set(pm_expected.keys())),
            "staleCityMonthlyDocsToRemove": len(set(cm_actual.keys()) - set(cm_expected.keys())),
            "reminder": "Re-run with --commit to write changes.",
        }, indent=2))
        return 0

    _commit_firestore(pm_expected, cm_expected, markers, pm_actual, cm_actual)
    alerts_res = refresh_stock_alerts(only_once_per_day=False)
    print(json.dumps({
        "mode": "commit",
        "env": args.env,
        "productMonthlyWritten": len(pm_expected),
        "cityMonthlyWritten": len(cm_expected),
        "bookingsMarked": len(markers),
        "alerts": alerts_res,
    }, indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
