import os
import time
from datetime import datetime, timezone
from unittest.mock import MagicMock, patch

import pytest

os.environ["DEMO_MODE"] = "true"

from fastapi.testclient import TestClient
from app.main import app
from app.services.store import (
    DataStore,
    _apply_dotted_updates,
    _is_plain_value,
    store,
)

AUTH_HEADERS = {"Authorization": "Bearer demo-admin-token"}


class _QuotaError(Exception):
    pass


class ResourceExhausted(Exception):
    pass


def test_per_collection_ttl_and_plain_dotted_updates():
    ds = DataStore()
    assert ds._ttl_for_key("col:settings:all:none") == 600.0
    assert ds._ttl_for_key("doc:categories:cat1") == 600.0
    assert ds._ttl_for_key("col:products:all:none") == 300.0
    assert ds._ttl_for_key("col:bookings:all:none") == 120.0
    assert ds._ttl_for_key("col:custom_unknown:all:none") == 300.0

    merged = _apply_dotted_updates(
        {"id": "p1", "controls": {"storefrontLive": True, "payoutsEnabled": False}},
        {"controls.payoutsEnabled": True, "status": "live"},
    )
    assert merged["controls"] == {"storefrontLive": True, "payoutsEnabled": True}
    assert merged["status"] == "live"

    assert _is_plain_value({"a": 1, "b": ["x", True, None, 2.5]}) is True
    assert _is_plain_value({"count": object()}) is False


def test_stale_fallback_serves_non_auth_but_blocks_auth_collections():
    ds = DataStore()
    with patch.object(type(ds), "is_demo", new_callable=lambda: property(lambda self: False)):
        ds._set_cached("col:products:all:none", [{"id": "P1", "title": "Camera"}])
        ds._set_cached("doc:admins:A1", {"id": "A1", "status": "active"})
        ds._set_cached("doc:admin_sessions:S1", {"id": "S1", "revoked": False})

        # Expire hot cache only
        expired_ts = time.monotonic() - 1000.0
        ds._cache["col:products:all:none"] = (expired_ts, [{"id": "P1", "title": "Camera"}])
        ds._cache["doc:admins:A1"] = (expired_ts, {"id": "A1", "status": "active"})
        ds._cache["doc:admin_sessions:S1"] = (expired_ts, {"id": "S1", "revoked": False})

        mock_db = MagicMock()
        mock_db.collection.return_value.stream.side_effect = ResourceExhausted("429 Quota exceeded.")
        mock_db.collection.return_value.document.return_value.get.side_effect = ResourceExhausted("429 Quota exceeded.")

        with patch("app.services.store.get_db", return_value=mock_db):
            from app.services.store import FirestoreQuotaExceededError

            # Non-auth collection falls back to stale cache on quota error
            assert ds.list_collection("products") == [{"id": "P1", "title": "Camera"}]
            # Auth/session collections never serve stale cached state and fast-fail via circuit breaker
            with pytest.raises(FirestoreQuotaExceededError):
                ds.get_doc("admins", "A1")
            with pytest.raises(FirestoreQuotaExceededError):
                ds.get_doc("admin_sessions", "S1")

        # Invalidating prefix clears both hot and stale caches
        ds.invalidate_cache("col:products")
        assert ds._get_stale("col:products:all:none") is None


def test_update_doc_avoids_second_get_for_plain_updates():
    ds = DataStore()
    with patch.object(type(ds), "is_demo", new_callable=lambda: property(lambda self: False)):
        snap = MagicMock()
        snap.exists = True
        snap.id = "PRV-1"
        snap.to_dict.return_value = {"id": "PRV-1", "status": "live", "controls": {"payoutsEnabled": False}}

        ref = MagicMock()
        ref.get.return_value = snap
        mock_db = MagicMock()
        mock_db.collection.return_value.document.return_value = ref

        with patch("app.services.store.get_db", return_value=mock_db):
            res = ds.update_doc("providers", "PRV-1", {"controls.payoutsEnabled": True})

        assert ref.get.call_count == 1
        ref.update.assert_called_once_with({"controls.payoutsEnabled": True})
        assert res["controls"]["payoutsEnabled"] is True


def test_register_session_skips_redundant_write_within_15m():
    client = TestClient(app)
    sid = "SES-QUOTATEST"
    now_str = datetime.now(timezone.utc).isoformat()
    store.create_doc(
        "admin_sessions",
        {
            "id": sid,
            "uid": "admin_01",
            "email": "admin@rentiq.in",
            "name": "Aarav Shah",
            "device": "Desktop",
            "browser": "Browser",
            "os": "Unknown",
            "ip": "testclient",
            "createdAt": now_str,
            "lastActiveAt": now_str,
            "revoked": False,
        },
        doc_id=sid,
    )
    with patch.object(store, "update_doc") as mock_update:
        r = client.post(
            "/api/v1/auth/sessions/register",
            headers={**AUTH_HEADERS, "X-Session-Id": sid},
        )
        assert r.status_code == 200
        mock_update.assert_not_called()
    store.delete_doc("admin_sessions", sid)


def test_list_collection_order_and_limit_demo():
    ds = DataStore()
    ds._memory = {
        "notifications": [
            {"id": "N1", "createdAt": "2026-01-01T00:00:00+00:00"},
            {"id": "N3", "createdAt": "2026-01-03T00:00:00+00:00"},
            {"id": "N2", "createdAt": "2026-01-02T00:00:00+00:00"},
        ]
    }
    top2 = ds.list_collection("notifications", limit=2, order_by_desc="createdAt")
    assert [x["id"] for x in top2] == ["N3", "N2"]


def test_notifications_and_settings_endpoints():
    client = TestClient(app)
    r_notif = client.get("/api/v1/notifications", headers=AUTH_HEADERS)
    assert r_notif.status_code == 200
    assert "items" in r_notif.json()
    r_set = client.get("/api/v1/settings", headers=AUTH_HEADERS)
    assert r_set.status_code == 200
    assert len(r_set.json()["auditLogs"]) <= 20


def test_quota_circuit_breaker_short_circuits_and_sets_retry_after():
    from app.services.store import FirestoreQuotaExceededError

    ds = DataStore()
    with patch.object(type(ds), "is_demo", new_callable=lambda: property(lambda self: False)):
        mock_db = MagicMock()
        mock_db.collection.return_value.stream.side_effect = ResourceExhausted("429 Quota exceeded.")
        with patch("app.services.store.get_db", return_value=mock_db):
            # First call hits Firestore and trips circuit breaker
            with pytest.raises(FirestoreQuotaExceededError) as exc1:
                ds.list_collection("products")
            assert exc1.value.retry_after_seconds >= 60
            assert mock_db.collection.call_count == 1

            # Second call while circuit is open must NOT touch Firestore again
            with pytest.raises(FirestoreQuotaExceededError):
                ds.list_collection("users")
            assert mock_db.collection.call_count == 1

            # Once cooldown elapses and Firestore succeeds, circuit resets cleanly
            ds._quota_open_until = 0.0
            mock_db.collection.return_value.stream.side_effect = None
            doc = MagicMock()
            doc.id = "P1"
            doc.to_dict.return_value = {"title": "Recovered"}
            mock_db.collection.return_value.stream.return_value = [doc]
            assert ds.list_collection("products") == [{"id": "P1", "title": "Recovered"}]
            assert ds._quota_failures == 0
            assert ds.quota_retry_after_seconds() == 0

    client = TestClient(app, raise_server_exceptions=False)
    with patch("app.routers.users.store.list_collection", side_effect=FirestoreQuotaExceededError(retry_after_seconds=180)):
        r = client.get("/api/v1/users", headers=AUTH_HEADERS)
        assert r.status_code == 503
        assert r.headers.get("Retry-After") == "180"
        assert "quota" in r.json()["detail"].lower()
