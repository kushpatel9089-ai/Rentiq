"""Inspect/remove shortest user reviews and ensure exactly 4 generic demo reviews.

SAFEGUARDS:
  - Always defaults to `--dry-run` (prints what WOULD change, zero writes).
  - Demo reviews are stored with `isDemo: true`, excluded from all rating averages,
    review counts, and product ratings, and shown with a "Sample review" label.
  - Real reviews automatically replace demo reviews as they arrive.
  - REMINDER: Export/backup Firestore before running `--apply` or `--remove-demos`.
  - Do NOT run against production without explicit approval.

Usage:
  python backend/tools/manage_demo_reviews.py --dry-run
  python backend/tools/manage_demo_reviews.py --apply --remove-review-ids ID1,ID2
  python backend/tools/manage_demo_reviews.py --remove-demos
"""

from __future__ import annotations

import argparse
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from app.core.firebase import get_db  # noqa: E402

FOUR_DEMO_REVIEWS = [
    {
        "id": "demo_rev_01",
        "reviewerName": "Aarav",
        "city": "Ahmedabad",
        "category": "Cameras & Gear",
        "rating": 5,
        "comment": "Picked up a mirrorless camera kit for a weekend trip. Clean gear, timely handover, and smooth return.",
    },
    {
        "id": "demo_rev_02",
        "reviewerName": "Priya",
        "city": "Bengaluru",
        "category": "Laptops & Work",
        "rating": 5,
        "comment": "Rented a MacBook for a short client sprint. Transparent pricing and deposit refund arrived quickly.",
    },
    {
        "id": "demo_rev_03",
        "reviewerName": "Rohan",
        "city": "Mumbai",
        "category": "Gaming Consoles",
        "rating": 5,
        "comment": "Booked a console bundle with extra controllers for a weekend hangout. Everything worked right out of the box.",
    },
    {
        "id": "demo_rev_04",
        "reviewerName": "Neha",
        "city": "Pune",
        "category": "Audio & Events",
        "rating": 5,
        "comment": "Great condition microphones and speaker for a family event. Helpful provider and zero hidden charges.",
    },
]


def main() -> int:
    parser = argparse.ArgumentParser(description="Manage Home screen demo reviews safely.")
    mode = parser.add_mutually_exclusive_group()
    mode.add_argument("--dry-run", action="store_true", help="Preview changes only (default).")
    mode.add_argument("--apply", action="store_true", help="Apply demo review seed (and optional removals).")
    mode.add_argument("--remove-demos", action="store_true", help="Delete all isDemo=true reviews.")
    parser.add_argument(
        "--remove-review-ids",
        default="",
        help="Comma-separated Firestore review doc IDs to delete during --apply (after backup).",
    )
    args = parser.parse_args()

    is_apply = bool(args.apply)
    is_remove_demos = bool(args.remove_demos)
    db = get_db()
    col = db.collection("reviews")

    all_docs = list(col.stream())
    real_docs = [d for d in all_docs if (d.to_dict() or {}).get("isDemo") is not True]
    demo_docs = [d for d in all_docs if (d.to_dict() or {}).get("isDemo") is True]

    real_sorted = sorted(real_docs, key=lambda d: len(str((d.to_dict() or {}).get("comment", ""))))

    print(f"Found {len(real_docs)} real review(s) and {len(demo_docs)} demo review(s).")
    print("\nShortest real reviews (review before removing any):")
    for d in real_sorted[:5]:
        data = d.to_dict() or {}
        print(
            f"  id={d.id} | name={data.get('reviewerName', '')} | "
            f"rating={data.get('rating', '')} | len={len(str(data.get('comment', '')))} | "
            f"comment={str(data.get('comment', ''))[:80]!r}"
        )

    if is_remove_demos:
        print(f"\nRemoving {len(demo_docs)} demo review(s)...")
        for d in demo_docs:
            d.reference.delete()
        print("Done.")
        return 0

    remove_ids = [x.strip() for x in args.remove_review_ids.split(",") if x.strip()]
    now = datetime.now(timezone.utc).isoformat()

    if not is_apply:
        print("\n[DRY RUN] Would seed exactly 4 demo reviews:")
        for item in FOUR_DEMO_REVIEWS:
            print(f"  {item['id']}: {item['reviewerName']} ({item['city']}) - {item['category']}")
        if remove_ids:
            print(f"[DRY RUN] Would delete specified review IDs: {remove_ids}")
        print("\nReminder: Export a Firestore backup before running --apply!")
        return 0

    # Delete any existing extra demo docs so exactly 4 remain.
    target_ids = {item["id"] for item in FOUR_DEMO_REVIEWS}
    for d in demo_docs:
        if d.id not in target_ids:
            d.reference.delete()
            print(f"Deleted old demo review: {d.id}")

    for rid in remove_ids:
        col.document(rid).delete()
        print(f"Deleted specified review: {rid}")

    for item in FOUR_DEMO_REVIEWS:
        col.document(item["id"]).set(
            {
                **item,
                "isDemo": True,
                "status": "published",
                "createdAt": now,
                "updatedAt": now,
            },
            merge=True,
        )
        print(f"Upserted demo review: {item['id']}")

    print("\nDone! Set app_config/public.showDemoReviews = true in Admin when ready to display them.")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
