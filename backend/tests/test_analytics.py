import copy
import os
import sys
from datetime import date
from pathlib import Path

import pytest
from fastapi.testclient import TestClient

os.environ["DEMO_MODE"] = "true"
os.environ["APP_ENV"] = "test"

ROOT = Path(__file__).resolve().parents[1]
if str(ROOT) not in sys.path:
    sys.path.insert(0, str(ROOT))

from app.main import app
from app.services.analytics_service import (
    DEFAULT_ANALYTICS_CONFIG,
    build_export_csv_stream,
    compare_summaries,
    compute_stock_alerts,
    csv_safe_cell,
    extract_rent_revenue,
    get_city_demand,
    get_product_demand,
    normalize_city,
    period_key_for_month,
    prev_year_period_key,
    recompute_all_summaries,
    refresh_stock_alerts,
    sync_booking_analytics,
)
from app.services.store import store


@pytest.fixture()
def isolated_store():
    backup = copy.deepcopy(store._memory)
    store._memory["products"] = []
    store._memory["bookings"] = []
    store._memory["analytics_product_monthly"] = {}
    store._memory["analytics_city_monthly"] = {}
    store._memory["stock_alerts"] = {}
    store._memory["analytics_meta"] = {}
    store._memory["audit_logs"] = []
    store._memory["notifications"] = []
    store._memory["app_config"] = {}
    store._memory["users"] = [
        {"id": "PRV-001", "name": "Apex", "role": "provider", "fcmTokens": [], "notificationPrefs": {"pushEnabled": True}},
        {"id": "USR-1", "name": "Renter One", "role": "user"},
    ]
    store._memory["providers"] = [
        {"id": "PRV-001", "businessName": "Apex Rentals", "ownerName": "Aarav", "email": "apex@rentiq.in"}
    ]
    store._memory["categories"] = [
        {"id": "cat_cameras", "name": "Cameras", "status": "active"}
    ]
    yield store
    store._memory = backup


def _make_booking(bid, pid="PRD-1", start="2026-12-10", end="2026-12-13", stage="confirmed", city="Bengaluru", qty=1, base_rent=3000, tax=540, deposit=5000, created="2026-12-01T10:00:00Z"):
    return {
        "id": bid,
        "orderCode": f"#{bid}",
        "productId": pid,
        "productTitle": "Canon DSLR",
        "categoryId": "cat_cameras",
        "categoryName": "Cameras",
        "providerId": "PRV-001",
        "providerName": "Apex Rentals",
        "userId": "USR-1",
        "userName": "Secret Renter Name",
        "addressSnapshot": {"city": city, "phone": "9876543210", "street": "123 Private Lane"},
        "startDateIso": start,
        "endDateIso": end,
        "days": (date.fromisoformat(end) - date.fromisoformat(start)).days if (start and end) else 2,
        "quantity": qty,
        "baseSubtotal": base_rent,
        "taxAmount": tax,
        "subtotal": base_rent + tax,
        "escrowAmount": deposit,
        "totalAmount": base_rent + tax + deposit,
        "stage": stage,
        "createdAt": created,
    }


def test_city_alias_and_unknown_normalization():
    aliases = DEFAULT_ANALYTICS_CONFIG["cityAliases"]
    assert normalize_city("  bangalore  ", aliases) == ("bengaluru", "Bengaluru")
    assert normalize_city("Bengaluru", aliases) == ("bengaluru", "Bengaluru")
    assert normalize_city("BOMBAY", aliases) == ("mumbai", "Mumbai")
    assert normalize_city("   ", aliases) == ("unknown", "Unknown")
    assert normalize_city(None, aliases) == ("unknown", "Unknown")


def test_quarter_and_financial_year_and_ist_month_edges():
    # Calendar quarters
    assert period_key_for_month("2026-01", "quarter", "calendar") == "2026-Q1"
    assert period_key_for_month("2026-04", "quarter", "calendar") == "2026-Q2"
    assert period_key_for_month("2026-10", "quarter", "calendar") == "2026-Q4"
    # Indian financial year (Apr-Mar)
    assert period_key_for_month("2026-03", "quarter", "financial_year") == "FY2025-26-Q4"
    assert period_key_for_month("2026-04", "quarter", "financial_year") == "FY2026-27-Q1"
    assert period_key_for_month("2027-01", "year", "financial_year") == "FY2026-27"
    assert prev_year_period_key("FY2026-27-Q1", "quarter") == "FY2025-26-Q1"

    # IST edge: 2026-11-30T20:00:00Z is 2026-12-01 01:30 IST -> must land in 2026-12!
    b = _make_booking("B-IST", start="", end="", created="2026-11-30T20:00:00Z")
    b["startDateIso"] = ""
    b["endDateIso"] = ""
    b["days"] = 2
    from app.services.analytics_service import booking_anchor_month
    assert booking_anchor_month(b, date_basis="order") == "2026-12"
    assert booking_anchor_month(b, date_basis="start") == "2026-12"


def test_rent_only_revenue_excludes_deposit_and_tax():
    b1 = _make_booking("B1", base_rent=4000, tax=720, deposit=8000)
    assert extract_rent_revenue(b1) == 4000
    # Legacy booking missing baseSubtotal falls back to subtotal - taxAmount
    b2 = {"subtotal": 4720, "taxAmount": 720, "escrowAmount": 8000, "totalAmount": 12720}
    assert extract_rent_revenue(b2) == 4000


def test_idempotent_sync_cancel_complete_and_backfill_matches(isolated_store):
    isolated_store.set_doc("products", "PRD-1", {
        "id": "PRD-1", "title": "Canon DSLR", "categoryId": "cat_cameras", "categoryName": "Cameras",
        "providerId": "PRV-001", "providerName": "Apex Rentals", "stock": 3,
    })
    isolated_store.set_doc("bookings", "BK-1", _make_booking("BK-1", stage="requested", city="Bangalore"))
    # Requested is NOT a sale yet
    assert sync_booking_analytics("BK-1")["action"] == "noop"
    assert isolated_store.list_collection("analytics_product_monthly") == []

    # Confirmed -> counts as 1 sale under Bengaluru
    isolated_store.update_doc("bookings", "BK-1", {"stage": "confirmed"})
    assert sync_booking_analytics("BK-1")["action"] == "applied"
    # Repeating the event must NOT double count
    assert sync_booking_analytics("BK-1")["action"] == "noop"
    # Moving confirmed -> completed must NOT double count
    isolated_store.update_doc("bookings", "BK-1", {"stage": "completed"})
    assert sync_booking_analytics("BK-1")["action"] == "noop"

    pm_doc = isolated_store.get_doc("analytics_product_monthly", "PRD-1__2026-12")
    assert pm_doc["rentals"] == 1
    assert pm_doc["rentalDays"] == 3
    assert pm_doc["revenue"] == 3000
    assert pm_doc["cityBreakdown"]["bengaluru"]["rentals"] == 1

    # Second booking overlapping 1 day raises maxUnitsAtOnce to 2
    isolated_store.set_doc("bookings", "BK-2", _make_booking("BK-2", start="2026-12-12", end="2026-12-14", stage="confirmed", city="Bengaluru"))
    assert sync_booking_analytics("BK-2")["action"] == "applied"
    pm_doc = isolated_store.get_doc("analytics_product_monthly", "PRD-1__2026-12")
    assert pm_doc["rentals"] == 2
    assert pm_doc["maxUnitsAtOnce"] == 2

    # Cancel BK-2 -> exact reversal
    isolated_store.update_doc("bookings", "BK-2", {"stage": "cancelled"})
    assert sync_booking_analytics("BK-2")["action"] == "reversed"
    assert sync_booking_analytics("BK-2")["action"] == "noop"
    pm_doc = isolated_store.get_doc("analytics_product_monthly", "PRD-1__2026-12")
    assert pm_doc["rentals"] == 1
    assert pm_doc["maxUnitsAtOnce"] == 1

    # Verify against fresh recount (zero mismatches!)
    pm_exp, cm_exp, _ = recompute_all_summaries(
        isolated_store.list_collection("bookings"),
        isolated_store.list_collection("products"),
    )
    pm_act = {d["id"]: d for d in isolated_store.list_collection("analytics_product_monthly")}
    cm_act = {d["id"]: d for d in isolated_store.list_collection("analytics_city_monthly")}
    assert compare_summaries(pm_exp, pm_act, kind="product_monthly") == []
    assert compare_summaries(cm_exp, cm_act, kind="city_monthly") == []


def test_peak_detection_ignores_small_numbers(isolated_store):
    isolated_store.set_doc("products", "PRD-SMALL", {"id": "PRD-SMALL", "title": "Mini Tripod", "categoryId": "cat_cameras", "stock": 2})
    # 12 months with max 3 rentals (< peakMinRentals=5) -> NO peak!
    for m in range(1, 13):
        rentals = 3 if m == 12 else 1
        isolated_store.set_doc("analytics_product_monthly", f"PRD-SMALL__2026-{m:02d}", {
            "id": f"PRD-SMALL__2026-{m:02d}",
            "productId": "PRD-SMALL",
            "productTitle": "Mini Tripod",
            "categoryId": "cat_cameras",
            "month": f"2026-{m:02d}",
            "rentals": rentals,
            "rentalDays": rentals * 2,
            "revenue": rentals * 500,
            "maxUnitsAtOnce": 1,
            "cityBreakdown": {},
        })
    res = get_product_demand(product_id="PRD-SMALL", from_month="2026-01", to_month="2026-12", period="month")
    assert not any(r["isPeak"] for r in res["series"])


def test_booked_and_forecast_alerts_dedupe_and_auto_close(isolated_store):
    today = date(2026, 11, 5)
    isolated_store.set_doc("products", "PRD-A", {
        "id": "PRD-A", "title": "Laptop Pro", "categoryId": "cat_cameras",
        "providerId": "PRV-001", "providerName": "Apex Rentals", "stock": 5,
    })
    # 4 of 5 units booked for 12..18 Jan (20% buffer = 1) -> alert!
    for i in range(4):
        isolated_store.set_doc("bookings", f"BA-{i}", _make_booking(
            f"BA-{i}", pid="PRD-A", start="2027-01-12", end="2027-01-19", stage="confirmed"
        ))
    alerts = compute_stock_alerts(today=today)
    booked_alerts = [a for a in alerts if a["kind"] == "booked"]
    assert len(booked_alerts) == 1
    assert "Only 1 unit left" in booked_alerts[0]["reason"]
    assert "4 of 5 units are booked" in booked_alerts[0]["reason"]

    # Less than 12 months history -> NO forecast alert!
    isolated_store.set_doc("analytics_product_monthly", "PRD-A__2025-12", {
        "id": "PRD-A__2025-12", "productId": "PRD-A", "month": "2025-12", "rentals": 40, "maxUnitsAtOnce": 4,
    })
    assert not any(a["kind"] == "forecast" for a in compute_stock_alerts(today=today))

    # Add full 12+ months history (with December peak) -> forecast alert triggers!
    for m in range(1, 12):
        isolated_store.set_doc("analytics_product_monthly", f"PRD-A__2026-{m:02d}", {
            "id": f"PRD-A__2026-{m:02d}", "productId": "PRD-A", "month": f"2026-{m:02d}", "rentals": 6, "maxUnitsAtOnce": 2,
        })
    isolated_store.update_doc("products", "PRD-A", {"stock": 2})
    fc_alerts = [a for a in compute_stock_alerts(today=today) if a["kind"] == "forecast"]
    assert len(fc_alerts) == 1
    assert "December" in fc_alerts[0]["reason"]
    assert fc_alerts[0]["isEstimate"] is True

    # Refresh persists once (no duplicates); raising stock auto-closes!
    r1 = refresh_stock_alerts()
    r2 = refresh_stock_alerts()
    assert r2["created"] == 0
    isolated_store.update_doc("products", "PRD-A", {"stock": 20})
    r3 = refresh_stock_alerts()
    assert r3["autoClosed"] >= 1


def test_csv_utf8_bom_formula_escape_and_no_pii(isolated_store):
    assert csv_safe_cell("=SUM(A1:A2)") == "'=SUM(A1:A2)"
    assert csv_safe_cell("+cmd") == "'+cmd"
    assert csv_safe_cell("-100") == "'-100"
    assert csv_safe_cell("@evil") == "'@evil"
    assert csv_safe_cell(12345) == "12345"

    isolated_store.set_doc("products", "PRD-CSV", {
        "id": "PRD-CSV", "title": "=FormulaCam", "categoryId": "cat_cameras", "stock": 2,
    })
    bk_csv = _make_booking("BK-CSV", pid="PRD-CSV", city="Mumbai", base_rent=12345)
    bk_csv["productTitle"] = "=FormulaCam"
    isolated_store.set_doc("bookings", "BK-CSV", bk_csv)
    sync_booking_analytics("BK-CSV")

    chunks, filename, _ = build_export_csv_stream(view="detailed", product_id="PRD-CSV", from_month="2026-12", to_month="2026-12")
    raw = b"".join(chunks)
    assert raw.startswith(b"\xef\xbb\xbf")  # UTF-8 BOM
    text = raw.decode("utf-8-sig")
    assert "Money earned (₹)" in text
    assert "'=FormulaCam" in text
    assert "12345" in text and "12,345" not in text
    assert "Secret Renter Name" not in text
    assert "9876543210" not in text
    assert "123 Private Lane" not in text
    assert filename.startswith("rentiq-detailed-") and filename.endswith(".csv")


def test_non_admin_blocked_from_all_analytics_endpoints(isolated_store):
    client = TestClient(app)
    admin_hdr = {"Authorization": "Bearer demo-admin-token"}
    user_hdr = {"Authorization": "Bearer demo-user-token"}
    prov_hdr = {"Authorization": "Bearer demo-provider-token"}

    endpoints = [
        ("GET", "/api/v1/admin/analytics/product-demand"),
        ("GET", "/api/v1/admin/analytics/city-demand"),
        ("GET", "/api/v1/admin/analytics/export.csv"),
        ("GET", "/api/v1/admin/analytics/filters"),
        ("GET", "/api/v1/admin/analytics/settings"),
        ("GET", "/api/v1/admin/stock-alerts"),
    ]
    for method, url in endpoints:
        assert client.request(method, url).status_code == 401
        assert client.request(method, url, headers=user_hdr).status_code == 403
        assert client.request(method, url, headers=prov_hdr).status_code == 403
        assert client.request(method, url, headers=admin_hdr).status_code == 200
