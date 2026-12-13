import json
import os
import threading
from typing import Optional

import firebase_admin
from firebase_admin import app_check, auth, credentials, firestore, messaging

from app.core.config import get_settings

_firebase_app: Optional[firebase_admin.App] = None
_db_client = None
_init_lock = threading.Lock()


def init_firebase() -> Optional[firebase_admin.App]:
    """Initialize Firebase Admin SDK once (thread-safe) using service account path or JSON."""
    global _firebase_app
    if _firebase_app is not None:
        return _firebase_app

    with _init_lock:
        if _firebase_app is not None:
            return _firebase_app

        settings = get_settings()
        if settings.demo_mode:
            return None

        if firebase_admin._apps:
            _firebase_app = firebase_admin.get_app()
            return _firebase_app

        cred = None
        raw_json = (
            settings.firebase_service_account_json
            or os.getenv("FIREBASE_SERVICE_ACCOUNT_JSON", "")
        ).strip()
        if raw_json:
            info = json.loads(raw_json)
            if isinstance(info.get("private_key"), str):
                info["private_key"] = info["private_key"].replace("\\n", "\n")
            cred = credentials.Certificate(info)
        elif settings.firebase_service_account_path and os.path.exists(
            settings.firebase_service_account_path
        ):
            cred = credentials.Certificate(settings.firebase_service_account_path)

        if cred is None:
            raise RuntimeError(
                "Firebase service account credentials are not configured "
                "(set FIREBASE_SERVICE_ACCOUNT_JSON or FIREBASE_SERVICE_ACCOUNT_PATH)."
            )

        options = {}
        if settings.firebase_project_id:
            options["projectId"] = settings.firebase_project_id

        _firebase_app = firebase_admin.initialize_app(cred, options or None)
        return _firebase_app


def get_db():
    global _db_client
    init_firebase()
    if _db_client is None:
        _db_client = firestore.client()
    return _db_client


def get_auth():
    init_firebase()
    return auth


def get_messaging():
    init_firebase()
    return messaging


def get_app_check():
    init_firebase()
    return app_check
