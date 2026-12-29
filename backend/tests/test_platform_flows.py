import hashlib
import hmac
import json
import os
from datetime import datetime, timedelta, timezone

os.environ["DEMO_MODE"] = "true"
os.environ["RAZORPAY_KEY_ID"] = "rzp_test_demo123"
os.environ["RAZORPAY_KEY_SECRET"] = "rzp_secret_demo456"
os.environ["RAZORPAY_WEBHOOK_SECRET"] = "whsec_demo789"

from app.core.config import get_settings  # noqa: E402
get_settings.cache_clear()

from fastapi.testclient import TestClient  # noqa: E402
from app.main import app  # noqa: E402
from app.services.pricing_service import calculate_booking_quote, dates_overlap  # noqa: E402
from app.services.store import store  # noqa: E402

client = TestClient(app)
ADMIN_HEADERS = {"Authorization": "Bearer demo-admin-token"}
USER_HEADERS = {"Authorization": "Bearer demo-user-token"}
PROVIDER_HEADERS = {"Authorization": "Bearer demo-provider-token"}


def test_pricing_calculation_and_date_overlap():
    product = {
        "pricePerDay": 500,
        "pricePerWeek": 2990,
        "pricePerMonth": 10990,
        "depositAmount": 5000,
    }
    quote = calculate_booking_quote(
        product=product,
        plan_type="days",
        start_date_iso="2026-12-20",
        end_date_iso="2026-12-23",
        quantity=1,
        gst_rate_pct=18,
        commission_pct=12,
    )
    assert quote["days"] == 3
    assert quote["subtotal"] == 1500
    assert quote["escrowAmount"] == 5000
    assert quote["totalAmount"] == 6500
    assert quote["platformCommission"] == 180
    assert quote["netRentalPayout"] == 1320

    # Same-day end date (end == start) is rejected because minimum rental is 1 day.
    try:
        calculate_booking_quote(
            product=product,
            plan_type="days",
            start_date_iso="2026-12-20",
            end_date_iso="2026-12-20",
            quantity=1,
        )
        raise AssertionError("Same-day booking should fail minimum 1-day check")
    except ValueError:
        pass

    assert dates_overlap("2026-12-12", "2026-12-15", "2026-12-14", "2026-12-17") is True
    assert dates_overlap("2026-12-12", "2026-12-15", "2026-12-16", "2026-12-18") is False


def test_otp_flow_and_attempt_cap():
    res = client.post(
        "/api/v1/auth/send-otp",
        json={"email": "otp_test@rentiq.in", "role": "user"},
    )
    assert res.status_code == 200
    otp = res.json()["demoOtp"]
    assert len(otp) == 5

    bad = client.post(
        "/api/v1/auth/verify-otp",
        json={"email": "otp_test@rentiq.in", "otp": "00000" if otp != "00000" else "99999", "role": "user"},
    )
    assert bad.status_code == 400

    ok = client.post(
        "/api/v1/auth/verify-otp",
        json={
            "email": "otp_test@rentiq.in",
            "otp": otp,
            "role": "user",
            "registration": {"fullName": "OTP Tester", "phone": "9876543210"},
        },
    )
    assert ok.status_code == 200
    assert ok.json()["customToken"] == "demo-user-token"


def test_booking_transaction_double_booking_and_settlement():
    # Create clean product with stock=1
    prod_res = client.post(
        "/api/v1/provider/products",
        headers=PROVIDER_HEADERS,
        json={
            "title": "Test Cinema Camera",
            "categoryId": "cat_cameras",
            "categoryName": "Cameras",
            "pricePerDay": 1000,
            "depositAmount": 4000,
            "stock": 1,
            "instantBooking": True,
            "images": ["https://example.com/cam.jpg"],
        },
    )
    assert prod_res.status_code == 200
    pid = prod_res.json()["id"]

    # Admin approves product
    app_res = client.patch(
        f"/api/v1/admin/products/{pid}/approve",
        headers=ADMIN_HEADERS,
        json={"approved": True},
    )
    assert app_res.status_code == 200
    assert app_res.json()["status"] == "live"

    # First booking succeeds (3 days: Jan 10 -> Jan 13)
    b1 = client.post(
        "/api/v1/bookings",
        headers=USER_HEADERS,
        json={
            "productId": pid,
            "planType": "days",
            "startDate": "2027-01-10",
            "endDate": "2027-01-13",
            "quantity": 1,
            "paymentMethod": "upi",
            "addressSnapshot": {"name": "Farhan", "city": "Ahmedabad", "area": "Vijaynagar"},
        },
    )
    assert b1.status_code == 201
    bid = b1.json()["id"]
    # 3000 rental + 3% default userServiceFee (90) + 4000 escrow = 7090
    assert b1.json()["totalAmount"] == 7090

    # Overlapping double booking rejected (409)
    b2 = client.post(
        "/api/v1/bookings",
        headers=USER_HEADERS,
        json={
            "productId": pid,
            "planType": "days",
            "startDate": "2027-01-11",
            "endDate": "2027-01-13",
            "quantity": 1,
            "paymentMethod": "upi",
            "addressSnapshot": {"name": "Farhan", "city": "Ahmedabad"},
        },
    )
    assert b2.status_code == 409

    # Complete return credits provider wallet & creates invoice
    ret = client.patch(
        f"/api/v1/bookings/{bid}/status",
        headers=PROVIDER_HEADERS,
        json={"action": "complete_return", "returnCondition": "good", "damageDeduction": 0},
    )
    assert ret.status_code == 200
    assert ret.json()["stage"] == "completed"
    wallet = store.get_doc("wallets", "PRV-001")
    assert wallet is not None and wallet["availableBalance"] >= 2640

    inv = client.get(f"/api/v1/invoices/{bid}", headers=USER_HEADERS)
    assert inv.status_code == 200
    assert inv.json()["invoiceNumber"].startswith("INV-")

    # Verified renter can submit review once
    rev = client.post(
        "/api/v1/reviews",
        headers=USER_HEADERS,
        json={"bookingId": bid, "rating": 5.0, "tags": ["Clean"], "comment": "Excellent camera kit!"},
    )
    assert rev.status_code == 200


def test_withdrawal_validation_and_admin_refund_on_failure():
    # Ensure missing bank details returns 400
    orig_bank = (store.get_doc("providers", "PRV-001") or {}).get("bankAccount")
    store.update_doc("providers", "PRV-001", {"bankAccount": {}})
    missing_bank = client.post(
        "/api/v1/withdrawals",
        headers=PROVIDER_HEADERS,
        json={"amount": 1000, "destinationKind": "bank"},
    )
    assert missing_bank.status_code == 400

    # Configure valid bank account details
    store.update_doc(
        "providers",
        "PRV-001",
        {
            "bankAccount": {
                "bankName": "HDFC Bank",
                "holderName": "Aarav Shah",
                "accountLast4": "1234",
                "ifscCode": "HDFC0001234",
                "upiId": "aarav@okhdfcbank",
            }
        },
    )

    # Ensure wallet has funds & below min fails
    low = client.post(
        "/api/v1/withdrawals",
        headers=PROVIDER_HEADERS,
        json={"amount": 100, "destinationKind": "upi"},
    )
    assert low.status_code == 400

    wallet_before = store.get_doc("wallets", "PRV-001")["availableBalance"]
    ok = client.post(
        "/api/v1/withdrawals",
        headers=PROVIDER_HEADERS,
        json={"amount": 1000, "destinationKind": "bank"},
    )
    assert ok.status_code == 200
    wid = ok.json()["id"]
    assert store.get_doc("wallets", "PRV-001")["availableBalance"] == wallet_before - 1000

    # Admin marking failed refunds balance automatically
    fail_res = client.patch(
        f"/api/v1/admin/withdrawals/{wid}",
        headers=ADMIN_HEADERS,
        json={"status": "failed", "failureReason": "IFSC mismatch"},
    )
    assert fail_res.status_code == 200
    if orig_bank is not None:
        store.update_doc("providers", "PRV-001", {"bankAccount": orig_bank})
    assert store.get_doc("wallets", "PRV-001")["availableBalance"] == wallet_before


def test_withdrawal_completed_status_is_permanent():
    orig_bank = (store.get_doc("providers", "PRV-001") or {}).get("bankAccount")
    store.update_doc(
        "providers",
        "PRV-001",
        {
            "bankAccount": {
                "bankName": "HDFC Bank",
                "holderName": "Aarav Shah",
                "accountLast4": "1234",
                "ifscCode": "HDFC0001234",
                "upiId": "aarav@okhdfcbank",
            }
        },
    )
    wallet = store.get_doc("wallets", "PRV-001") or {"availableBalance": 0, "totalWithdrawn": 0}
    if int(wallet.get("availableBalance", 0)) < 1000:
        store.set_doc(
            "wallets",
            "PRV-001",
            {**wallet, "availableBalance": 5000},
            merge=True,
        )
    wallet_before = int(store.get_doc("wallets", "PRV-001")["availableBalance"])

    created = client.post(
        "/api/v1/withdrawals",
        headers=PROVIDER_HEADERS,
        json={"amount": 1000, "destinationKind": "upi"},
    )
    assert created.status_code == 200
    wid = created.json()["id"]

    # Step 1: pending -> failed (refunds wallet once)
    to_failed = client.patch(
        f"/api/v1/admin/withdrawals/{wid}",
        headers=ADMIN_HEADERS,
        json={"status": "failed", "failureReason": "Temporary bank error"},
    )
    assert to_failed.status_code == 200
    assert to_failed.json()["status"] == "failed"
    assert int(store.get_doc("wallets", "PRV-001")["availableBalance"]) == wallet_before

    # Step 2: failed -> completed (allowed, clears failureReason)
    to_completed = client.patch(
        f"/api/v1/admin/withdrawals/{wid}",
        headers=ADMIN_HEADERS,
        json={"status": "completed"},
    )
    assert to_completed.status_code == 200
    assert to_completed.json()["status"] == "completed"
    assert to_completed.json()["failureReason"] == ""

    # Step 3: any subsequent change from completed is permanently rejected with 409
    for attempted in ("failed", "processing", "completed"):
        res = client.patch(
            f"/api/v1/admin/withdrawals/{wid}",
            headers=ADMIN_HEADERS,
            json={"status": attempted, "failureReason": "Should be blocked"},
        )
        assert res.status_code == 409
        assert store.get_doc("withdrawals", wid)["status"] == "completed"

    # Wallet balance must not have been refunded again
    assert int(store.get_doc("wallets", "PRV-001")["availableBalance"]) == wallet_before
    if orig_bank is not None:
        store.update_doc("providers", "PRV-001", {"bankAccount": orig_bank})


def test_maintenance_mode_blocks_new_actions_but_allows_callbacks_and_admin():
    # Non-admin users cannot toggle maintenance mode (403)
    user_try = client.patch(
        "/api/v1/settings/controls",
        headers=USER_HEADERS,
        json={"emergencyMaintenance": True},
    )
    assert user_try.status_code == 403

    # Admin enables maintenance mode with a custom message
    custom_msg = "Upgrading Rentiq servers. Back in 15 minutes!"
    on_res = client.patch(
        "/api/v1/settings/controls",
        headers=ADMIN_HEADERS,
        json={"emergencyMaintenance": True, "maintenanceMessage": custom_msg},
    )
    assert on_res.status_code == 200
    pub_cfg = store.get_doc("app_config", "public") or {}
    assert pub_cfg.get("emergencyMaintenance") is True
    assert pub_cfg.get("maintenanceMessage") == custom_msg

    try:
        # New booking is blocked (503 with admin message)
        b_res = client.post(
            "/api/v1/bookings",
            headers=USER_HEADERS,
            json={
                "productId": "nonexistent_ok",
                "planType": "days",
                "startDate": "2027-02-10",
                "endDate": "2027-02-12",
                "quantity": 1,
                "paymentMethod": "upi",
                "addressSnapshot": {"name": "Farhan", "city": "Ahmedabad"},
            },
        )
        assert b_res.status_code == 503
        assert custom_msg in b_res.json()["detail"]

        # New payment order creation is blocked (503)
        pay_res = client.post(
            "/api/v1/payments/create-order",
            headers=USER_HEADERS,
            json={"bookingId": "RLX-1234"},
        )
        assert pay_res.status_code == 503
        assert custom_msg in pay_res.json()["detail"]

        # Provider withdrawal request is blocked (503)
        wd_res = client.post(
            "/api/v1/withdrawals",
            headers=PROVIDER_HEADERS,
            json={"amount": 1000, "destinationKind": "upi"},
        )
        assert wd_res.status_code == 503
        assert custom_msg in wd_res.json()["detail"]

        # Extending an existing booking as a regular renter is blocked (503)
        seeded = store.create_doc(
            "bookings",
            {
                "id": "RLX-MNT-1",
                "userId": "USR-90412",
                "providerId": "PRV-001",
                "productId": "PRD-1",
                "stage": "active",
                "startDateIso": "2027-02-01",
                "endDateIso": "2027-02-03",
            },
            doc_id="RLX-MNT-1",
        )
        ext_res = client.post(
            f"/api/v1/bookings/{seeded['id']}/extend",
            headers=USER_HEADERS,
            json={"newEndDate": "2027-02-06"},
        )
        assert ext_res.status_code == 503
        assert custom_msg in ext_res.json()["detail"]

        # Signed Razorpay payment webhook MUST still succeed during maintenance
        payload_bytes = json.dumps({"event": "ping"}).encode("utf-8")
        sig = hmac.new(b"whsec_demo789", payload_bytes, hashlib.sha256).hexdigest()
        wh_res = client.post(
            "/api/v1/payments/webhook",
            content=payload_bytes,
            headers={"X-Razorpay-Signature": sig},
        )
        assert wh_res.status_code == 200
        assert wh_res.json()["received"] is True
    finally:
        # Admin can always turn maintenance mode back OFF
        off_res = client.patch(
            "/api/v1/settings/controls",
            headers=ADMIN_HEADERS,
            json={"emergencyMaintenance": False},
        )
        assert off_res.status_code == 200
        assert (store.get_doc("app_config", "public") or {}).get("emergencyMaintenance") is False


def test_targeted_notification_audience_and_city_filtering():
    store.set_doc(
        "users",
        "USR-CITY-AHD",
        {"id": "USR-CITY-AHD", "name": "Ahm Renter", "role": "user", "city": "Ahmedabad"},
        merge=True,
    )
    store.set_doc(
        "users",
        "USR-CITY-SRT",
        {"id": "USR-CITY-SRT", "name": "Sur Renter", "role": "user", "city": "Surat"},
        merge=True,
    )
    store.set_doc(
        "providers",
        "PRV-CITY-MUM",
        {"id": "PRV-CITY-MUM", "businessName": "Mumbai Gear", "city": "Mumbai"},
        merge=True,
    )
    store.set_doc(
        "providers",
        "PRV-CITY-AHD",
        {"id": "PRV-CITY-AHD", "businessName": "Ahm Gear", "city": "Ahmedabad"},
        merge=True,
    )

    # Specific user
    r_one = client.post(
        "/api/v1/notifications/send",
        headers=ADMIN_HEADERS,
        json={"recipientUid": "USR-CITY-AHD", "title": "Hi", "body": "Direct message"},
    )
    assert r_one.status_code == 200
    assert r_one.json()["sent"] == 1

    # All users filtered by Ahmedabad
    r_ucity = client.post(
        "/api/v1/notifications/send",
        headers=ADMIN_HEADERS,
        json={"audience": "all_users", "city": "Ahmedabad", "title": "Ahm Offer", "body": "10% off"},
    )
    assert r_ucity.status_code == 200
    assert r_ucity.json()["sent"] >= 1
    sent_ucity = [
        n["recipientUid"]
        for n in store.list_collection("notifications")
        if n.get("title") == "Ahm Offer"
    ]
    assert "USR-CITY-AHD" in sent_ucity
    assert "USR-CITY-SRT" not in sent_ucity
    assert "PRV-CITY-AHD" not in sent_ucity

    # All providers (no city) includes providers collection docs
    r_provs = client.post(
        "/api/v1/notifications/send",
        headers=ADMIN_HEADERS,
        json={"audience": "all_providers", "title": "All Provs", "body": "Policy update"},
    )
    assert r_provs.status_code == 200
    sent_provs = [
        n["recipientUid"]
        for n in store.list_collection("notifications")
        if n.get("title") == "All Provs"
    ]
    assert "PRV-CITY-MUM" in sent_provs
    assert "PRV-CITY-AHD" in sent_provs
    assert "USR-CITY-AHD" not in sent_provs

    # All providers filtered by Mumbai
    r_pcity = client.post(
        "/api/v1/notifications/send",
        headers=ADMIN_HEADERS,
        json={"audience": "all_providers", "city": "Mumbai", "title": "Mum Provs", "body": "Pickup alert"},
    )
    assert r_pcity.status_code == 200
    sent_pcity = [
        n["recipientUid"]
        for n in store.list_collection("notifications")
        if n.get("title") == "Mum Provs"
    ]
    assert "PRV-CITY-MUM" in sent_pcity
    assert "PRV-CITY-AHD" not in sent_pcity


def test_provider_one_time_kyc_lifecycle():
    orig_prov = dict(store.get_doc("providers", "PRV-001") or {})
    try:
        # Reset provider to not_uploaded with complete bank details
        store.update_doc(
            "providers",
            "PRV-001",
            {
                "kycStatus": "not_uploaded",
                "kycSubmittedOnce": False,
                "kycRejectedReason": "",
                "kycHistory": [],
                "gstin": "",
                "bankAccount": {
                    "bankName": "HDFC Bank",
                    "holderName": "Aarav Shah",
                    "accountLast4": "1234",
                    "ifscCode": "HDFC0001234",
                    "upiId": "aarav@okhdfcbank",
                },
            },
        )
        # 1) Initial submission moves to kyc_pending
        sub = client.patch(
            "/api/v1/providers/me",
            headers=PROVIDER_HEADERS,
            json={"gstin": "24AAACR0000A1Z5"},
        )
        assert sub.status_code == 200
        assert sub.json()["kycStatus"] == "kyc_pending"
        assert sub.json()["kycSubmittedOnce"] is True

        # Admin KYC details endpoint returns live masked provider GSTIN & bank details
        prov_docs = client.get("/api/v1/admin/kyc/PRV-001/docs?target=provider", headers=ADMIN_HEADERS)
        assert prov_docs.status_code == 200
        pd = prov_docs.json()
        assert pd["gstin"] == "24AAACR0000A1Z5"
        assert pd["kycStatus"] == "kyc_pending"
        assert pd["bankAccount"]["accountNumberMasked"].endswith("1234")
        assert pd["bankAccount"]["bankName"] == "HDFC Bank"
        assert pd["bankAccount"]["holderName"] == "Aarav Shah"
        assert pd["bankAccount"]["ifscCode"] == "HDFC0001234"
        assert pd["bankAccount"]["upiId"] == "aarav@okhdfcbank"
        assert pd["missingFields"] == []

        # 2) Duplicate submission while pending is blocked (409)
        dup = client.patch(
            "/api/v1/providers/me",
            headers=PROVIDER_HEADERS,
            json={"gstin": "24BBBCR0000A1Z6"},
        )
        assert dup.status_code == 409

        # 3) Admin rejects without reason -> 400; with reason -> rejected + notification route
        rej_empty = client.patch(
            "/api/v1/admin/kyc/PRV-001",
            headers=ADMIN_HEADERS,
            json={"target": "provider", "approved": False, "reason": "   "},
        )
        assert rej_empty.status_code == 400

        rej = client.post(
            "/api/v1/providers/PRV-001/kyc-reject",
            headers=ADMIN_HEADERS,
            json={"reason": "GSTIN certificate unclear"},
        )
        assert rej.status_code == 200
        assert rej.json()["kycStatus"] == "rejected"
        assert rej.json()["kycRejectedReason"] == "GSTIN certificate unclear"
        assert bool(rej.json().get("kycRejectedAt"))

        # 4) Resubmission after rejection IS allowed -> back to kyc_pending
        resub = client.patch(
            "/api/v1/providers/me",
            headers=PROVIDER_HEADERS,
            json={"gstin": "24AAACR1111A1Z9"},
        )
        assert resub.status_code == 200
        assert resub.json()["kycStatus"] == "kyc_pending"
        assert resub.json()["kycRejectedReason"] == ""
        assert any(h.get("action") == "resubmitted" for h in resub.json().get("kycHistory", []))

        # 5) Admin approves -> gstin_verified & permanently locked
        app_res = client.post(
            "/api/v1/providers/PRV-001/kyc-approve",
            headers=ADMIN_HEADERS,
        )
        assert app_res.status_code == 200
        assert app_res.json()["kycStatus"] == "gstin_verified"

        # 6) Provider cannot change GSTIN once approved (403)
        post_app = client.patch(
            "/api/v1/providers/me",
            headers=PROVIDER_HEADERS,
            json={"gstin": "24CCCCR2222A1Z1"},
        )
        assert post_app.status_code == 403

        # 7) Non-KYC profile update still succeeds without changing kycStatus
        name_upd = client.patch(
            "/api/v1/providers/me",
            headers=PROVIDER_HEADERS,
            json={"businessName": "Updated Store Name"},
        )
        assert name_upd.status_code == 200
        assert name_upd.json()["kycStatus"] == "gstin_verified"

        # 8) Admin cannot re-approve or reject already-approved provider KYC (409)
        assert client.post("/api/v1/providers/PRV-001/kyc-approve", headers=ADMIN_HEADERS).status_code == 409
        assert (
            client.post(
                "/api/v1/providers/PRV-001/kyc-reject",
                headers=ADMIN_HEADERS,
                json={"reason": "Retry"},
            ).status_code
            == 409
        )
        assert (
            client.patch(
                "/api/v1/admin/kyc/PRV-001",
                headers=ADMIN_HEADERS,
                json={"target": "provider", "approved": False, "reason": "Retry"},
            ).status_code
            == 409
        )
    finally:
        if orig_prov:
            store.set_doc("providers", "PRV-001", orig_prov, merge=False)


def test_role_enforcement_and_razorpay_verify_and_kyc():
    # Renter cannot call admin endpoints
    forbidden = client.get("/api/v1/admin/withdrawals", headers=USER_HEADERS)
    assert forbidden.status_code == 403

    # Renter KYC stores ONLY last 4 digits and rejects invalid path
    bad_kyc = client.post(
        "/api/v1/kyc/submit",
        headers=USER_HEADERS,
        json={"aadhaarLast4": "1234", "frontStoragePath": "kyc/OTHER/a.jpg", "selfieStoragePath": "kyc/OTHER/s.jpg"},
    )
    assert bad_kyc.status_code == 400

    # Verified user KYC is locked and rejects re-submission (403)
    locked_kyc = client.post(
        "/api/v1/kyc/submit",
        headers=USER_HEADERS,
        json={
            "aadhaarLast4": "9012",
            "frontStoragePath": "kyc/USR-90412/front.jpg",
            "selfieStoragePath": "kyc/USR-90412/selfie.jpg",
        },
    )
    assert locked_kyc.status_code == 403

    # Non-verified user can submit KYC (stores last 4 only)
    store.update_doc("users", "USR-90412", {"kycStatus": "not_submitted"})
    ok_kyc = client.post(
        "/api/v1/kyc/submit",
        headers=USER_HEADERS,
        json={
            "aadhaarLast4": "9012",
            "frontStoragePath": "kyc/USR-90412/front.jpg",
            "selfieStoragePath": "kyc/USR-90412/selfie.jpg",
        },
    )
    assert ok_kyc.status_code == 200
    assert ok_kyc.json()["aadhaarLast4"] == "9012"
    assert "rawAadhaar" not in store.get_doc("users", "USR-90412")

    # Razorpay webhook signature check
    payload_bytes = json.dumps({"event": "ping"}).encode("utf-8")
    sig = hmac.new(b"whsec_demo789", payload_bytes, hashlib.sha256).hexdigest()
    wh = client.post(
        "/api/v1/payments/webhook",
        content=payload_bytes,
        headers={"X-Razorpay-Signature": sig},
    )
    assert wh.status_code == 200
    assert wh.json()["received"] is True


def test_api_auth_middleware_and_ownership_checks():
    # Unauthenticated requests rejected with 401
    assert client.post("/api/v1/withdrawals", json={"amount": 500, "destinationKind": "upi"}).status_code == 401
    assert client.post("/api/v1/provider/products", json={"title": "Test", "categoryId": "cat_1", "categoryName": "Tech", "pricePerDay": 100}).status_code == 401

    # Regular renter cannot create provider listings (403)
    renter_prod = client.post(
        "/api/v1/provider/products",
        headers=USER_HEADERS,
        json={
            "title": "Unauthorized Item",
            "categoryId": "cat_cameras",
            "categoryName": "Cameras",
            "pricePerDay": 100,
            "depositAmount": 500,
            "stock": 1,
            "instantBooking": True,
            "images": ["https://example.com/cam.jpg"],
        },
    )
    assert renter_prod.status_code == 403

    # Regular provider cannot hit finance/admin routes (403)
    assert client.get("/api/v1/admin/withdrawals", headers=PROVIDER_HEADERS).status_code == 403
    assert client.patch("/api/v1/admin/app-config", headers=PROVIDER_HEADERS, json={"minWithdrawalAmount": 100}).status_code == 403


def test_cloudinary_storage_upload_and_isolation():
    health = client.get("/health")
    assert health.status_code == 200
    assert "cloudinary_configured" in health.json()

    png_stub = b"\x89PNG\r\n\x1a\n" + b"\x00" * 16

    # Unauthenticated upload denied (401)
    unauth = client.post(
        "/api/v1/storage/upload?folder=kyc/USR-90412",
        files={"file": ("front.png", png_stub, "image/png")},
    )
    assert unauth.status_code == 401

    # Cross-user KYC upload & CMS upload denied for renter (403)
    cross_kyc = client.post(
        "/api/v1/storage/upload?folder=kyc/OTHER_USER",
        headers=USER_HEADERS,
        files={"file": ("front.png", png_stub, "image/png")},
    )
    assert cross_kyc.status_code == 403

    cms_forbidden = client.post(
        "/api/v1/storage/upload?folder=categories",
        headers=USER_HEADERS,
        files={"file": ("cat.png", png_stub, "image/png")},
    )
    assert cms_forbidden.status_code == 403

    # Renter can upload private KYC doc under own kyc/{uid} folder (returns path, blank url)
    own_kyc = client.post(
        "/api/v1/storage/upload?folder=kyc/USR-90412",
        headers=USER_HEADERS,
        files={"file": ("front.jpg", png_stub, "application/octet-stream")},
    )
    assert own_kyc.status_code == 200
    assert own_kyc.json()["path"].startswith("kyc/USR-90412/")
    assert own_kyc.json()["url"] == ""

    # Admin KYC inspection returns signed preview URLs
    docs = client.get("/api/v1/admin/kyc/USR-90412/docs", headers=ADMIN_HEADERS)
    assert docs.status_code == 200
    assert docs.json()["frontUrl"].startswith("https://")

    # Provider uploads listing photo, renter cannot upload or delete provider photo
    renter_prod = client.post(
        "/api/v1/storage/upload?folder=products/PRV-001",
        headers=USER_HEADERS,
        files={"file": ("prod.png", png_stub, "image/png")},
    )
    assert renter_prod.status_code == 403

    prov_prod = client.post(
        "/api/v1/storage/upload?folder=products/PRV-001",
        headers=PROVIDER_HEADERS,
        files={"file": ("prod.png", png_stub, "image/png")},
    )
    assert prov_prod.status_code == 200
    uploaded_url = prov_prod.json()["url"]
    assert uploaded_url.startswith("https://")

    del_forbidden = client.post(
        "/api/v1/storage/delete",
        headers=USER_HEADERS,
        json={"url": uploaded_url},
    )
    assert del_forbidden.status_code == 403

    del_ok = client.post(
        "/api/v1/storage/delete",
        headers=PROVIDER_HEADERS,
        json={"url": uploaded_url},
    )
    assert del_ok.status_code == 200
    assert del_ok.json()["deleted"] is True


def test_mailer_falls_back_from_resend_domain_error_to_smtp_and_clears_retry(monkeypatch):
    from app.core.config import get_settings
    from app.services import mailer

    monkeypatch.setenv("DEMO_MODE", "false")
    monkeypatch.setenv("RESEND_API_KEY", "re_test_dummy")
    monkeypatch.setenv("RESEND_FROM_EMAIL", "Rentiq <noreply@rentiq.in>")
    monkeypatch.setenv("RENTIQ_SMTP_EMAIL", "rentiqadmin@gmail.com")
    monkeypatch.setenv("RENTIQ_SMTP_APP_KEY", "abcd efgh ijkl mnop")
    get_settings.cache_clear()

    calls = []

    class _FakeResp:
        status_code = 403
        text = '{"message":"The rentiq.in domain is not verified"}'

    def _fake_resend_post(url, **kwargs):
        calls.append(("resend", kwargs["json"]["from"]))
        return _FakeResp()

    class _FakeSmtp:
        def __init__(self, host, port, timeout=12):
            calls.append(("smtp", host, port))

        def __enter__(self):
            return self

        def __exit__(self, *args):
            return False

        def login(self, user, pwd):
            assert pwd == "abcdefghijklmnop"

        def sendmail(self, sender, to_list, body):
            assert to_list == ["renter@example.com"]

    monkeypatch.setattr(mailer.httpx, "post", _fake_resend_post)
    monkeypatch.setattr(mailer.smtplib, "SMTP_SSL", _FakeSmtp)

    provider_used = mailer.send_otp_email(
        recipient_email="renter@example.com",
        otp_code="12345",
        role="user",
    )
    assert provider_used == "smtp"
    assert ("smtp", "smtp.gmail.com", 465) in calls

    # Also verify onboarding@resend.dev fallback works when only RESEND_API_KEY is set.
    monkeypatch.delenv("RENTIQ_SMTP_EMAIL", raising=False)
    monkeypatch.delenv("RENTIQ_SMTP_APP_KEY", raising=False)
    get_settings.cache_clear()
    calls.clear()

    class _FallbackResendResp:
        def __init__(self, code, text):
            self.status_code = code
            self.text = text

    def _fake_resend_with_sandbox(url, **kwargs):
        sender = kwargs["json"]["from"]
        calls.append(sender)
        if "onboarding@resend.dev" in sender:
            return _FallbackResendResp(200, '{"id":"ok"}')
        return _FallbackResendResp(403, '{"message":"The rentiq.in domain is not verified"}')

    monkeypatch.setattr(mailer.httpx, "post", _fake_resend_with_sandbox)
    assert (
        mailer.send_otp_email(
            recipient_email="owner@example.com",
            otp_code="54321",
            role="user",
        )
        == "resend"
    )
    assert calls == ["Rentiq <noreply@rentiq.in>", "Rentiq <onboarding@resend.dev>"]

    # Verify send-otp cleans up otp_requests if email fails so Retry never hits 429.
    monkeypatch.setenv("DEMO_MODE", "true")
    get_settings.cache_clear()

    from app.routers import auth as auth_router

    def _raise_mail_error(**kwargs):
        raise RuntimeError("SMTP unavailable")

    monkeypatch.setattr(auth_router, "send_otp_email", _raise_mail_error)

    fail_req = client.post(
        "/api/v1/auth/send-otp",
        json={"email": "retry-check@example.com", "role": "user"},
    )
    assert fail_req.status_code == 502

    # Second immediate call must NOT be blocked by 429 because failed send deleted otp_requests.
    second_req = client.post(
        "/api/v1/auth/send-otp",
        json={"email": "retry-check@example.com", "role": "user"},
    )
    assert second_req.status_code == 502

    # Verify Brevo HTTPS mail path when BREVO_API_KEY is configured.
    monkeypatch.setenv("DEMO_MODE", "false")
    monkeypatch.setenv("BREVO_API_KEY", "xkeysib-test-key")
    monkeypatch.setenv("BREVO_SENDER_EMAIL", "rentiqadmin@gmail.com")
    get_settings.cache_clear()
    brevo_payloads = []

    def _fake_brevo_post(url, **kwargs):
        brevo_payloads.append((url, kwargs["json"]))
        return _FallbackResendResp(201, '{"messageId":"<brevo-1>"}')

    monkeypatch.setattr(mailer.httpx, "post", _fake_brevo_post)
    assert (
        mailer.send_otp_email(
            recipient_email="anyuser@example.com",
            otp_code="98765",
            role="provider",
        )
        == "brevo"
    )
    assert brevo_payloads[0][0] == "https://api.brevo.com/v3/smtp/email"
    assert brevo_payloads[0][1]["to"] == [{"email": "anyuser@example.com"}]

    monkeypatch.setenv("DEMO_MODE", "true")
    monkeypatch.delenv("BREVO_API_KEY", raising=False)
    monkeypatch.delenv("BREVO_SENDER_EMAIL", raising=False)
    get_settings.cache_clear()


def test_google_session_sync_roles_and_blocking():
    from app.core.security import verify_user_token

    fake_token_user = {
        "uid": "USR-GGL-NEW",
        "email": "google.renter@rentiq.in",
        "name": "Google Renter",
        "picture": "https://example.com/renter.png",
    }
    try:
        app.dependency_overrides[verify_user_token] = lambda: fake_token_user

        # 1) New Google renter creates users/{uid} with expected fields
        res_user = client.post(
            "/api/v1/auth/session",
            json={
                "role": "user",
                "provider": "google",
                "photoUrl": "https://example.com/renter.png",
            },
        )
        assert res_user.status_code == 200
        user_doc = res_user.json()["user"]
        assert user_doc["uid"] == "USR-GGL-NEW"
        assert user_doc["role"] == "user"
        assert user_doc["status"] == "active"
        assert user_doc["provider"] == "google"
        assert user_doc["photoUrl"] == "https://example.com/renter.png"

        # 2) Same account attempting Provider sign-in returns exact conflict message
        res_conflict = client.post(
            "/api/v1/auth/session",
            json={"role": "provider", "provider": "google"},
        )
        assert res_conflict.status_code == 409
        assert (
            res_conflict.json()["detail"]
            == "This account is registered as a User. Select User to continue."
        )

        # 3) New Google provider starts with active status, not_uploaded KYC, and empty businessName for onboarding
        app.dependency_overrides[verify_user_token] = lambda: {
            "uid": "PRV-GGL-NEW",
            "email": "google.provider@rentiq.in",
            "name": "Google Provider",
            "picture": "https://example.com/prov.png",
        }
        res_prov = client.post(
            "/api/v1/auth/session",
            json={"role": "provider", "provider": "google"},
        )
        assert res_prov.status_code == 200
        prov_doc = res_prov.json()["provider"]
        assert prov_doc["role"] == "provider"
        assert prov_doc["status"] == "active"
        assert prov_doc["kycStatus"] == "not_uploaded"
        assert prov_doc["businessName"] == ""

        # 4) Existing Provider attempting User sign-in returns exact conflict message
        res_prov_conflict = client.post(
            "/api/v1/auth/session",
            json={"role": "user", "provider": "google"},
        )
        assert res_prov_conflict.status_code == 409
        assert (
            res_prov_conflict.json()["detail"]
            == "This account is registered as a Provider. Select Provider to continue."
        )

        # 5) Suspended / banned accounts return 403 with reason
        store.update_doc(
            "users",
            "USR-GGL-NEW",
            {"status": "suspended", "suspendedReason": "Unpaid damage claim"},
        )
        app.dependency_overrides[verify_user_token] = lambda: fake_token_user
        res_suspended = client.post(
            "/api/v1/auth/session",
            json={"role": "user", "provider": "google"},
        )
        assert res_suspended.status_code == 403
        assert "suspended" in res_suspended.json()["detail"].lower()
        assert "Unpaid damage claim" in res_suspended.json()["detail"]

        store.update_doc(
            "users",
            "PRV-GGL-NEW",
            {"status": "banned", "banReason": "Policy violation"},
        )
        app.dependency_overrides[verify_user_token] = lambda: {
            "uid": "PRV-GGL-NEW",
            "email": "google.provider@rentiq.in",
            "name": "Google Provider",
        }
        res_banned = client.post(
            "/api/v1/auth/session",
            json={"role": "provider", "provider": "google"},
        )
        assert res_banned.status_code == 403
        assert "banned" in res_banned.json()["detail"].lower()
        assert "Policy violation" in res_banned.json()["detail"]
    finally:
        app.dependency_overrides.clear()


def test_global_phone_price_and_city_validation():
    # 1) Invalid phone formats rejected (422) on registration, user, provider, app-config
    for bad_phone in ["+919876543210", "987654321", "98765432101", "98765abcde", "98765 43210"]:
        r_user = client.post(
            "/api/v1/users",
            headers=ADMIN_HEADERS,
            json={"name": "Phone Check", "email": "pc@rentiq.in", "phone": bad_phone, "city": "Ahmedabad"},
        )
        assert r_user.status_code == 422, f"Expected 422 for phone={bad_phone}, got {r_user.status_code}"

        r_otp = client.post(
            "/api/v1/auth/verify-otp",
            json={
                "email": "otp_bad@rentiq.in",
                "otp": "12345",
                "role": "user",
                "registration": {"fullName": "Bad Phone", "phone": bad_phone},
            },
        )
        assert r_otp.status_code == 422

    # 2) Price > 999999 (7 digits) rejected (422)
    r_prod = client.post(
        "/api/v1/provider/products",
        headers=PROVIDER_HEADERS,
        json={
            "title": "Overpriced Rig",
            "categoryId": "cat_cameras",
            "categoryName": "Cameras",
            "pricePerDay": 1000000,
            "depositAmount": 5000,
            "stock": 1,
        },
    )
    assert r_prod.status_code == 422

    r_wdl = client.post(
        "/api/v1/withdrawals",
        headers=PROVIDER_HEADERS,
        json={"amount": 1000000, "destinationKind": "upi"},
    )
    assert r_wdl.status_code == 422

    # 3) Cities CRUD + active filtering + invalid manual city rejection
    r_create = client.post(
        "/api/v1/admin/cities",
        headers=ADMIN_HEADERS,
        json={"name": "Vadodara", "state": "Gujarat", "active": True},
    )
    assert r_create.status_code == 200
    cid = r_create.json()["id"]

    # Duplicate city blocked (409)
    r_dup = client.post(
        "/api/v1/admin/cities",
        headers=ADMIN_HEADERS,
        json={"name": "vadodara", "state": "Gujarat", "active": True},
    )
    assert r_dup.status_code == 409

    active_names = [c["name"] for c in client.get("/api/v1/cities").json()["items"]]
    assert "Vadodara" in active_names

    # Deactivate city -> excluded from active GET /cities
    r_off = client.patch(
        f"/api/v1/admin/cities/{cid}",
        headers=ADMIN_HEADERS,
        json={"active": False},
    )
    assert r_off.status_code == 200
    assert "Vadodara" not in [c["name"] for c in client.get("/api/v1/cities").json()["items"]]
    assert "Vadodara" in [c["name"] for c in client.get("/api/v1/cities?includeInactive=true").json()["items"]]

    # Invalid / inactive city rejected on user creation
    r_bad_city = client.post(
        "/api/v1/users",
        headers=ADMIN_HEADERS,
        json={"name": "Bad City", "email": "bc@rentiq.in", "phone": "9876543210", "city": "AtlantisCity"},
    )
    assert r_bad_city.status_code in (400, 422)

    r_inact_city = client.post(
        "/api/v1/users",
        headers=ADMIN_HEADERS,
        json={"name": "Inactive City", "email": "ic@rentiq.in", "phone": "9876543210", "city": "Vadodara"},
    )
    assert r_inact_city.status_code in (400, 422)

    # Delete city cleans up
    r_del = client.delete(f"/api/v1/admin/cities/{cid}", headers=ADMIN_HEADERS)
    assert r_del.status_code == 200


def test_broadcast_validation_city_and_scheduler():
    # 1) Neither channel selected -> 400
    r_no_ch = client.post(
        "/api/v1/notifications/broadcast",
        headers=ADMIN_HEADERS,
        json={"audience": "all_users", "title": "No Chan", "body": "Testing validation", "channels": {"push": False, "email": False}},
    )
    assert r_no_ch.status_code == 400

    # 2) Specific city missing city name -> 400
    r_no_city = client.post(
        "/api/v1/notifications/broadcast",
        headers=ADMIN_HEADERS,
        json={"audience": "city", "city": "", "title": "City Test", "body": "Missing city", "channels": {"push": True, "email": False}},
    )
    assert r_no_city.status_code == 400

    # 3) Past schedule time -> 400
    past_iso = (datetime.now(timezone.utc) - timedelta(minutes=10)).isoformat()
    r_past = client.post(
        "/api/v1/notifications/broadcast",
        headers=ADMIN_HEADERS,
        json={"audience": "all_users", "title": "Past", "body": "Should fail", "channels": {"push": True}, "scheduleAt": past_iso},
    )
    assert r_past.status_code == 400

    # 4) Valid immediate broadcast succeeds & duplicate within 60s -> 409
    payload = {
        "audience": "both",
        "title": "Audit Broadcast Unique",
        "body": "Testing real broadcast delivery counts.",
        "channels": {"push": True, "email": True},
    }
    r_ok = client.post("/api/v1/notifications/broadcast", headers=ADMIN_HEADERS, json=payload)
    assert r_ok.status_code == 200
    assert r_ok.json()["status"] == "sent"
    assert r_ok.json()["recipientCount"] >= 1
    assert r_ok.json()["emailSent"] >= 1

    r_dup = client.post("/api/v1/notifications/broadcast", headers=ADMIN_HEADERS, json=payload)
    assert r_dup.status_code == 409

    # 5) Future scheduled broadcast gets stored & dispatched when due
    from app.routers.settings import dispatch_due_scheduled_broadcasts

    future_iso = (datetime.now(timezone.utc) + timedelta(minutes=5)).isoformat()
    r_sched = client.post(
        "/api/v1/notifications/broadcast",
        headers=ADMIN_HEADERS,
        json={"audience": "city", "city": "Ahmedabad", "title": "Scheduled City Note", "body": "Hello Ahmedabad", "channels": {"push": True, "email": True}, "scheduleAt": future_iso},
    )
    assert r_sched.status_code == 200
    sid = r_sched.json()["id"]
    assert r_sched.json()["status"] == "scheduled"
    store.update_doc("notifications", sid, {"scheduleAt": past_iso})
    res_tick = dispatch_due_scheduled_broadcasts()
    assert res_tick["dispatched"] >= 1
    assert store.get_doc("notifications", sid)["status"] == "sent"


def test_financial_rules_service_fee_and_user_permissions():
    orig_settings = store.get_doc("settings", "global")
    orig_user = store.get_doc("users", "USR-90412")
    try:
        # 1) Invalid negative/over-limit financial rules rejected (422)
        assert client.patch("/api/v1/finance/rules", headers=ADMIN_HEADERS, json={"defaultCommission": 55}).status_code == 422
        assert client.patch("/api/v1/finance/rules", headers=ADMIN_HEADERS, json={"userServiceFee": -1}).status_code == 422
        assert client.patch("/api/v1/finance/rules", headers=ADMIN_HEADERS, json={"gstRate": 35}).status_code == 422
        assert client.patch("/api/v1/finance/rules", headers=ADMIN_HEADERS, json={"latePenaltyPerDay": 1000000}).status_code == 422

        # 2) Valid financial rules save & compute dynamic nextBatch + serviceFee in quote
        r_rules = client.patch(
            "/api/v1/finance/rules",
            headers=ADMIN_HEADERS,
            json={"defaultCommission": 10, "userServiceFee": 5, "gstRate": 18, "latePenaltyPerDay": 400, "autoReleaseDeposit24h": True, "instantPayoutThreshold": 25000},
        )
        assert r_rules.status_code == 200
        assert "IST" in r_rules.json()["nextBatch"]
        assert "Next batch:" in r_rules.json()["nextBatch"]

        # Verify quote uses 5% userServiceFee
        q = calculate_booking_quote(
            product={"pricePerDay": 1000, "depositAmount": 2000},
            plan_type="days",
            start_date_iso="2027-02-01",
            end_date_iso="2027-02-03",
            quantity=1,
            gst_rate_pct=18,
            commission_pct=10,
            user_service_fee_pct=5,
        )
        assert q["subtotal"] == 2000
        assert q["serviceFee"] == 100
        assert q["totalAmount"] == 4100

        # 3) Chat access disabled -> 403 on POST /chats/start
        client.patch(
            "/api/v1/users/USR-90412",
            headers=ADMIN_HEADERS,
            json={"permissions": {"chatAccess": False, "instantCheckout": False}},
        )
        r_chat = client.post("/api/v1/chats/start", headers=USER_HEADERS, json={"providerId": "PRV-001"})
        assert r_chat.status_code == 403

        # 4) Instant checkout disabled -> booking starts as 'requested' instead of 'confirmed'
        prods = store.list_collection("products")
        live_prod = next(p for p in prods if p.get("status") == "live")
        r_bk = client.post(
            "/api/v1/bookings",
            headers=USER_HEADERS,
            json={
                "productId": live_prod["id"],
                "planType": "days",
                "startDate": "2027-05-10",
                "endDate": "2027-05-12",
                "quantity": 1,
                "paymentMethod": "upi",
                "addressSnapshot": {"name": "Farhan", "city": "Ahmedabad"},
            },
        )
        assert r_bk.status_code == 201
        assert r_bk.json()["stage"] == "requested"

        # 5) GET /bookings?userId= filters strictly to that user
        r_hist = client.get("/api/v1/bookings?userId=USR-90412", headers=ADMIN_HEADERS)
        assert r_hist.status_code == 200
        assert all(b.get("userId") == "USR-90412" for b in r_hist.json()["items"])

        # 6) Auto-release deposit after 24h post-return
        from app.routers.finance import auto_release_due_deposits

        old_done = (datetime.now(timezone.utc) - timedelta(hours=30)).isoformat()
        bk_code = f"#AUTOTEST-{os.getpid()}"
        store.create_doc("bookings", {"orderCode": bk_code, "stage": "completed", "completedAt": old_done})
        tx = store.create_doc("transactions", {"refCode": "#TX-AR", "type": "user_refund", "orderCode": f"Order {bk_code}", "netAmount": 1000, "status": "held"})
        ar = auto_release_due_deposits()
        assert ar["released"] >= 1
        assert store.get_doc("transactions", tx["id"])["status"] == "released"
    finally:
        if orig_settings:
            store.set_doc("settings", "global", orig_settings, merge=False)
        if orig_user:
            store.set_doc("users", "USR-90412", orig_user, merge=False)





