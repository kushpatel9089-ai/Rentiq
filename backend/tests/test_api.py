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
    assert r2.json()["email"] == "admin@rentiq.in"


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


def test_month_filter_notifications_profile_categories_products():
    # Month filter on dashboard & finance
    d_dec = client.get("/api/v1/dashboard/summary?range=30d&month=2026-12", headers=AUTH_HEADERS)
    assert d_dec.status_code == 200
    assert d_dec.json()["kpis"]["revenueGrowthMom"] == "Period: 2026-12"

    f_dec = client.get("/api/v1/finance/summary?month=2026-12", headers=AUTH_HEADERS)
    assert f_dec.status_code == 200

    # Notifications list & mark read
    ntf = client.get("/api/v1/notifications", headers=AUTH_HEADERS)
    assert ntf.status_code == 200
    assert ntf.json()["unreadCount"] >= 1
    nid = ntf.json()["items"][0]["id"]
    assert client.patch(f"/api/v1/notifications/{nid}/read", headers=AUTH_HEADERS).status_code == 200
    assert client.post("/api/v1/notifications/read-all", headers=AUTH_HEADERS).status_code == 200

    # Profile update
    prof = client.patch("/api/v1/auth/profile", headers=AUTH_HEADERS, json={"name": "Aarav Updated"})
    assert prof.status_code == 200
    assert prof.json()["name"] == "Aarav Updated"

    # Categories CRUD + delete protection when products exist
    cats = client.get("/api/v1/categories", headers=AUTH_HEADERS)
    assert cats.status_code == 200
    # cat_electronics has products -> must return 409
    del_in_use = client.delete("/api/v1/categories/cat_electronics", headers=AUTH_HEADERS)
    assert del_in_use.status_code == 409

    new_cat = client.post("/api/v1/categories", headers=AUTH_HEADERS, json={"name": "Audio Gear"})
    assert new_cat.status_code == 200
    cid = new_cat.json()["id"]
    assert client.patch(f"/api/v1/categories/{cid}", headers=AUTH_HEADERS, json={"status": "disabled"}).status_code == 200
    assert client.delete(f"/api/v1/categories/{cid}", headers=AUTH_HEADERS).status_code == 200

    # Products CRUD + sorting + pagination
    new_prod = client.post(
        "/api/v1/products",
        headers=AUTH_HEADERS,
        json={
            "title": "Rode Wireless Pro",
            "sku": "RLX-AUD-101",
            "categoryId": "cat_cameras",
            "categoryName": "Cameras",
            "pricePerDay": 399,
            "pricePerWeek": 2200,
            "pricePerMonth": 7500,
            "depositAmount": 3000,
            "stock": 4,
            "available": True,
        },
    )
    assert new_prod.status_code == 200
    pid = new_prod.json()["id"]
    assert client.get("/api/v1/products?sort=price_asc&page=1&limit=5", headers=AUTH_HEADERS).status_code == 200
    assert client.delete(f"/api/v1/products/{pid}", headers=AUTH_HEADERS).status_code == 200


def test_1000_records_pagination_and_speed():
    import time
    from app.services.store import store

    orig_users = list(store._memory["users"])
    orig_bookings = list(store._memory["bookings"])
    try:
        store._memory["users"] = [
            {
                "id": f"TST-{i}",
                "name": f"Load User {i}",
                "email": f"user{i}@rentlux.in",
                "phone": "+91 90000 00000",
                "city": "Ahmedabad",
                "kycStatus": "verified",
                "depositHeld": 5000,
                "trustScore": 90,
                "status": "active",
                "createdAt": "2026-12-01T10:00:00Z",
            }
            for i in range(1000)
        ]
        store._memory["bookings"] = [
            {
                "id": f"RLX-T{i}",
                "orderCode": f"#RLX-T{i}",
                "productTitle": "MacBook Pro M3",
                "userName": f"Load User {i}",
                "providerName": "Apex Luxury Rentals",
                "days": 3,
                "totalAmount": 5000,
                "escrowAmount": 5000,
                "stage": "in_use",
                "createdAt": "2026-12-01T10:00:00Z",
            }
            for i in range(1000)
        ]
        t0 = time.perf_counter()
        res = client.get("/api/v1/users?page=50&limit=10", headers=AUTH_HEADERS)
        dash = client.get("/api/v1/dashboard/summary?range=30d", headers=AUTH_HEADERS)
        ms = (time.perf_counter() - t0) * 1000
        assert res.status_code == 200
        assert len(res.json()["items"]) == 10
        assert res.json()["total"] == 1000
        assert res.json()["totalPages"] == 100
        assert dash.status_code == 200
        assert dash.json()["kpis"]["totalUsers"] == 1000
        assert ms < 500
    finally:
        store._memory["users"] = orig_users
        store._memory["bookings"] = orig_bookings


def test_suspend_unsuspend_force_logout_and_sessions():
    # Suspend + Unsuspend + Force Logout user
    s = client.post("/api/v1/users/USR-90412/suspend", headers=AUTH_HEADERS, json={"status": "suspended", "reason": "Test"})
    assert s.status_code == 200
    assert s.json()["status"] == "suspended"

    u = client.post("/api/v1/users/USR-90412/unsuspend", headers=AUTH_HEADERS, json={"status": "active", "reason": "Cleared"})
    assert u.status_code == 200
    assert u.json()["status"] == "active"

    fl = client.post("/api/v1/users/USR-90412/force-logout", headers=AUTH_HEADERS)
    assert fl.status_code == 200
    assert fl.json()["forcedLogout"] is True

    # Suspend + Unsuspend provider
    ps = client.post("/api/v1/providers/PRV-001/suspend", headers=AUTH_HEADERS, json={"status": "suspended", "reason": "Audit"})
    assert ps.status_code == 200
    assert ps.json()["status"] == "suspended"
    pu = client.post("/api/v1/providers/PRV-001/unsuspend", headers=AUTH_HEADERS, json={"status": "active", "reason": "OK"})
    assert pu.status_code == 200
    assert pu.json()["status"] == "live"

    # Admin sessions register, list, revoke
    reg = client.post("/api/v1/auth/sessions/register", headers=AUTH_HEADERS)
    assert reg.status_code == 200
    sid = reg.json()["id"]
    lst = client.get("/api/v1/auth/sessions", headers=AUTH_HEADERS)
    assert lst.status_code == 200
    assert any(x["id"] == sid for x in lst.json()["items"])
    rev = client.post(f"/api/v1/auth/sessions/{sid}/revoke", headers=AUTH_HEADERS)
    assert rev.status_code == 200

    # Products provider enrichment & filter
    prods = client.get("/api/v1/products?provider=PRV-001", headers=AUTH_HEADERS)
    assert prods.status_code == 200
    assert "providers" in prods.json()


def test_admin_session_ttl_revocation_and_autosort():
    from app.services.store import store

    # Register fresh session -> expiresAt present and heartbeat works
    reg = client.post("/api/v1/auth/sessions/register", headers=AUTH_HEADERS)
    assert reg.status_code == 200
    ses = reg.json()
    sid = ses["id"]
    assert "expiresAt" in ses
    hb = client.post(
        "/api/v1/auth/sessions/register",
        headers={**AUTH_HEADERS, "X-Session-Id": sid},
    )
    assert hb.status_code == 200

    # Expire the session -> protected endpoints and list_sessions must reject/omit it
    store.update_doc("admin_sessions", sid, {"expiresAt": "2020-01-01T00:00:00+00:00"})
    expired_list = client.get("/api/v1/auth/sessions", headers=AUTH_HEADERS)
    assert expired_list.status_code == 200
    assert all(x["id"] != sid for x in expired_list.json()["items"])

    expired_req = client.get(
        "/api/v1/dashboard/summary",
        headers={**AUTH_HEADERS, "X-Session-Id": sid},
    )
    assert expired_req.status_code == 401

    # Automatic sorting ignores client sortOrder; duplicate category name rejected (409)
    c_res = client.post(
        "/api/v1/categories",
        headers=AUTH_HEADERS,
        json={"name": "AutoSort Test Cat", "maxDailyRate": 500, "minDepositMultiplier": 2},
    )
    assert c_res.status_code == 200
    assert "sortOrder" not in c_res.json()
    dup_res = client.post(
        "/api/v1/categories",
        headers=AUTH_HEADERS,
        json={"name": "  autosort test cat  ", "maxDailyRate": 500, "minDepositMultiplier": 2},
    )
    assert dup_res.status_code == 409
    client.delete(f"/api/v1/categories/{c_res.json()['id']}", headers=AUTH_HEADERS)

    b_res = client.post(
        "/api/v1/admin/banners",
        headers=AUTH_HEADERS,
        json={"title": "AutoSort Banner", "imageUrl": "https://example.com/a.jpg", "sortOrder": 99},
    )
    assert b_res.status_code == 200
    assert "sortOrder" not in b_res.json()
    client.delete(f"/api/v1/admin/banners/{b_res.json()['id']}", headers=AUTH_HEADERS)

    f_res = client.post(
        "/api/v1/admin/faqs",
        headers=AUTH_HEADERS,
        json={"question": "How does auto sort work?", "answer": "Automatically assigned.", "sortOrder": 99},
    )
    assert f_res.status_code == 200
    assert "sortOrder" not in f_res.json()
    client.delete(f"/api/v1/admin/faqs/{f_res.json()['id']}", headers=AUTH_HEADERS)

    # Shared admin metadata endpoint omits 'flagged' from active dropdown list
    meta = client.get("/api/v1/config/admin-meta", headers=AUTH_HEADERS)
    assert meta.status_code == 200
    status_vals = [s["value"] for s in meta.json()["productStatuses"]]
    assert "flagged" not in status_vals
    assert meta.json()["legacyStatusLabels"]["flagged"] == "Under Review"

    # Recent Orders activity feed includes createdAt + orderCode
    act = client.get("/api/v1/dashboard/activity?filter=all&page=1&limit=5", headers=AUTH_HEADERS)
    assert act.status_code == 200
    if act.json()["items"]:
        first = act.json()["items"][0]
        assert "createdAt" in first
        assert "orderCode" in first


def test_session_security_headers_and_revocation():
    # API responses carry Cache-Control: no-store
    r = client.get("/api/v1/auth/sessions", headers=AUTH_HEADERS)
    assert r.status_code == 200
    assert "no-store" in r.headers.get("cache-control", "")
    assert r.json()["ttlMinutes"] == 720
    assert r.json()["idleTimeoutMinutes"] == 30

    # Unknown X-Session-Id is rejected with 401
    bad_sid = client.get(
        "/api/v1/dashboard/summary",
        headers={**AUTH_HEADERS, "X-Session-Id": "SES-DOES-NOT-EXIST"},
    )
    assert bad_sid.status_code == 401

    # Register stores OS metadata; revoking rejects next request with 401
    reg = client.post(
        "/api/v1/auth/sessions/register",
        headers={**AUTH_HEADERS, "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/130.0"},
    )
    assert reg.status_code == 200
    sid = reg.json()["id"]
    assert reg.json()["os"] == "Windows"
    rev = client.post(f"/api/v1/auth/sessions/{sid}/revoke", headers=AUTH_HEADERS)
    assert rev.status_code == 200
    after = client.get("/api/v1/dashboard/summary", headers={**AUTH_HEADERS, "X-Session-Id": sid})
    assert after.status_code == 401

    # Non-admin demo token is rejected with 403
    non_admin = client.get(
        "/api/v1/dashboard/summary",
        headers={"Authorization": "Bearer demo-user-token"},
    )
    assert non_admin.status_code == 403


def test_storage_signed_url_and_delete_endpoints():
    s = client.get("/api/v1/storage/signed-url?path=kyc/test/front.jpg", headers=AUTH_HEADERS)
    assert s.status_code == 200
    assert s.json()["url"]

    d = client.delete("/api/v1/storage/file?path=products/test/old.jpg", headers=AUTH_HEADERS)
    assert d.status_code == 200
    assert d.json()["deleted"] is True


def test_products_available_and_not_available_filter():
    from app.services.store import store

    created = store.create_doc(
        "products",
        {
            "title": "Unavailable Filter Check",
            "sku": "CHK-UNAVAIL-1",
            "pricePerDay": 299,
            "depositAmount": 1000,
            "stock": 2,
            "available": False,
            "status": "live",
        },
        doc_id="PRD-TEST-UNAVAIL",
    )
    try:
        r_all = client.get("/api/v1/products?limit=50", headers=AUTH_HEADERS)
        r_avail = client.get("/api/v1/products?status=available&limit=50", headers=AUTH_HEADERS)
        r_unavail = client.get("/api/v1/products?status=not_available&limit=50", headers=AUTH_HEADERS)
        assert r_all.status_code == 200
        assert r_avail.status_code == 200
        assert r_unavail.status_code == 200
        avail_ids = {p["id"] for p in r_avail.json()["items"]}
        unavail_ids = {p["id"] for p in r_unavail.json()["items"]}
        assert created["id"] not in avail_ids
        assert created["id"] in unavail_ids
        assert avail_ids.isdisjoint(unavail_ids)
    finally:
        store.delete_doc("products", created["id"])


def test_chart_ranges_and_pending_admin_actions_e2e():
    from app.services.store import store

    # 1. Chart ranges return exact expected bucket counts (7d=7, 30d=30, 1y=12)
    r7 = client.get("/api/v1/dashboard/summary?range=7d", headers=AUTH_HEADERS)
    r30 = client.get("/api/v1/dashboard/summary?range=30d", headers=AUTH_HEADERS)
    r1y = client.get("/api/v1/dashboard/summary?range=1y", headers=AUTH_HEADERS)
    assert r7.status_code == 200 and len(r7.json()["chart"]["labels"]) == 7
    assert r30.status_code == 200 and len(r30.json()["chart"]["labels"]) == 30
    assert r1y.status_code == 200 and len(r1y.json()["chart"]["labels"]) == 12

    actions = {a["id"]: a for a in r30.json()["pendingActions"]}
    assert "tab=kyc_queue" in actions["act_kyc"]["route"]
    assert "status=pending_review" in actions["act_flag"]["route"]
    assert "status=unresolved" in actions["act_disp"]["route"]
    assert "openBatch=1" in actions["act_pay"]["route"]

    # 2. Provider KYC approve & reject require complete GSTIN & bank details and write structured audit logs
    prv = store.create_doc(
        "providers",
        {"businessName": "Audit Test Rentals", "ownerName": "Test Owner", "kycStatus": "kyc_pending", "status": "pending"},
        doc_id="PRV-TEST-KYC",
    )
    try:
        # Incomplete provider details -> MUST return 400 on both approve & reject
        inc_app = client.post(f"/api/v1/providers/{prv['id']}/kyc-approve", headers=AUTH_HEADERS)
        assert inc_app.status_code == 400 and "Missing" in inc_app.json()["detail"]
        inc_rej = client.post(f"/api/v1/providers/{prv['id']}/kyc-reject", headers=AUTH_HEADERS, json={"reason": "Test"})
        assert inc_rej.status_code == 400 and "Missing" in inc_rej.json()["detail"]

        # Populate all required GSTIN & bank fields -> now approve/reject allowed
        store.update_doc(
            "providers",
            prv["id"],
            {
                "gstin": "24AAACR0000A1Z0",
                "bankAccount": {
                    "accountNumberMasked": "XXXXXXXXXXXX4949",
                    "bankName": "SBI",
                    "holderName": "Test Owner",
                    "ifscCode": "SBIN0073836",
                    "upiId": "test@upi",
                },
            },
        )
        rej_empty = client.post(f"/api/v1/providers/{prv['id']}/kyc-reject", headers=AUTH_HEADERS, json={"reason": ""})
        assert rej_empty.status_code == 400
        rej_ok = client.post(f"/api/v1/providers/{prv['id']}/kyc-reject", headers=AUTH_HEADERS, json={"reason": "Blurry GSTIN"})
        assert rej_ok.status_code == 200 and rej_ok.json()["kycStatus"] == "rejected"
        app_ok = client.post(f"/api/v1/providers/{prv['id']}/kyc-approve", headers=AUTH_HEADERS)
        assert app_ok.status_code == 200 and app_ok.json()["kycStatus"] == "gstin_verified"
        logs = store._memory.get("audit_logs", [])
        assert any(l.get("action") == "provider_kyc_approve" and l.get("docId") == prv["id"] and l.get("previousStatus") == "rejected" for l in logs)
    finally:
        store.delete_doc("providers", prv["id"])

    # 3. Listing review includes flagged under pending_review and writes audit logs
    prod = store.create_doc(
        "products",
        {"title": "Flagged Review Item", "sku": "FLG-1", "pricePerDay": 250, "depositAmount": 500, "status": "flagged"},
        doc_id="PRD-TEST-FLAG",
    )
    try:
        lst = client.get("/api/v1/products?status=pending_review&limit=50", headers=AUTH_HEADERS)
        assert any(p["id"] == prod["id"] for p in lst.json()["items"])
        ap = client.patch(f"/api/v1/admin/products/{prod['id']}/approve", headers=AUTH_HEADERS, json={"approved": True})
        assert ap.status_code == 200 and ap.json()["status"] == "live"
        logs = store._memory.get("audit_logs", [])
        assert any(l.get("action") == "listing_approve" and l.get("docId") == prod["id"] and l.get("previousStatus") == "flagged" for l in logs)
    finally:
        store.delete_doc("products", prod["id"])

    # 4. Dispute unresolved filter + resolve writes resolvedBy/resolvedAt/audit
    disp = store.create_doc(
        "disputes",
        {"orderCode": "#TEST-DISP", "productTitle": "Camera", "userName": "U", "providerName": "P", "reason": "Late", "claimAmount": 500, "escrowHeld": 1000, "status": "investigating"},
        doc_id="DSP-TEST-1",
    )
    try:
        unres = client.get("/api/v1/disputes?status=unresolved&limit=50", headers=AUTH_HEADERS)
        assert any(d["id"] == disp["id"] for d in unres.json()["items"])
        res = client.patch(
            f"/api/v1/disputes/{disp['id']}/resolve",
            headers=AUTH_HEADERS,
            json={"status": "resolved", "resolution": "Partial refund settled.", "refundAmount": 250},
        )
        assert res.status_code == 200 and res.json()["status"] == "resolved" and res.json().get("resolvedAt")
    finally:
        store.delete_doc("disputes", disp["id"])

    # 5. Payout batch verification, duplicate-approval prevention, and never prematurely completed
    tx = store.create_doc(
        "transactions",
        {
            "refCode": "TX-PAY-TEST",
            "type": "provider_payout",
            "recipientName": "Test Provider",
            "orderCode": "#TEST-ORD",
            "netAmount": 1200,
            "status": "ready",
        },
        doc_id="TX-TEST-PAY-1",
    )
    try:
        batch = client.get("/api/v1/finance/pending-batch", headers=AUTH_HEADERS)
        assert batch.status_code == 200
        assert any(x["id"] == tx["id"] and x["eligible"] is True for x in batch.json()["items"])

        ap1 = client.post(f"/api/v1/finance/payouts/{tx['id']}/approve", headers=AUTH_HEADERS)
        assert ap1.status_code == 200
        assert ap1.json()["status"] == "approved_processing"
        assert ap1.json()["settlementStatus"] == "awaiting_gateway_settlement"
        assert len(ap1.json().get("payoutHistory", [])) == 1

        # Second approval attempt MUST be rejected (409)
        ap2 = client.post(f"/api/v1/finance/payouts/{tx['id']}/approve", headers=AUTH_HEADERS)
        assert ap2.status_code == 409
    finally:
        store.delete_doc("transactions", tx["id"])


def test_one_time_kyc_mandatory_images_and_user_sort():
    from app.services.store import store

    # Sorting options work cleanly
    r_name = client.get("/api/v1/users?sort=name&limit=5", headers=AUTH_HEADERS)
    r_dep = client.get("/api/v1/users?sort=deposit&limit=5", headers=AUTH_HEADERS)
    assert r_name.status_code == 200 and r_dep.status_code == 200
    names = [u["name"].lower() for u in r_name.json()["items"]]
    assert names == sorted(names)

    # One-time KYC enforcement & mandatory images
    user_id = "USR-90412"
    user_headers = {"Authorization": "Bearer demo-user-token"}
    orig_user = dict(store.get_doc("users", user_id) or {})
    try:
        store.update_doc(
            "users",
            user_id,
            {"kycStatus": "not_submitted", "kycSubmittedOnce": False, "kycHistory": [], "kycSubmittedAt": ""},
        )
        # Missing/whitespace storage path rejected
        bad = client.post(
            "/api/v1/kyc/submit",
            headers=user_headers,
            json={
                "aadhaarLast4": "1234",
                "frontStoragePath": "   ",
                "selfieStoragePath": f"kyc/{user_id}/selfie.jpg",
            },
        )
        assert bad.status_code in (400, 422)

        # First valid submission succeeds and writes history + flag
        ok1 = client.post(
            "/api/v1/kyc/submit",
            headers=user_headers,
            json={
                "aadhaarLast4": "1234",
                "frontStoragePath": f"kyc/{user_id}/front.jpg",
                "selfieStoragePath": f"kyc/{user_id}/selfie.jpg",
            },
        )
        assert ok1.status_code == 200
        assert ok1.json()["kycSubmittedOnce"] is True
        doc_after = store.get_doc("users", user_id)
        assert len(doc_after.get("kycHistory", [])) == 1

        # Second submission while pending MUST return 409
        dup = client.post(
            "/api/v1/kyc/submit",
            headers=user_headers,
            json={
                "aadhaarLast4": "5678",
                "frontStoragePath": f"kyc/{user_id}/front2.jpg",
                "selfieStoragePath": f"kyc/{user_id}/selfie2.jpg",
            },
        )
        assert dup.status_code == 409

        # Admin approves -> verified & permanently locked
        apr = client.patch(
            f"/api/v1/admin/kyc/{user_id}",
            headers=AUTH_HEADERS,
            json={"target": "user", "approved": True},
        )
        assert apr.status_code == 200 and apr.json()["kycStatus"] == "verified"
        assert len(apr.json().get("kycHistory", [])) == 2

        # Re-submitting after verified returns 403
        resub = client.post(
            "/api/v1/kyc/submit",
            headers=user_headers,
            json={
                "aadhaarLast4": "9999",
                "frontStoragePath": f"kyc/{user_id}/front3.jpg",
                "selfieStoragePath": f"kyc/{user_id}/selfie3.jpg",
            },
        )
        assert resub.status_code == 403

        # Re-deciding already verified KYC returns 409
        redec = client.patch(
            f"/api/v1/admin/kyc/{user_id}",
            headers=AUTH_HEADERS,
            json={"target": "user", "approved": False, "reason": "Try override"},
        )
        assert redec.status_code == 409
    finally:
        store.set_doc("users", user_id, orig_user, merge=False)
