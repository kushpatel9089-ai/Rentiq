import os
os.environ["DEMO_MODE"] = "true"

from fastapi.testclient import TestClient
from app.main import app

client = TestClient(app)
AUTH_HEADERS = {"Authorization": "Bearer demo-admin-token"}


def test_health():
    r = client.get("/health")
    assert r.status_code == 200
    assert r.json()["status"] == "ok"


def test_auth_required():
    r = client.get("/api/v1/users")
    assert r.status_code == 401


def test_auth_verify_and_me():
    r = client.post("/api/v1/auth/verify", headers=AUTH_HEADERS)
    assert r.status_code == 200
    assert r.json()["authenticated"] is True
    assert r.json()["role"] == "super_admin"

    r2 = client.get("/api/v1/auth/me", headers=AUTH_HEADERS)
    assert r2.status_code == 200
    assert r2.json()["email"] == "aarav.shah@rentlux.in"


def test_dashboard():
    for rng in ("7d", "30d", "1y"):
        r = client.get(f"/api/v1/dashboard/summary?range={rng}", headers=AUTH_HEADERS)
        assert r.status_code == 200
        assert "kpis" in r.json()
        assert "chart" in r.json()

    r2 = client.get("/api/v1/dashboard/activity?filter=all", headers=AUTH_HEADERS)
    assert r2.status_code == 200
    assert len(r2.json()["items"]) >= 1


def test_users_crud_and_export():
    r = client.get("/api/v1/users", headers=AUTH_HEADERS)
    assert r.status_code == 200
    assert len(r.json()["items"]) >= 5

    created = client.post(
        "/api/v1/users",
        headers=AUTH_HEADERS,
        json={"name": "Test User", "email": "test@rentlux.in", "phone": "+91 90000 00000", "city": "Pune"},
    )
    assert created.status_code == 200
    uid = created.json()["id"]

    adj = client.post(
        f"/api/v1/users/{uid}/deposit-adjust",
        headers=AUTH_HEADERS,
        json={"action": "adjust", "amount": 7500},
    )
    assert adj.status_code == 200
    assert adj.json()["depositHeld"] == 7500

    csv_res = client.get("/api/v1/users/export", headers=AUTH_HEADERS)
    assert csv_res.status_code == 200
    assert "text/csv" in csv_res.headers["content-type"]


def test_providers_and_listings():
    r = client.get("/api/v1/providers", headers=AUTH_HEADERS)
    assert r.status_code == 200
    assert len(r.json()["items"]) >= 5

    r2 = client.get("/api/v1/products", headers=AUTH_HEADERS)
    assert r2.status_code == 200
    assert len(r2.json()["items"]) >= 4


def test_bookings_and_overrides():
    r = client.get("/api/v1/bookings", headers=AUTH_HEADERS)
    assert r.status_code == 200
    bid = r.json()["items"][0]["id"]

    ov = client.post(
        f"/api/v1/bookings/{bid}/override",
        headers=AUTH_HEADERS,
        json={"action": "extend_dates", "extendDays": 2},
    )
    assert ov.status_code == 200


def test_finance_and_disputes_and_settings():
    fin = client.get("/api/v1/finance/summary", headers=AUTH_HEADERS)
    assert fin.status_code == 200

    txs = client.get("/api/v1/finance/transactions", headers=AUTH_HEADERS)
    assert txs.status_code == 200

    disp = client.get("/api/v1/disputes", headers=AUTH_HEADERS)
    assert disp.status_code == 200

    st = client.get("/api/v1/settings", headers=AUTH_HEADERS)
    assert st.status_code == 200

    bc = client.post(
        "/api/v1/notifications/broadcast",
        headers=AUTH_HEADERS,
        json={"audience": "all_users", "title": "Test", "body": "Hello RentLux", "channels": {"push": True}},
    )
    assert bc.status_code == 200
