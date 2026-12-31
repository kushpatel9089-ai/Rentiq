from concurrent.futures import ThreadPoolExecutor
from datetime import datetime, timedelta, timezone
import time
from typing import Any, Dict, List, Optional, Tuple
import uuid

from app.core.config import get_settings
from app.core.firebase import get_db

_EXECUTOR = ThreadPoolExecutor(max_workers=8)
IST = timezone(timedelta(hours=5, minutes=30))


def to_ist(raw: Any) -> Optional[datetime]:
    """Parse an ISO string or datetime and convert to Asia/Kolkata (IST, UTC+05:30)."""
    if not raw:
        return None
    if isinstance(raw, datetime):
        dt = raw if raw.tzinfo else raw.replace(tzinfo=timezone.utc)
        return dt.astimezone(IST)
    text = str(raw).strip()
    if not text:
        return None
    try:
        dt = datetime.fromisoformat(text.replace("Z", "+00:00"))
        if dt.tzinfo is None:
            dt = dt.replace(tzinfo=timezone.utc)
        return dt.astimezone(IST)
    except Exception:
        return None


def now_iso() -> str:
    return datetime.now(timezone.utc).isoformat()


def filter_by_month(items: List[Dict[str, Any]], month: str) -> List[Dict[str, Any]]:
    """Filter collection items whose createdAt timestamp falls in YYYY-MM (IST)."""
    if not month or month == "all":
        return items
    out = []
    for x in items:
        raw = x.get("createdAt", "")
        dt_ist = to_ist(raw)
        if dt_ist is not None:
            if dt_ist.strftime("%Y-%m") == month:
                out.append(x)
        elif str(raw).startswith(month):
            out.append(x)
    return out


def paginate_items(items: List[Dict[str, Any]], page: int = 1, limit: int = 10) -> Dict[str, Any]:
    total = len(items)
    total_pages = max(1, (total + limit - 1) // limit)
    safe_page = max(1, min(page, total_pages))
    start = (safe_page - 1) * limit
    return {
        "items": items[start : start + limit],
        "total": total,
        "page": safe_page,
        "limit": limit,
        "totalPages": total_pages,
    }


# Initial seed dataset matching the exact RentLux Admin design screens
DEFAULT_SEED: Dict[str, Any] = {
    "users": [
        {
            "id": "USR-90412",
            "name": "Farhan",
            "email": "farhan@rentlux.in",
            "phone": "+91 98765 43210",
            "city": "Rajkot",
            "kycStatus": "verified",
            "activeRentalsCount": 2,
            "activeRentalItems": "MacBook Pro, Sony A7",
            "depositHeld": 5000,
            "trustScore": 98,
            "status": "active",
            "avatar": "../assets/images/avatars/farhan.svg",
            "permissions": {"allowBookings": True, "instantCheckout": True, "promoEligible": True, "chatAccess": True},
            "createdAt": "2026-11-15T10:00:00Z",
        },
        {
            "id": "USR-90413",
            "name": "Priya Patel",
            "email": "priya@example.com",
            "phone": "+91 91234 56789",
            "city": "Ahmedabad",
            "kycStatus": "verified",
            "activeRentalsCount": 1,
            "activeRentalItems": "",
            "depositHeld": 5000,
            "trustScore": 95,
            "status": "active",
            "avatar": "../assets/images/avatars/priya.svg",
            "permissions": {"allowBookings": True, "instantCheckout": True, "promoEligible": True, "chatAccess": True},
            "createdAt": "2026-11-18T11:30:00Z",
        },
        {
            "id": "USR-90414",
            "name": "Kabir Mehta",
            "email": "kabir@example.com",
            "phone": "+91 98123 45678",
            "city": "Mumbai",
            "kycStatus": "pending",
            "activeRentalsCount": 0,
            "activeRentalItems": "",
            "depositHeld": 0,
            "trustScore": 82,
            "status": "pending",
            "avatar": "../assets/images/avatars/kabir.svg",
            "permissions": {"allowBookings": True, "instantCheckout": False, "promoEligible": True, "chatAccess": True},
            "createdAt": "2026-11-22T09:15:00Z",
        },
        {
            "id": "USR-90415",
            "name": "Rohan Verma",
            "email": "rohan@example.com",
            "phone": "+91 99887 76655",
            "city": "Surat",
            "kycStatus": "flagged",
            "activeRentalsCount": 2,
            "activeRentalItems": "",
            "depositHeld": 10000,
            "trustScore": 61,
            "status": "flagged",
            "avatar": "../assets/images/avatars/rohan.svg",
            "permissions": {"allowBookings": False, "instantCheckout": False, "promoEligible": True, "chatAccess": True},
            "createdAt": "2026-11-25T14:20:00Z",
        },
        {
            "id": "USR-90416",
            "name": "Ananya Nair",
            "email": "ananya@example.com",
            "phone": "+91 97766 55443",
            "city": "Bengaluru",
            "kycStatus": "suspended",
            "activeRentalsCount": 0,
            "activeRentalItems": "",
            "depositHeld": 0,
            "trustScore": 42,
            "status": "suspended",
            "avatar": "../assets/images/avatars/ananya.svg",
            "permissions": {"allowBookings": False, "instantCheckout": False, "promoEligible": False, "chatAccess": False},
            "createdAt": "2026-11-28T16:45:00Z",
        },
    ],
    "providers": [
        {
            "id": "PRV-001",
            "businessName": "Apex Luxury Rentals",
            "ownerName": "Aarav Shah",
            "gstin": "24AABCA9012K1Z5",
            "category": "Electronics & Cameras",
            "kycStatus": "gstin_verified",
            "listingsCount": 28,
            "commissionRate": 12,
            "rating": 4.9,
            "status": "live",
            "docs": {"gstinCert": True, "panCard": True, "bankProof": True},
            "controls": {"storefrontLive": True, "autoApproveListings": True, "featuredPartner": True, "payoutsEnabled": True},
            "createdAt": "2026-10-01T08:00:00Z",
        },
        {
            "id": "PRV-002",
            "businessName": "LuxeDrive Motors",
            "ownerName": "Vikram Rao",
            "gstin": "27AABCL4412M1Z2",
            "category": "Luxury Cars",
            "kycStatus": "kyc_pending",
            "listingsCount": 9,
            "commissionRate": 15,
            "rating": None,
            "status": "pending",
            "docs": {"gstinCert": True, "panCard": True, "bankProof": False},
            "controls": {"storefrontLive": False, "autoApproveListings": False, "featuredPartner": False, "payoutsEnabled": False},
            "createdAt": "2026-12-01T10:00:00Z",
        },
        {
            "id": "PRV-003",
            "businessName": "ProCam Studio",
            "ownerName": "Meera Joshi",
            "gstin": "24AABCP8821D1Z9",
            "category": "Cameras",
            "kycStatus": "verified",
            "listingsCount": 41,
            "commissionRate": 10,
            "rating": 4.8,
            "status": "live",
            "docs": {"gstinCert": True, "panCard": True, "bankProof": True},
            "controls": {"storefrontLive": True, "autoApproveListings": True, "featuredPartner": True, "payoutsEnabled": True},
            "createdAt": "2026-10-12T08:00:00Z",
        },
        {
            "id": "PRV-004",
            "businessName": "Urban Gear Hub",
            "ownerName": "Dev Patel",
            "gstin": "24AABCU1120P1Z4",
            "category": "Gaming & Tools",
            "kycStatus": "under_review",
            "listingsCount": 16,
            "commissionRate": 12,
            "rating": 4.4,
            "status": "paused",
            "docs": {"gstinCert": True, "panCard": False, "bankProof": True},
            "controls": {"storefrontLive": False, "autoApproveListings": False, "featuredPartner": False, "payoutsEnabled": True},
            "createdAt": "2026-10-20T08:00:00Z",
        },
        {
            "id": "PRV-005",
            "businessName": "Elite Gadgets Delhi",
            "ownerName": "Karan Verma",
            "gstin": "07AABCE3391R1Z8",
            "category": "Electronics",
            "kycStatus": "verified",
            "listingsCount": 32,
            "commissionRate": 12,
            "rating": 4.7,
            "status": "live",
            "docs": {"gstinCert": True, "panCard": True, "bankProof": True},
            "controls": {"storefrontLive": True, "autoApproveListings": False, "featuredPartner": False, "payoutsEnabled": True},
            "createdAt": "2026-11-02T08:00:00Z",
        },
        {
            "id": "PRV-006",
            "businessName": "Alpha Bike & Gear",
            "ownerName": "Sanya Malhotra",
            "gstin": "07AABCA7732N1Z1",
            "category": "Adventure & Gear",
            "kycStatus": "kyc_pending",
            "listingsCount": 12,
            "commissionRate": 12,
            "rating": None,
            "status": "pending",
            "docs": {"gstinCert": False, "panCard": True, "bankProof": False},
            "controls": {"storefrontLive": False, "autoApproveListings": False, "featuredPartner": False, "payoutsEnabled": False},
            "createdAt": "2026-12-03T08:00:00Z",
        },
    ],
    "categories": [
        {"id": "cat_cars", "name": "Cars", "count": 312, "maxDailyRate": 25000, "minDepositMultiplier": 5, "kycLevelRequired": "KYC Level 2", "depositLock": True, "imageUrl": "../assets/images/products/porsche.svg", "status": "active", "createdAt": "2026-10-05T08:00:00Z"},
        {"id": "cat_electronics", "name": "Electronics", "count": 1480, "maxDailyRate": 2500, "minDepositMultiplier": 10, "kycLevelRequired": "KYC Level 1", "depositLock": False, "imageUrl": "../assets/images/products/macbook.svg", "status": "active", "createdAt": "2026-10-06T08:00:00Z"},
        {"id": "cat_cameras", "name": "Cameras", "count": 890, "maxDailyRate": 4500, "minDepositMultiplier": 10, "kycLevelRequired": "KYC Level 1", "depositLock": False, "imageUrl": "../assets/images/products/sony-a7.svg", "status": "active", "createdAt": "2026-10-07T08:00:00Z"},
        {"id": "cat_gaming", "name": "Gaming", "count": 640, "maxDailyRate": 1500, "minDepositMultiplier": 10, "kycLevelRequired": "KYC Level 1", "depositLock": False, "imageUrl": "../assets/images/products/ps5.svg", "status": "active", "createdAt": "2026-10-08T08:00:00Z"},
        {"id": "cat_fashion", "name": "Fashion", "count": 520, "maxDailyRate": 3000, "minDepositMultiplier": 8, "kycLevelRequired": "KYC Level 1", "depositLock": False, "imageUrl": "../assets/images/products/hero-camera.svg", "status": "active", "createdAt": "2026-10-09T08:00:00Z"},
        {"id": "cat_tools", "name": "Tools & Furniture", "count": 376, "maxDailyRate": 2000, "minDepositMultiplier": 6, "kycLevelRequired": "KYC Level 1", "depositLock": False, "imageUrl": "../assets/images/products/drone.svg", "status": "active", "createdAt": "2026-10-10T08:00:00Z"},
    ],
    "notifications": [
        {"id": "NTF-101", "title": "14 Provider KYC Applications Pending", "body": "LuxeDrive Motors and Alpha Bike & Gear are awaiting GSTIN verification.", "audience": "admin", "read": False, "createdAt": "2026-12-11T10:15:00Z"},
        {"id": "NTF-102", "title": "Overdue Return Alert: #RLX-8465", "body": "Luxury Car rental by Rohan Verma is past due date.", "audience": "admin", "read": False, "createdAt": "2026-12-11T09:30:00Z"},
        {"id": "NTF-103", "title": "Escrow Batch Ready (₹3,24,600)", "body": "18 provider payouts are ready for batch release.", "audience": "admin", "read": True, "createdAt": "2026-12-10T18:00:00Z"},
    ],
    "products": [
        {
            "id": "PRD-001",
            "title": "MacBook Pro M3",
            "sku": "RLX-LAP-8492",
            "providerId": "PRV-001",
            "providerName": "Apex Luxury Rentals",
            "categoryId": "cat_electronics",
            "categoryName": "Electronics",
            "pricePerDay": 499,
            "pricePerWeek": 2999,
            "pricePerMonth": 9999,
            "depositAmount": 5000,
            "imageUrl": "../assets/images/products/macbook.svg",
            "status": "live",
            "featured": True,
            "rating": 4.9,
            "createdAt": "2026-11-10T10:00:00Z",
        },
        {
            "id": "PRD-002",
            "title": "Porsche 911 Carrera",
            "sku": "RLX-CAR-1024",
            "providerId": "PRV-002",
            "providerName": "LuxeDrive Motors",
            "categoryId": "cat_cars",
            "categoryName": "Cars",
            "pricePerDay": 14999,
            "pricePerWeek": 89999,
            "pricePerMonth": 299999,
            "depositAmount": 50000,
            "imageUrl": "../assets/images/products/porsche.svg",
            "status": "pending_review",
            "featured": False,
            "rating": 5.0,
            "createdAt": "2026-12-05T10:00:00Z",
        },
        {
            "id": "PRD-003",
            "title": "Sony A7 IV Kit",
            "sku": "RLX-CAM-4031",
            "providerId": "PRV-003",
            "providerName": "ProCam Studio",
            "categoryId": "cat_cameras",
            "categoryName": "Cameras",
            "pricePerDay": 799,
            "pricePerWeek": 4799,
            "pricePerMonth": 15999,
            "depositAmount": 8000,
            "imageUrl": "../assets/images/products/sony-a7.svg",
            "status": "live",
            "featured": True,
            "rating": 4.8,
            "createdAt": "2026-11-14T10:00:00Z",
        },
        {
            "id": "PRD-004",
            "title": "PlayStation 5 Pro",
            "sku": "RLX-GAM-2918",
            "providerId": "PRV-004",
            "providerName": "Urban Gear Hub",
            "categoryId": "cat_gaming",
            "categoryName": "Gaming",
            "pricePerDay": 499,
            "pricePerWeek": 2799,
            "pricePerMonth": 8999,
            "depositAmount": 5000,
            "imageUrl": "../assets/images/products/ps5.svg",
            "status": "flagged",
            "flagReason": "Price Cap",
            "featured": False,
            "rating": 4.5,
            "createdAt": "2026-12-01T10:00:00Z",
        },
    ],
    "bookings": [
        {
            "id": "RLX-8492",
            "orderCode": "#RLX-8492",
            "productTitle": "MacBook Pro M3",
            "productImage": "../assets/images/products/macbook.svg",
            "userId": "USR-90412",
            "userName": "Farhan",
            "userLocation": "Vijaynagar",
            "providerId": "PRV-001",
            "providerName": "Apex Luxury Rentals",
            "startDate": "12 Dec, 2026",
            "endDate": "15 Dec, 2026",
            "days": 3,
            "totalAmount": 6497,
            "escrowAmount": 5000,
            "stage": "out_for_delivery",
            "courierName": "Rahul Sharma",
            "courierEtaMins": 12,
            "timeline": ["booked", "qr_verified", "in_transit"],
            "updatedAt": "2m ago",
            "createdAt": "2026-12-09T09:00:00Z",
        },
        {
            "id": "RLX-8471",
            "orderCode": "#RLX-8471",
            "productTitle": "Sony A7 IV",
            "productImage": "../assets/images/products/sony-a7.svg",
            "userId": "USR-90414",
            "userName": "Kabir Mehta",
            "userLocation": "Bandra West",
            "providerId": "PRV-003",
            "providerName": "ProCam Studio",
            "startDate": "10 Dec, 2026",
            "endDate": "14 Dec, 2026",
            "days": 4,
            "totalAmount": 7397,
            "escrowAmount": 5000,
            "stage": "return_inspection",
            "courierName": "Vikash Patel",
            "courierEtaMins": 0,
            "timeline": ["booked", "qr_verified", "in_transit", "delivered"],
            "updatedAt": "15m ago",
            "createdAt": "2026-12-08T09:00:00Z",
        },
        {
            "id": "RLX-8465",
            "orderCode": "#RLX-8465",
            "productTitle": "Luxury Car",
            "productImage": "../assets/images/products/porsche.svg",
            "userId": "USR-90415",
            "userName": "Rohan Verma",
            "userLocation": "Vesu",
            "providerId": "PRV-002",
            "providerName": "LuxeDrive",
            "startDate": "09 Dec, 2026",
            "endDate": "12 Dec, 2026",
            "days": 3,
            "totalAmount": 29997,
            "escrowAmount": 15000,
            "stage": "overdue",
            "courierName": "Suresh Kumar",
            "courierEtaMins": 0,
            "timeline": ["booked", "qr_verified", "in_transit", "delivered"],
            "updatedAt": "1h ago",
            "createdAt": "2026-12-07T09:00:00Z",
        },
        {
            "id": "RLX-8459",
            "orderCode": "#RLX-8459",
            "productTitle": "PlayStation 5",
            "productImage": "../assets/images/products/ps5.svg",
            "userId": "USR-90413",
            "userName": "Priya Patel",
            "userLocation": "Navrangpura",
            "providerId": "PRV-004",
            "providerName": "Urban Gear",
            "startDate": "12 Dec, 2026",
            "endDate": "14 Dec, 2026",
            "days": 2,
            "totalAmount": 5998,
            "escrowAmount": 3000,
            "stage": "qr_verified",
            "courierName": "Deepak Nair",
            "courierEtaMins": 24,
            "timeline": ["booked", "qr_verified"],
            "updatedAt": "18m ago",
            "createdAt": "2026-12-06T09:00:00Z",
        },
        {
            "id": "RLX-8442",
            "orderCode": "#RLX-8442",
            "productTitle": "DJI Mavic 3 Pro",
            "productImage": "../assets/images/products/drone.svg",
            "userId": "USR-90412",
            "userName": "Aarav Shah",
            "userLocation": "Satellite",
            "providerId": "PRV-001",
            "providerName": "DroneHub Rentals",
            "startDate": "11 Dec, 2026",
            "endDate": "15 Dec, 2026",
            "days": 4,
            "totalAmount": 8500,
            "escrowAmount": 6000,
            "stage": "in_use",
            "courierName": "Rahul Sharma",
            "courierEtaMins": 0,
            "timeline": ["booked", "qr_verified", "in_transit", "delivered"],
            "updatedAt": "3h ago",
            "createdAt": "2026-12-05T09:00:00Z",
        },
    ],
    "transactions": [
        {
            "id": "PAY-901",
            "refCode": "#PAY-901",
            "type": "provider_payout",
            "recipientName": "Apex Luxury Rentals",
            "recipientRole": "Provider",
            "orderCode": "Order #RLX-8492",
            "breakdown": ["MacBook Pro", "12% fee deducted"],
            "netAmount": 48250,
            "status": "ready",
            "createdAt": "2026-12-09T08:00:00Z",
        },
        {
            "id": "REF-412",
            "refCode": "#REF-412",
            "type": "user_refund",
            "recipientName": "Farhan",
            "recipientRole": "User Deposit",
            "orderCode": "Order #RLX-8492",
            "breakdown": ["Full Refund"],
            "netAmount": 5000,
            "status": "approved",
            "createdAt": "2026-12-09T07:30:00Z",
        },
        {
            "id": "PAY-898",
            "refCode": "#PAY-898",
            "type": "provider_payout",
            "recipientName": "LuxeDrive Motors",
            "recipientRole": "Provider",
            "orderCode": "Order #RLX-8314",
            "breakdown": ["Porsche 911", "12% fee"],
            "netAmount": 84500,
            "status": "under_review",
            "createdAt": "2026-12-08T18:00:00Z",
        },
        {
            "id": "REF-409",
            "refCode": "#REF-409",
            "type": "user_refund",
            "recipientName": "Kabir Mehta",
            "recipientRole": "User Deposit",
            "orderCode": "Order #RLX-8401",
            "breakdown": ["Sony A7 IV", "Partial Refund (₹1,500 deducted)"],
            "netAmount": 3500,
            "status": "ready",
            "createdAt": "2026-12-08T14:00:00Z",
        },
    ],
    "disputes": [
        {
            "id": "DSP-301",
            "orderCode": "#RLX-8465",
            "productTitle": "Porsche 911 Carrera",
            "userName": "Rohan Verma",
            "providerName": "LuxeDrive Motors",
            "reason": "Late Return & Minor Bumper Scuff",
            "claimAmount": 7500,
            "escrowHeld": 15000,
            "priority": "high",
            "status": "open",
            "resolution": "",
            "createdAt": "2026-12-09T06:00:00Z",
        },
        {
            "id": "DSP-298",
            "orderCode": "#RLX-8401",
            "productTitle": "Sony A7 IV Kit",
            "userName": "Kabir Mehta",
            "providerName": "ProCam Studio",
            "reason": "Missing Lens Hood on Return",
            "claimAmount": 1500,
            "escrowHeld": 5000,
            "priority": "medium",
            "status": "investigating",
            "resolution": "Deduction of ₹1,500 proposed pending photo verification.",
            "createdAt": "2026-12-08T12:00:00Z",
        },
    ],
    "promos": [
        {"id": "PRM-1", "code": "LUX20", "discountText": "20% Off • Up to ₹1,500", "usesCount": 412, "status": "active"},
        {"id": "PRM-2", "code": "FIRST500", "discountText": "₹500 Flat Off", "usesCount": 1240, "status": "active"},
        {"id": "PRM-3", "code": "WEEKENDPRO", "discountText": "₹1,000 Off", "usesCount": 89, "status": "active"},
    ],
    "admins": [
        {"id": "adm_1", "role": "Super Admin", "userControl": True, "providerKyc": True, "payouts": True, "disputes": True, "systemSettings": True, "status": "Full Access"},
        {"id": "adm_2", "role": "KYC Officer", "userControl": True, "providerKyc": True, "payouts": False, "disputes": False, "systemSettings": False, "status": "Restricted"},
        {"id": "adm_3", "role": "Finance Ops", "userControl": False, "providerKyc": False, "payouts": True, "disputes": True, "systemSettings": False, "status": "Restricted"},
        {"id": "adm_4", "role": "Support Lead", "userControl": True, "providerKyc": False, "payouts": False, "disputes": True, "systemSettings": False, "status": "Restricted"},
    ],
    "audit_logs": [
        {"id": "log_1", "message": "Admin approved Apex Luxury GSTIN", "ago": "4m ago"},
        {"id": "log_2", "message": "Escrow ₹5,000 released #RLX-8492", "ago": "12m ago"},
        {"id": "log_3", "message": "Role updated: Rohan V. → Finance Ops", "ago": "28m ago"},
        {"id": "log_4", "message": "Broadcast sent to 42,150 users", "ago": "1h ago"},
    ],
    "settings": {
        "global": {
            "platformControls": {
                "mandatoryUserKyc": True,
                "providerAutoApprove": False,
                "instantUpiCheckout": True,
                "qrOtpHandover": True,
                "emergencyMaintenance": False,
                "minSecurityDeposit": 5000,
                "autoHideBelowRating": True,
            },
            "financialRules": {
                "defaultCommission": 12,
                "userServiceFee": 3,
                "latePenaltyPerDay": 500,
                "gstRate": 18,
                "autoReleaseDeposit24h": True,
                "instantPayoutThreshold": 50000,
            },
            "heroBanner": {
                "title": "",
                "subtitle": "",
                "imageUrl": "",
            },
            "appConfig": {
                "helplinePhone": "+919876543210",
                "minWithdrawalAmount": 500,
                "carouselIntervalSeconds": 3,
                "saleCountdownSeconds": 16335,
                "appVersion": "1.0.0",
                "legalTerms": "Users must complete OTP verification and KYC before renting high-value hardware. Deposits are refunded within 24-48 hours after verified return inspection.",
                "privacyPolicy": "Rentiq collects contact info, delivery addresses, and masked Aadhaar (last 4 digits only) + encrypted KYC documents solely for insured rental verification.",
                "rentalTerms": "Providers verify renter QR/OTP and pre-handover checklist before release. Late fees apply after a 2-hour grace period.",
            },
            "lastModifiedBy": "Aarav Shah",
            "lastModifiedText": "12 mins ago",
        }
    },
    "app_config": {
        "public": {
            "helplinePhone": "+919876543210",
            "minWithdrawalAmount": 500,
            "gstRate": 18,
            "carouselIntervalSeconds": 3,
            "saleCountdownSeconds": 16335,
            "appVersion": "1.0.0",
            "instantUpiCheckout": True,
            "emergencyMaintenance": False,
            "heroBanner": {
                "title": "",
                "subtitle": "",
                "imageUrl": "",
            },
            "legalTerms": "Users must complete OTP verification and KYC before renting high-value hardware.",
            "privacyPolicy": "Rentiq stores only last 4 digits of Aadhaar and secures KYC docs in private storage.",
            "rentalTerms": "Providers verify renter QR/OTP before handover; deposits refund within 24-48h.",
        }
    },
    "banners": [],
    "sales": [],
    "faqs": [],
    "reviews": [],
    "support_tickets": [],
    "chats": [],
    "wallets": {},
    "withdrawals": [],
    "invoices": [],
    "otp_requests": {},
}


_COLLECTION_TTLS: Dict[str, float] = {
    "settings": 600.0,
    "app_config": 600.0,
    "categories": 600.0,
    "faqs": 600.0,
    "banners": 600.0,
    "admins": 600.0,
    "promos": 600.0,
    "products": 300.0,
    "providers": 300.0,
    "users": 300.0,
    "audit_logs": 300.0,
    "reviews": 300.0,
    "notifications": 180.0,
    "admin_sessions": 180.0,
    "bookings": 120.0,
    "transactions": 120.0,
    "payments": 120.0,
    "payouts": 120.0,
    "disputes": 120.0,
    "withdrawals": 120.0,
    "support_tickets": 120.0,
    "chats": 120.0,
}
_STALE_FALLBACK_TTL = 3600.0
_NO_STALE_COLLECTIONS = {"admins", "admin_sessions"}
_QUOTA_BACKOFF_SECONDS = (60.0, 120.0, 300.0, 600.0)


class FirestoreQuotaExceededError(RuntimeError):
    """Raised when Firestore daily quota (429) is exhausted or circuit breaker is open."""

    def __init__(self, retry_after_seconds: int = 120) -> None:
        self.retry_after_seconds = max(1, int(retry_after_seconds))
        super().__init__(
            "Firestore daily free-tier quota exceeded (429). Wait for quota reset or upgrade to Blaze plan."
        )


def _is_quota_error(exc: Exception) -> bool:
    return (
        isinstance(exc, FirestoreQuotaExceededError)
        or "ResourceExhausted" in type(exc).__name__
        or "Quota exceeded" in str(exc)
    )


def _is_plain_value(val: Any) -> bool:
    if val is None or isinstance(val, (str, int, float, bool)):
        return True
    if isinstance(val, list):
        return all(_is_plain_value(v) for v in val)
    if isinstance(val, dict):
        return all(isinstance(k, str) and _is_plain_value(v) for k, v in val.items())
    return False


def _apply_dotted_updates(base: Dict[str, Any], updates: Dict[str, Any]) -> Dict[str, Any]:
    """Apply plain Firestore field updates (including dotted paths) without an extra read."""
    out = dict(base)
    for k, v in updates.items():
        if "." not in k:
            out[k] = v
            continue
        parts = k.split(".")
        cursor = out
        for part in parts[:-1]:
            existing = cursor.get(part)
            nxt = dict(existing) if isinstance(existing, dict) else {}
            cursor[part] = nxt
            cursor = nxt
        cursor[parts[-1]] = v
    return out


class DataStore:
    """Unified repository supporting live Firestore, TTL caching, parallel reads, and local DEMO_MODE."""

    def __init__(self) -> None:
        self._memory: Dict[str, Any] = DEFAULT_SEED
        self._cache: Dict[str, Tuple[float, Any]] = {}
        self._stale_cache: Dict[str, Tuple[float, Any]] = {}
        self._cache_ttl = 300.0  # default 5 min TTL to stay inside Spark free-tier quota
        self._quota_open_until = 0.0
        self._quota_failures = 0

    def _is_quota_circuit_open(self) -> bool:
        return time.monotonic() < self._quota_open_until

    def quota_retry_after_seconds(self) -> int:
        rem = int(self._quota_open_until - time.monotonic())
        return rem if rem > 0 else 0

    def _record_quota_failure(self) -> int:
        idx = min(self._quota_failures, len(_QUOTA_BACKOFF_SECONDS) - 1)
        wait_s = _QUOTA_BACKOFF_SECONDS[idx]
        self._quota_failures = min(self._quota_failures + 1, len(_QUOTA_BACKOFF_SECONDS))
        self._quota_open_until = time.monotonic() + wait_s
        return int(wait_s)

    def _record_quota_success(self) -> None:
        if self._quota_failures or self._quota_open_until:
            self._quota_failures = 0
            self._quota_open_until = 0.0

    @property
    def is_demo(self) -> bool:
        return get_settings().demo_mode

    @staticmethod
    def _collection_from_key(key: str) -> str:
        parts = key.split(":")
        return parts[1] if len(parts) >= 2 else ""

    def _ttl_for_key(self, key: str) -> float:
        return _COLLECTION_TTLS.get(self._collection_from_key(key), self._cache_ttl)

    def _get_cached(self, key: str) -> Optional[Any]:
        if self.is_demo:
            return None
        entry = self._cache.get(key)
        if entry and (time.monotonic() - entry[0]) < self._ttl_for_key(key):
            return entry[1]
        return None

    def _get_stale(self, key: str) -> Optional[Any]:
        if self.is_demo or self._collection_from_key(key) in _NO_STALE_COLLECTIONS:
            return None
        entry = self._stale_cache.get(key)
        if entry and (time.monotonic() - entry[0]) < _STALE_FALLBACK_TTL:
            return entry[1]
        return None

    def _set_cached(self, key: str, value: Any) -> Any:
        if not self.is_demo:
            now = time.monotonic()
            self._cache[key] = (now, value)
            if self._collection_from_key(key) not in _NO_STALE_COLLECTIONS:
                self._stale_cache[key] = (now, value)
        return value

    def invalidate_cache(self, prefix: Optional[str] = None) -> None:
        if prefix is None:
            self._cache.clear()
            self._stale_cache.clear()
        else:
            for k in [k for k in self._cache if k.startswith(prefix)]:
                self._cache.pop(k, None)
            for k in [k for k in self._stale_cache if k.startswith(prefix)]:
                self._stale_cache.pop(k, None)

    def list_collection(
        self,
        name: str,
        limit: Optional[int] = None,
        order_by_desc: Optional[str] = None,
    ) -> List[Dict[str, Any]]:
        if self.is_demo:
            bucket = self._memory.get(name, [])
            items = list(bucket.values()) if isinstance(bucket, dict) else list(bucket)
            if order_by_desc:
                items.sort(key=lambda x: str(x.get(order_by_desc, "")), reverse=True)
            return items[:limit] if limit else items

        cache_key = f"col:{name}:{limit or 'all'}:{order_by_desc or 'none'}"
        cached = self._get_cached(cache_key)
        if cached is not None:
            return list(cached)

        if self._is_quota_circuit_open():
            stale = self._get_stale(cache_key)
            if stale is not None:
                return list(stale)
            raise FirestoreQuotaExceededError(self.quota_retry_after_seconds())

        try:
            query = get_db().collection(name)
            if order_by_desc:
                from google.cloud import firestore as fs_mod

                query = query.order_by(order_by_desc, direction=fs_mod.Query.DESCENDING)
            if limit:
                query = query.limit(limit)
            docs = query.stream()
            items = []
            for d in docs:
                row = d.to_dict() or {}
                row.setdefault("id", d.id)
                items.append(row)
            self._record_quota_success()
            return list(self._set_cached(cache_key, items))
        except Exception as exc:
            if _is_quota_error(exc):
                wait_s = self._record_quota_failure()
                stale = self._get_stale(cache_key)
                if stale is not None:
                    return list(stale)
                raise FirestoreQuotaExceededError(wait_s) from exc
            raise

    def list_collections_parallel(self, names: List[str]) -> Dict[str, List[Dict[str, Any]]]:
        """Fetch multiple independent Firestore collections concurrently."""
        if self.is_demo:
            return {n: self.list_collection(n) for n in names}
        futures = {n: _EXECUTOR.submit(self.list_collection, n) for n in names}
        return {n: fut.result() for n, fut in futures.items()}

    def get_doc(self, collection: str, doc_id: str) -> Optional[Dict[str, Any]]:
        if self.is_demo:
            bucket = self._memory.get(collection)
            if isinstance(bucket, dict):
                val = bucket.get(doc_id)
                return dict(val) if val else None
            if isinstance(bucket, list):
                val = next((x for x in bucket if x.get("id") == doc_id), None)
                return dict(val) if val else None
            return None
        cache_key = f"doc:{collection}:{doc_id}"
        cached = self._get_cached(cache_key)
        if cached is not None:
            return dict(cached)
        if self._is_quota_circuit_open():
            stale = self._get_stale(cache_key)
            if stale is not None:
                return dict(stale)
            raise FirestoreQuotaExceededError(self.quota_retry_after_seconds())
        try:
            snap = get_db().collection(collection).document(doc_id).get()
            self._record_quota_success()
        except Exception as exc:
            if _is_quota_error(exc):
                wait_s = self._record_quota_failure()
                stale = self._get_stale(cache_key)
                if stale is not None:
                    return dict(stale)
                raise FirestoreQuotaExceededError(wait_s) from exc
            raise
        if not snap.exists:
            return None
        data = snap.to_dict() or {}
        data.setdefault("id", snap.id)
        return dict(self._set_cached(cache_key, data))

    def set_doc(self, collection: str, doc_id: str, data: Dict[str, Any], merge: bool = True) -> Dict[str, Any]:
        payload = {**data, "id": doc_id}
        if self.is_demo:
            bucket = self._memory.setdefault(collection, {})
            if isinstance(bucket, dict):
                current = dict(bucket.get(doc_id) or {}) if merge else {}
                current.update(payload)
                bucket[doc_id] = current
                return dict(current)
            existing_idx = next((i for i, x in enumerate(bucket) if x.get("id") == doc_id), None)
            if existing_idx is not None:
                merged = {**bucket[existing_idx], **payload} if merge else payload
                bucket[existing_idx] = merged
                return dict(merged)
            bucket.insert(0, payload)
            return dict(payload)
        get_db().collection(collection).document(doc_id).set(payload, merge=merge)
        self.invalidate_cache(f"col:{collection}")
        self.invalidate_cache(f"doc:{collection}:{doc_id}")
        return payload

    def create_doc(self, collection: str, data: Dict[str, Any], doc_id: Optional[str] = None) -> Dict[str, Any]:
        doc_id = doc_id or str(uuid.uuid4())[:8].upper()
        payload = {**data, "id": doc_id, "createdAt": data.get("createdAt") or now_iso()}
        if self.is_demo:
            bucket = self._memory.setdefault(collection, [])
            if isinstance(bucket, dict):
                bucket[doc_id] = payload
            else:
                bucket.insert(0, payload)
            return payload
        get_db().collection(collection).document(doc_id).set(payload)
        self.invalidate_cache(f"col:{collection}")
        self.invalidate_cache(f"doc:{collection}:{doc_id}")
        return payload

    def update_doc(self, collection: str, doc_id: str, updates: Dict[str, Any]) -> Optional[Dict[str, Any]]:
        if self.is_demo:
            bucket = self._memory.get(collection)
            if isinstance(bucket, dict):
                target = bucket.setdefault(doc_id, {})
                target.update(updates)
                return target
            items = bucket or []
            for item in items:
                if item.get("id") == doc_id:
                    item.update(updates)
                    return item
            return None
        ref = get_db().collection(collection).document(doc_id)
        snap = ref.get()
        if not snap.exists:
            return None
        ref.update(updates)
        self.invalidate_cache(f"col:{collection}")
        self.invalidate_cache(f"doc:{collection}:{doc_id}")
        if _is_plain_value(updates):
            res = _apply_dotted_updates(snap.to_dict() or {}, updates)
            res.setdefault("id", snap.id)
            return res
        after = ref.get()
        res = after.to_dict() or {}
        res.setdefault("id", after.id)
        return res

    def delete_doc(self, collection: str, doc_id: str) -> bool:
        if self.is_demo:
            bucket = self._memory.get(collection)
            if isinstance(bucket, dict):
                return bucket.pop(doc_id, None) is not None
            items = bucket or []
            before = len(items)
            self._memory[collection] = [x for x in items if x.get("id") != doc_id]
            return len(self._memory[collection]) < before
        ref = get_db().collection(collection).document(doc_id)
        if not ref.get().exists:
            return False
        ref.delete()
        self.invalidate_cache(f"col:{collection}")
        self.invalidate_cache(f"doc:{collection}:{doc_id}")
        return True

    def get_cities(self, *, include_inactive: bool = False) -> List[Dict[str, Any]]:
        """Load managed cities from app_config/cities (lazy seed with default Indian cities)."""
        doc = self.get_doc("app_config", "cities")
        items: List[Dict[str, Any]] = []
        if isinstance(doc, dict) and isinstance(doc.get("items"), list):
            items = [dict(x) for x in doc["items"] if isinstance(x, dict) and str(x.get("name") or "").strip()]
        else:
            defaults = [
                ("Ahmedabad", "Gujarat"),
                ("Bengaluru", "Karnataka"),
                ("Chennai", "Tamil Nadu"),
                ("Delhi", "Delhi"),
                ("Hyderabad", "Telangana"),
                ("Jaipur", "Rajasthan"),
                ("Kolkata", "West Bengal"),
                ("Mumbai", "Maharashtra"),
                ("Pune", "Maharashtra"),
                ("Surat", "Gujarat"),
            ]
            seen = set()
            for name, state in defaults:
                slug = f"city_{name.lower().replace(' ', '_')}"
                seen.add(name.lower())
                items.append({"id": slug, "name": name, "state": state, "active": True})
            for col in ("users", "providers"):
                for rec in self.list_collection(col, limit=200):
                    raw = str(rec.get("city") or "").strip()
                    if raw and raw.lower() not in seen and len(raw) <= 60:
                        seen.add(raw.lower())
                        slug = "city_" + "".join(ch if ch.isalnum() else "_" for ch in raw.lower()).strip("_")
                        items.append({"id": slug, "name": raw, "state": "", "active": True})
        items.sort(key=lambda x: str(x.get("name") or "").lower())
        if not include_inactive:
            items = [x for x in items if x.get("active", True) is not False]
        return items

    def assert_valid_city(self, city: Optional[str]) -> None:
        """Reject manual city names that are not in the active cities list."""
        from fastapi import HTTPException

        cleaned = str(city or "").strip()
        if not cleaned:
            return
        active = {str(c.get("name") or "").strip().lower() for c in self.get_cities(include_inactive=False)}
        if active and cleaned.lower() not in active:
            raise HTTPException(
                status_code=400,
                detail=f"Invalid city '{cleaned}'. Please select an active city from the dropdown.",
            )

    def get_maintenance_state(self) -> Dict[str, Any]:
        """Return current emergency maintenance flag and trimmed user-facing message."""
        default_msg = (
            "We are performing scheduled maintenance to improve Rentiq. Please try again shortly."
        )
        global_doc = self.get_doc("settings", "global") or {}
        controls = global_doc.get("platformControls") or {}
        enabled = bool(controls.get("emergencyMaintenance", False))
        raw_msg = str(controls.get("maintenanceMessage") or "").strip()
        return {"enabled": enabled, "message": raw_msg or default_msg}

    def assert_not_in_maintenance(self) -> None:
        """Raise HTTP 503 if global Maintenance Mode is enabled."""
        from fastapi import HTTPException

        state = self.get_maintenance_state()
        if state["enabled"]:
            raise HTTPException(status_code=503, detail=state["message"])

    def sync_public_config(self) -> Dict[str, Any]:
        """Mirror non-sensitive runtime settings into app_config/public."""
        global_doc = self.get_doc("settings", "global") or {}
        controls = global_doc.get("platformControls", {})
        rules = global_doc.get("financialRules", {})
        app_cfg = global_doc.get("appConfig", {})
        default_msg = (
            "We are performing scheduled maintenance to improve Rentiq. Please try again shortly."
        )
        maint_msg = str(controls.get("maintenanceMessage") or "").strip() or default_msg
        public_payload = {
            "helplinePhone": app_cfg.get("helplinePhone", "+919876543210"),
            "minWithdrawalAmount": int(app_cfg.get("minWithdrawalAmount", 500)),
            "gstRate": int(rules.get("gstRate", 18)),
            "carouselIntervalSeconds": int(app_cfg.get("carouselIntervalSeconds", 3)),
            "saleCountdownSeconds": int(app_cfg.get("saleCountdownSeconds", 16335)),
            "appVersion": app_cfg.get("appVersion", "1.0.0"),
            "latest_version": app_cfg.get("latest_version", app_cfg.get("appVersion", "1.0.0")),
            "apk_url": app_cfg.get("apk_url", ""),
            "legalTerms": app_cfg.get("legalTerms", ""),
            "privacyPolicy": app_cfg.get("privacyPolicy", ""),
            "rentalTerms": app_cfg.get("rentalTerms", ""),
            "instantUpiCheckout": bool(controls.get("instantUpiCheckout", True)),
            "emergencyMaintenance": bool(controls.get("emergencyMaintenance", False)),
            "maintenanceMessage": maint_msg,
            "heroBanner": global_doc.get("heroBanner", {}),
            "updatedAt": now_iso(),
        }
        return self.set_doc("app_config", "public", public_payload, merge=True)

    def add_audit(
        self,
        message: str,
        *,
        admin_id: Optional[str] = None,
        action: Optional[str] = None,
        collection: Optional[str] = None,
        doc_id: Optional[str] = None,
        previous_status: Optional[str] = None,
        new_status: Optional[str] = None,
        details: Optional[Dict[str, Any]] = None,
    ) -> None:
        entry: Dict[str, Any] = {
            "id": f"log_{uuid.uuid4().hex[:8]}",
            "message": message,
            "ago": "just now",
            "createdAt": now_iso(),
        }
        if admin_id:
            entry["adminId"] = admin_id
        if action:
            entry["action"] = action
        if collection:
            entry["collection"] = collection
        if doc_id:
            entry["docId"] = doc_id
        if previous_status is not None:
            entry["previousStatus"] = previous_status
        if new_status is not None:
            entry["newStatus"] = new_status
        if details:
            entry["details"] = details
        if self.is_demo:
            self._memory.setdefault("audit_logs", []).insert(0, entry)
        else:
            get_db().collection("audit_logs").document(entry["id"]).set(entry)
            self.invalidate_cache("col:audit_logs")


store = DataStore()
