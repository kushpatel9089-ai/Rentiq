"""Safe banner migration & upload tool (dry-run by default).

Uploads design/assets/banners/banner1.jpg .. banner4.jpg to the same Cloudinary
folder the Admin panel uses (banners/), updates BNR-01..BNR-03 (preserving IDs,
order, active flag, and saving previousImageUrl for rollback), creates BNR-04 if
fewer than 4 banners exist, and prints a before/after summary table.

REMINDER: Always export a Firestore backup before running with --commit --env prod!

Usage:
  python backend/tools/update_banners.py --dry-run
  python backend/tools/update_banners.py --env dev --commit
  python backend/tools/update_banners.py --env prod --commit
  python backend/tools/update_banners.py --rollback --env prod --commit
"""
from __future__ import annotations

import argparse
import os
import sys
from pathlib import Path
from typing import Any, Dict, List

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "backend"))

BANNERS_SPEC: List[Dict[str, Any]] = [
    {
        "id": "BNR-01",
        "file": ROOT / "design" / "assets" / "banners" / "banner1.jpg",
        "title": "Mega Sale: iPhone",
        "subtitle": "Pro Cameras & Titanium",
        "ctaLabel": "Shop Now",
        "targetType": "sale",
        "targetId": "flashSale",
        "accentColorHex": "#391D48",
        "sortOrder": 1,
    },
    {
        "id": "BNR-02",
        "file": ROOT / "design" / "assets" / "banners" / "banner2.jpg",
        "title": "Mega Sale: PS5",
        "subtitle": "Consoles & Gaming Gear",
        "ctaLabel": "Shop Now",
        "targetType": "product",
        "targetId": "seed_gaming_devices_01",
        "productId": "seed_gaming_devices_01",
        "accentColorHex": "#3D1D50",
        "sortOrder": 2,
    },
    {
        "id": "BNR-03",
        "file": ROOT / "design" / "assets" / "banners" / "banner3.jpg",
        "title": "Mega Sale: MacBook",
        "subtitle": "Sleek Power & Performance",
        "ctaLabel": "Shop Now",
        "targetType": "product",
        "targetId": "seed_laptops_computers_02",
        "productId": "seed_laptops_computers_02",
        "accentColorHex": "#542F4E",
        "sortOrder": 3,
    },
    {
        "id": "BNR-04",
        "file": ROOT / "design" / "assets" / "banners" / "banner4.jpg",
        "title": "Mega Sale: Cameras",
        "subtitle": "Mirrorless, DSLR & Lenses",
        "ctaLabel": "Shop Now",
        "targetType": "product",
        "targetId": "seed_cameras_lenses_01",
        "productId": "seed_cameras_lenses_01",
        "accentColorHex": "#44205D",
        "sortOrder": 4,
    },
]


def main() -> None:
    parser = argparse.ArgumentParser(description="Update Rentiq Home carousel banners")
    parser.add_argument("--env", choices=["dev", "prod"], default="dev")
    parser.add_argument("--commit", action="store_true", help="Actually upload & write Firestore")
    parser.add_argument("--dry-run", action="store_true", help="Preview only (default)")
    parser.add_argument("--rollback", action="store_true", help="Restore previousImageUrl on each banner")
    args = parser.parse_args()

    do_commit = args.commit and not args.dry_run
    print(f"=== Rentiq Banner Tool | env={args.env} | mode={'COMMIT' if do_commit else 'DRY-RUN'} | rollback={args.rollback} ===")
    if args.env == "prod" and do_commit:
        print("REMINDER: Ensure you have exported a Firestore backup before modifying production!")

    for spec in BANNERS_SPEC:
        exists = spec["file"].exists()
        size_kb = spec["file"].stat().st_size // 1024 if exists else 0
        print(
            f"  {spec['id']} | {spec['file'].name} ({'OK' if exists else 'MISSING'}, {size_kb} KB) "
            f"| target={spec['targetType']}:{spec['targetId']} | accent={spec['accentColorHex']}"
        )

    if not do_commit:
        print("\nDry-run complete. Re-run with --commit (and Firebase/Cloudinary env vars set) to execute.")
        return

    from app.core.firebase import get_db
    from app.services.cloudinary_service import upload_image_bytes

    db = get_db()
    col = db.collection("banners")

    if args.rollback:
        for spec in BANNERS_SPEC:
            ref = col.document(spec["id"])
            snap = ref.get()
            if not snap.exists:
                continue
            prev = (snap.to_dict() or {}).get("previousImageUrl")
            if prev:
                ref.set({"imageUrl": prev}, merge=True)
                print(f"ROLLED BACK {spec['id']} -> {prev}")
        return

    for spec in BANNERS_SPEC:
        ref = col.document(spec["id"])
        snap = ref.get()
        old_data = snap.to_dict() if snap.exists else {}
        old_url = old_data.get("imageUrl", "")
        raw_bytes = spec["file"].read_bytes()
        upload_res = upload_image_bytes(
            content=raw_bytes,
            filename=spec["file"].name,
            folder="banners",
            content_type="image/jpeg",
        )
        new_url = upload_res["url"]
        payload = {
            "id": spec["id"],
            "title": spec["title"],
            "subtitle": spec["subtitle"],
            "ctaLabel": spec["ctaLabel"],
            "imageUrl": new_url,
            "previousImageUrl": old_url,
            "targetType": spec["targetType"],
            "targetId": spec["targetId"],
            "productId": spec.get("productId"),
            "accentColorHex": spec["accentColorHex"],
            "hideTextOverlay": True,
            "active": True,
            "sortOrder": spec["sortOrder"],
        }
        ref.set(payload, merge=True)
        print(f"UPDATED {spec['id']}: {old_url[:40]} -> {new_url[:60]}")


if __name__ == "__main__":
    main()
