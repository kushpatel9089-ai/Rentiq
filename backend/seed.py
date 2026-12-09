"""Seed Firestore with initial RentLux Admin collections and optionally set an admin custom claim.

Usage:
    python seed.py --admin-email aarav.shah@rentlux.in
"""
import argparse
from dotenv import load_dotenv

load_dotenv()

from app.core.firebase import get_auth, get_db  # noqa: E402
from app.services.store import DEFAULT_SEED  # noqa: E402


def seed_firestore(admin_email: str = "", admin_password: str = "") -> None:
    db = get_db()

    for collection_name, records in DEFAULT_SEED.items():
        if collection_name == "settings":
            for doc_id, data in records.items():
                db.collection("settings").document(doc_id).set(data, merge=True)
            print("Seeded settings/global")
            continue

        for item in records:
            doc_id = item["id"]
            db.collection(collection_name).document(doc_id).set(item, merge=True)
        print(f"Seeded {len(records)} docs into {collection_name}")

    if admin_email:
        auth = get_auth()
        try:
            user = auth.get_user_by_email(admin_email)
        except auth.UserNotFoundError:
            if not admin_password:
                raise SystemExit(
                    f"User '{admin_email}' does not exist in Firebase Auth yet. "
                    f"Create it in Firebase Console -> Authentication, or re-run with --admin-password <password>."
                )
            user = auth.create_user(email=admin_email, password=admin_password, display_name="Super Admin")
            print(f"Created Firebase Auth user {admin_email} (uid={user.uid})")

        auth.set_custom_user_claims(user.uid, {"role": "super_admin"})
        print(f"Granted super_admin claim to {admin_email} (uid={user.uid})")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description="Seed RentLux Firestore database")
    parser.add_argument("--admin-email", default="", help="Firebase Auth email to grant super_admin role")
    parser.add_argument("--admin-password", default="", help="Password if creating the admin user for the first time")
    args = parser.parse_args()
    seed_firestore(args.admin_email, args.admin_password)
