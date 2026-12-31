"""Dev-only synthetic 18-month seed for Demand & Stock testing.

STRICTLY BLOCKED on production (`--env prod` or `APP_ENV=production`).
Every seeded record is flagged `isSeed: True` so `--cleanup` removes it cleanly.

Usage:
  python backend/tools/seed_analytics_dev.py --env dev --dry-run
  python backend/tools/seed_analytics_dev.py --env dev --commit
  python backend/tools/seed_analytics_dev.py --env dev --cleanup
"""
from __future__ import annotations

import argparse
import calendar
import json
import os
import random
import sys
from datetime import date, timedelta
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from app.core.config import get_settings
from app.services.analytics_service import (
    get_analytics_config,
    recompute_all_summaries,
    refresh_stock_alerts,
    shift_month,
    today_ist_date,
)
from app.services.store import now_iso, store

SEED_PRODUCTS = [
    {
        "id": "SEED-PRD-CAM",
        "title": "Canon EOS R6 DSLR",
        "sku": "SEED-CAM-01",
        "categoryId": "cat_cameras",
        "categoryName": "Cameras",
        "providerId": "PRV-003",
        "providerName": "ProCam Studio",
        "pricePerDay": 1200,
        "depositAmount": 8000,
        "stock": 2,
        "quantity": 2,
        "available": True,
        "status": "live",
        "imageUrl": "../assets/images/products/sony-a7.svg",
        "images": ["../assets/images/products/sony-a7.svg"],
        "isSeed": True,
    },
    {
        "id": "SEED-PRD-LAP",
        "title": "MacBook Pro 16 M3",
        "sku": "SEED-LAP-01",
        "categoryId": "cat_electronics",
        "categoryName": "Electronics",
        "providerId": "PRV-001",
        "providerName": "Apex Luxury Rentals",
        "pricePerDay": 900,
        "depositAmount": 10000,
        "stock": 5,
        "quantity": 5,
        "available": True,
        "status": "live",
        "imageUrl": "../assets/images/products/macbook.svg",
        "images": ["../assets/images/products/macbook.svg"],
        "isSeed": True,
    },
    {
        "id": "SEED-PRD-DRN",
        "title": "DJI Mavic 3 Cine",
        "sku": "SEED-DRN-01",
        "categoryId": "cat_cameras",
        "categoryName": "Cameras",
        "providerId": "PRV-003",
        "providerName": "ProCam Studio",
        "pricePerDay": 1800,
        "depositAmount": 12000,
        "stock": 3,
        "quantity": 3,
        "available": True,
        "status": "live",
        "imageUrl": "../assets/images/products/drone.svg",
        "images": ["../assets/images/products/drone.svg"],
        "isSeed": True,
    },
    {
        "id": "SEED-PRD-PS5",
        "title": "PlayStation 5 Console",
        "sku": "SEED-GAM-01",
        "categoryId": "cat_gaming",
        "categoryName": "Gaming",
        "providerId": "PRV-004",
        "providerName": "Urban Gear Hub",
        "pricePerDay": 500,
        "depositAmount": 4000,
        "stock": 4,
        "quantity": 4,
        "available": True,
        "status": "live",
        "imageUrl": "../assets/images/products/ps5.svg",
        "images": ["../assets/images/products/ps5.svg"],
        "isSeed": True,
    },
]

CITY_POOL = [
    ("Ahmedabad", 24),
    ("Mumbai", 22),
    ("Bombay", 5),          # Tests alias -> Mumbai
    ("Bengaluru", 18),
    ("Bangalore", 6),       # Tests alias -> Bengaluru
    ("Surat", 12),
    ("Pune", 8),
    ("Delhi", 5),
]


def generate_seed_dataset(today: date | None = None, seed: int = 42) -> tuple[list[dict], list[dict]]:
    rng = random.Random(seed)
    ref_today = today or today_ist_date()
    end_month = f"{ref_today.year:04d}-{ref_today.month:02d}"
    # 18 months ending this month
    months = [shift_month(end_month, -i) for i in range(17, -1, -1)]
    weighted_cities = [c for c, w in CITY_POOL for _ in range(w)]

    bookings: list[dict] = []
    idx = 1
    for prod in SEED_PRODUCTS:
        pid = prod["id"]
        rate = prod["pricePerDay"]
        for m_idx, mk in enumerate(months):
            yr, mo = int(mk[:4]), int(mk[5:7])
            last_day = calendar.monthrange(yr, mo)[1]
            # Realistic Indian wedding/holiday seasonality
            if pid == "SEED-PRD-CAM":
                base = {12: 36, 1: 28, 11: 24, 2: 20, 10: 18}.get(mo, 9)
                # Slight YoY growth (~20%) so +X% vs last year reads clearly
                if m_idx >= 12:
                    base = round(base * 1.25)
            elif pid == "SEED-PRD-LAP":
                base = {6: 12, 7: 14, 1: 11, 8: 12}.get(mo, 7)
            elif pid == "SEED-PRD-DRN":
                base = {12: 18, 11: 15, 1: 14, 5: 13}.get(mo, 6)
            else:
                base = {5: 16, 4: 13, 12: 15, 10: 14}.get(mo, 7)

            count = max(2, base + rng.randint(-1, 2))
            for k in range(count):
                day = rng.randint(1, max(1, last_day - 3))
                days_dur = rng.choice([2, 3, 4, 5, 7])
                start_d = date(yr, mo, day)
                end_d = start_d + timedelta(days=days_dur)
                city = rng.choice(weighted_cities)
                # 10% cancelled (must be excluded from summaries!)
                is_cancelled = rng.random() < 0.08
                stage = "cancelled" if is_cancelled else ("completed" if start_d < ref_today else "confirmed")
                base_rent = rate * days_dur
                tax = round(base_rent * 0.18)
                subtotal = base_rent + tax
                deposit = prod["depositAmount"]
                bookings.append({
                    "id": f"SEED-BK-{idx:04d}",
                    "orderCode": f"#SEED-{idx:04d}",
                    "productId": pid,
                    "productTitle": prod["title"],
                    "categoryId": prod["categoryId"],
                    "categoryName": prod["categoryName"],
                    "providerId": prod["providerId"],
                    "providerName": prod["providerName"],
                    "userId": f"SEED-USR-{(idx % 20) + 1:02d}",
                    "userName": "Synthetic Test User",
                    "addressSnapshot": {"city": city},
                    "startDateIso": start_d.isoformat(),
                    "endDateIso": end_d.isoformat(),
                    "days": days_dur,
                    "quantity": 1 if pid != "SEED-PRD-CAM" else (2 if mo in (12, 1) and k % 5 == 0 else 1),
                    "baseSubtotal": base_rent,
                    "taxAmount": tax,
                    "subtotal": subtotal,
                    "escrowAmount": deposit,
                    "deliveryFee": 0,
                    "totalAmount": subtotal + deposit,
                    "stage": stage,
                    "isSeed": True,
                    "createdAt": f"{(start_d - timedelta(days=rng.randint(1, 5))).isoformat()}T10:00:00Z",
                    "updatedAt": now_iso(),
                })
                idx += 1

    # Add upcoming confirmed bookings for MacBook Pro (4 of 5 units booked -> 1 left with 20% buffer!)
    soon_s = ref_today + timedelta(days=10)
    soon_e = soon_s + timedelta(days=6)
    for u in range(4):
        bookings.append({
            "id": f"SEED-BK-FUT-LAP-{u + 1}",
            "orderCode": f"#SEED-FL-{u + 1}",
            "productId": "SEED-PRD-LAP",
            "productTitle": "MacBook Pro 16 M3",
            "categoryId": "cat_electronics",
            "categoryName": "Electronics",
            "providerId": "PRV-001",
            "providerName": "Apex Luxury Rentals",
            "userId": f"SEED-USR-F{u + 1}",
            "userName": "Synthetic Test User",
            "addressSnapshot": {"city": "Ahmedabad"},
            "startDateIso": soon_s.isoformat(),
            "endDateIso": soon_e.isoformat(),
            "days": 6,
            "quantity": 1,
            "baseSubtotal": 5400,
            "taxAmount": 972,
            "subtotal": 6372,
            "escrowAmount": 10000,
            "totalAmount": 16372,
            "stage": "confirmed",
            "isSeed": True,
            "createdAt": now_iso(),
            "updatedAt": now_iso(),
        })

    return [dict(p) for p in SEED_PRODUCTS], bookings


def apply_seed_to_store() -> dict:
    """Populate `store` directly (used by demo server & tests)."""
    prods, bks = generate_seed_dataset()
    for p in prods:
        store.set_doc("products", p["id"], p, merge=False)
    for b in bks:
        store.set_doc("bookings", b["id"], b, merge=False)

    cfg = get_analytics_config()
    all_prods = store.list_collection("products")
    all_bks = store.list_collection("bookings")
    pm, cm, markers = recompute_all_summaries(all_bks, all_prods, cfg)
    for doc_id, data in pm.items():
        store.set_doc("analytics_product_monthly", doc_id, data, merge=False)
    for doc_id, data in cm.items():
        store.set_doc("analytics_city_monthly", doc_id, data, merge=False)
    for bid, marker in markers.items():
        store.update_doc("bookings", bid, {"analyticsApplied": marker})
    alerts = refresh_stock_alerts(only_once_per_day=False)
    return {
        "productsSeeded": len(prods),
        "bookingsSeeded": len(bks),
        "productMonthlyDocs": len(pm),
        "cityMonthlyDocs": len(cm),
        "alerts": alerts,
    }


def cleanup_seed_from_store() -> dict:
    removed_p = 0
    for p in list(store.list_collection("products")):
        if p.get("isSeed") and store.delete_doc("products", p["id"]):
            removed_p += 1
    removed_b = 0
    for b in list(store.list_collection("bookings")):
        if b.get("isSeed") and store.delete_doc("bookings", b["id"]):
            removed_b += 1
    cfg = get_analytics_config()
    pm, cm, _ = recompute_all_summaries(store.list_collection("bookings"), store.list_collection("products"), cfg)
    for d in list(store.list_collection("analytics_product_monthly")):
        if d["id"] not in pm:
            store.delete_doc("analytics_product_monthly", d["id"])
    for d in list(store.list_collection("analytics_city_monthly")):
        if d["id"] not in cm:
            store.delete_doc("analytics_city_monthly", d["id"])
    for k, v in pm.items():
        store.set_doc("analytics_product_monthly", k, v, merge=False)
    for k, v in cm.items():
        store.set_doc("analytics_city_monthly", k, v, merge=False)
    refresh_stock_alerts(only_once_per_day=False)
    return {"productsRemoved": removed_p, "bookingsRemoved": removed_b}


def main() -> int:
    parser = argparse.ArgumentParser(description="Dev-only Demand & Stock synthetic data seeder.")
    parser.add_argument("--env", choices=("dev", "prod"), default="dev")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--dry-run", action="store_true")
    mode.add_argument("--commit", action="store_true")
    mode.add_argument("--cleanup", action="store_true")
    args = parser.parse_args()

    if args.env == "prod" or get_settings().app_env.lower() == "production" or os.getenv("APP_ENV", "").lower() == "production":
        print("BLOCKED: seed_analytics_dev.py is strictly dev-only and can never run on production.", file=sys.stderr)
        return 2

    if args.cleanup:
        print(json.dumps(cleanup_seed_from_store(), indent=2))
        return 0

    prods, bks = generate_seed_dataset()
    if not args.commit:
        sales = sum(1 for b in bks if b["stage"] != "cancelled")
        print(json.dumps({
            "mode": "dry-run",
            "productsToSeed": len(prods),
            "bookingsToSeed": len(bks),
            "saleBookings": sales,
            "cancelledBookings": len(bks) - sales,
            "reminder": "Re-run with --commit on dev to write synthetic data.",
        }, indent=2))
        return 0

    print(json.dumps(apply_seed_to_store(), indent=2))
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
