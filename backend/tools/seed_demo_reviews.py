"""Seed or remove generic demo reviews for Home screen preview.

SAFEGUARDS:
  - Always stored with `isDemo: true` and `status: "published"`.
  - App displays demo reviews ONLY when `app_config/public.showDemoReviews` is `true`
    (defaults to `false` in production) and ALWAYS excludes them from rating averages,
    review counts, and product ratings.
  - Real reviews automatically replace demo reviews as they arrive.
  - Every seeded review shows a small "Sample review" badge in the UI.
  - No real person's full name or photo is used.

REMINDER: Export/backup Firestore before running `--apply` or `--remove`.
Do NOT run against production without approval.

Usage:
  python backend/tools/seed_demo_reviews.py --dry-run
  python backend/tools/seed_demo_reviews.py --apply
  python backend/tools/seed_demo_reviews.py --remove
"""

from __future__ import annotations

import argparse
import sys
from datetime import datetime, timezone
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT))

from app.core.firebase import get_db  # noqa: E402

DEMO_REVIEWS = [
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
        "category": "Laptops",
        "rating": 5,
        "comment": "Rented a MacBook for a two-week project. Much easier than buying upfront and pricing was clear.",
    },
    {
        "id": "demo_rev_03",
        "reviewerName": "Rohan",
        "city": "Mumbai",
        "category": "Gaming Consoles",
        "rating": 4.8,
        "comment": "Booked a console with extra controllers for a family gathering. Delivered in great condition.",
    },
    {
        "id": "demo_rev_04",
        "reviewerName": "Ananya",
        "city": "Pune",
        "category": "Audio & Speakers",
        "rating": 5,
        "comment": "Simple booking flow and transparent deposit terms. Will use Rentiq again for upcoming events.",
    },
]


def main() -> int:
    parser = argparse.ArgumentParser(description="Seed or remove Rentiq demo reviews.")
    group = parser.add_mutually_exclusive_group()
    group.add_argument("--dry-run", action="store_true", help="Preview only (default).")
    group.add_argument("--apply", action="store_true", help="Write demo reviews to Firestore.")
    group.add_argument("--remove", action="store_true", help="Delete all isDemo=true reviews.")
    args = parser.parse_args()

    print("=== Rentiq Demo Reviews Tool ===")
    print("REMINDER: Back up Firestore before running --apply or --remove on production.")

    db = get_db()
    col = db.collection("reviews")

    if args.remove:
        snaps = list(col.where("isDemo", "==", True).stream())
        print(f"Found {len(snaps)} demo review(s) to remove.")
        for snap in snaps:
            col.document(snap.id).delete()
            print(f"[REMOVED] {snap.id}")
        print("Done.")
        return 0

    dry_run = not args.apply
    print(f"MODE: {'DRY-RUN (no writes)' if dry_run else 'APPLY (writing to Firestore)'}")
    now_iso = datetime.now(timezone.utc).isoformat()
    for rev in DEMO_REVIEWS:
        doc = {
            **rev,
            "isDemo": True,
            "status": "published",
            "createdAt": now_iso,
        }
        print(f"[{'WOULD UPSERT' if dry_run else 'UPSERTED'}] {rev['id']}: {rev['reviewerName']} ({rev['city']})")
        if not dry_run:
            col.document(rev["id"]).set(doc, merge=True)

    print("One-line remove command: python backend/tools/seed_demo_reviews.py --remove")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
