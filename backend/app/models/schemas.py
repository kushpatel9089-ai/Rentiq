import re
from typing import Any, Dict, List, Optional
from pydantic import BaseModel, EmailStr, Field, field_validator

PHONE_10_RE = re.compile(r"^[0-9]{10}$")


def _validate_phone_10(v: Optional[str], *, allow_empty: bool = False) -> Optional[str]:
    if v is None:
        return None
    s = str(v)
    if allow_empty and s == "":
        return ""
    if not PHONE_10_RE.match(s):
        raise ValueError("Phone number must be exactly 10 digits (numbers only).")
    return s


class UserCreate(BaseModel):
    name: str = Field(..., min_length=2, max_length=120)
    email: EmailStr
    phone: str = Field(..., min_length=10, max_length=10)
    city: str = Field(..., min_length=2, max_length=80)
    kycStatus: str = "pending"

    @field_validator("phone")
    @classmethod
    def check_phone(cls, v: str) -> str:
        return _validate_phone_10(v) or ""


class UserUpdate(BaseModel):
    name: Optional[str] = Field(default=None, min_length=2, max_length=120)
    email: Optional[EmailStr] = None
    phone: Optional[str] = Field(default=None, min_length=10, max_length=10)
    city: Optional[str] = Field(default=None, min_length=2, max_length=80)
    kycStatus: Optional[str] = None
    status: Optional[str] = None
    statusReason: Optional[str] = None
    trustScore: Optional[int] = Field(default=None, ge=0, le=100)
    permissions: Optional[Dict[str, bool]] = None

    @field_validator("phone")
    @classmethod
    def check_phone(cls, v: Optional[str]) -> Optional[str]:
        return _validate_phone_10(v)


class StatusActionRequest(BaseModel):
    status: str = Field(default="suspended", pattern="^(active|suspended|banned)$")
    reason: Optional[str] = ""


class DepositAdjustRequest(BaseModel):
    amount: int = Field(..., ge=0, le=999999)
    action: str = Field(..., pattern="^(refund|adjust)$")
    reason: Optional[str] = ""


class ProviderCreate(BaseModel):
    businessName: str = Field(..., min_length=2, max_length=140)
    ownerName: str = Field(..., min_length=2, max_length=120)
    email: Optional[EmailStr] = None
    phone: Optional[str] = None
    category: str
    city: Optional[str] = None
    gstin: str = Field(..., min_length=10, max_length=20)
    commissionRate: int = Field(default=12, ge=0, le=50)

    @field_validator("phone")
    @classmethod
    def check_phone(cls, v: Optional[str]) -> Optional[str]:
        return _validate_phone_10(v, allow_empty=True)


class ProviderControlsUpdate(BaseModel):
    businessName: Optional[str] = Field(default=None, min_length=2, max_length=140)
    ownerName: Optional[str] = Field(default=None, min_length=2, max_length=120)
    email: Optional[EmailStr] = None
    phone: Optional[str] = None
    category: Optional[str] = None
    address: Optional[str] = None
    city: Optional[str] = None
    gstin: Optional[str] = None
    pan: Optional[str] = None
    bankDetails: Optional[Dict[str, Any]] = None
    commissionRate: Optional[int] = Field(default=None, ge=0, le=50)
    status: Optional[str] = None
    statusReason: Optional[str] = None
    kycStatus: Optional[str] = None
    kycRejectedReason: Optional[str] = None
    controls: Optional[Dict[str, bool]] = None

    @field_validator("phone")
    @classmethod
    def check_phone(cls, v: Optional[str]) -> Optional[str]:
        return _validate_phone_10(v, allow_empty=True)


class AdminProfileUpdate(BaseModel):
    name: Optional[str] = Field(default=None, min_length=2, max_length=120)
    avatarUrl: Optional[str] = None


class ProductCreate(BaseModel):
    title: str = Field(..., min_length=2, max_length=140)
    description: Optional[str] = ""
    sku: str = Field(..., min_length=2, max_length=40)
    providerId: str = "PRV-001"
    providerName: str = "Apex Luxury Rentals"
    categoryId: str
    categoryName: str
    customCategory: Optional[str] = Field(default=None, max_length=80)
    pricePerDay: int = Field(..., ge=1, le=999999)
    pricePerWeek: Optional[int] = Field(default=None, ge=0, le=999999)
    pricePerMonth: Optional[int] = Field(default=None, ge=0, le=999999)
    depositAmount: int = Field(..., ge=0, le=999999)
    stock: int = Field(default=1, ge=0)
    quantity: Optional[int] = Field(default=None, ge=0)
    available: bool = True
    specs: Optional[str] = ""
    imageUrl: Optional[str] = ""
    images: List[str] = Field(default_factory=list)
    status: str = "live"
    featured: bool = False
    rating: float = Field(default=4.8, ge=0, le=5)


class ProductUpdate(BaseModel):
    title: Optional[str] = None
    description: Optional[str] = None
    sku: Optional[str] = None
    categoryId: Optional[str] = None
    categoryName: Optional[str] = None
    customCategory: Optional[str] = Field(default=None, max_length=80)
    providerId: Optional[str] = None
    providerName: Optional[str] = None
    pricePerDay: Optional[int] = Field(default=None, ge=1, le=999999)
    pricePerWeek: Optional[int] = Field(default=None, ge=0, le=999999)
    pricePerMonth: Optional[int] = Field(default=None, ge=0, le=999999)
    depositAmount: Optional[int] = Field(default=None, ge=0, le=999999)
    stock: Optional[int] = Field(default=None, ge=0)
    quantity: Optional[int] = Field(default=None, ge=0)
    available: Optional[bool] = None
    specs: Optional[str] = None
    imageUrl: Optional[str] = None
    images: Optional[List[str]] = None
    status: Optional[str] = None
    featured: Optional[bool] = None
    flagReason: Optional[str] = None
    rating: Optional[float] = Field(default=None, ge=0, le=5)


class BulkProductAction(BaseModel):
    productIds: List[str]
    action: str = Field(..., pattern="^(approve|remove|unlist)$")


class CategoryCreate(BaseModel):
    name: str = Field(..., min_length=2, max_length=80)
    description: Optional[str] = ""
    sortOrder: int = Field(default=0, ge=0)
    maxDailyRate: int = Field(default=2500, ge=0, le=999999)
    minDepositMultiplier: int = Field(default=10, ge=1, le=999999)
    kycLevelRequired: str = "KYC Level 1"
    depositLock: bool = False
    imageUrl: Optional[str] = ""
    status: str = "active"


class CategoryUpdate(BaseModel):
    name: Optional[str] = Field(default=None, min_length=2, max_length=80)
    description: Optional[str] = None
    sortOrder: Optional[int] = Field(default=None, ge=0)
    maxDailyRate: Optional[int] = Field(default=None, ge=0, le=999999)
    minDepositMultiplier: Optional[int] = Field(default=None, ge=1, le=999999)
    kycLevelRequired: Optional[str] = None
    depositLock: Optional[bool] = None
    imageUrl: Optional[str] = None
    status: Optional[str] = None


class BookingStageUpdate(BaseModel):
    stage: str
    note: Optional[str] = ""


class BookingOverrideRequest(BaseModel):
    action: str = Field(..., pattern="^(override_qr|reassign_courier|extend_dates|force_cancel)$")
    courierName: Optional[str] = None
    extendDays: Optional[int] = Field(default=None, ge=1, le=30)
    reason: Optional[str] = ""


class TransactionActionRequest(BaseModel):
    action: str = Field(..., pattern="^(release|hold|refund|inspect)$")
    note: Optional[str] = ""


class FinancialRulesUpdate(BaseModel):
    defaultCommission: Optional[int] = Field(default=None, ge=0, le=50)
    userServiceFee: Optional[int] = Field(default=None, ge=0, le=30)
    latePenaltyPerDay: Optional[int] = Field(default=None, ge=0, le=999999)
    gstRate: Optional[int] = Field(default=None, ge=0, le=30)
    autoReleaseDeposit24h: Optional[bool] = None
    instantPayoutThreshold: Optional[int] = Field(default=None, ge=0, le=999999)


class DisputeResolveRequest(BaseModel):
    status: str = Field(..., pattern="^(open|investigating|resolved)$")
    resolution: str = Field(..., min_length=3, max_length=500)
    refundAmount: Optional[int] = Field(default=0, ge=0)


class PromoCreate(BaseModel):
    code: str = Field(..., min_length=3, max_length=24)
    discountText: str
    discountType: str = "percent"
    discountValue: int = Field(..., ge=1)
    maxDiscount: int = Field(default=1500, ge=0)


class BroadcastRequest(BaseModel):
    audience: str = Field(..., pattern="^(all_users|all_providers|both|city)$")
    city: Optional[str] = ""
    title: str = Field(..., min_length=2, max_length=120)
    body: str = Field(..., min_length=2, max_length=500)
    channels: Dict[str, bool] = Field(default_factory=lambda: {"push": True, "sms": False, "email": False})
    scheduleAt: Optional[str] = None


class AdminInviteRequest(BaseModel):
    name: str = Field(..., min_length=2, max_length=120)
    email: EmailStr
    role: str = Field(..., pattern="^(super_admin|kyc_officer|finance_ops|support_lead)$")


class PlatformControlsUpdate(BaseModel):
    mandatoryUserKyc: Optional[bool] = None
    providerAutoApprove: Optional[bool] = None
    instantUpiCheckout: Optional[bool] = None
    qrOtpHandover: Optional[bool] = None
    emergencyMaintenance: Optional[bool] = None
    maintenanceMessage: Optional[str] = Field(default=None, max_length=240)
    minSecurityDeposit: Optional[int] = None
    autoHideBelowRating: Optional[bool] = None
    heroBanner: Optional[Dict[str, Any]] = None


class SendOtpRequest(BaseModel):
    email: EmailStr
    role: str = Field(default="user", pattern="^(user|provider)$")


class RegistrationMeta(BaseModel):
    fullName: str = Field(..., min_length=2, max_length=120)
    phone: str = Field(default="", max_length=10)
    companyName: Optional[str] = Field(default=None, max_length=140)
    rentalCategory: Optional[str] = Field(default=None, max_length=100)
    gstin: Optional[str] = Field(default=None, max_length=20)

    @field_validator("phone")
    @classmethod
    def check_phone(cls, v: str) -> str:
        return _validate_phone_10(v, allow_empty=True) or ""


class VerifyOtpRequest(BaseModel):
    email: EmailStr
    otp: str = Field(..., pattern="^[0-9]{5}$")
    role: str = Field(default="user", pattern="^(user|provider)$")
    registration: Optional[RegistrationMeta] = None


class SessionSyncRequest(BaseModel):
    role: str = Field(default="user", pattern="^(user|provider)$")
    registration: Optional[RegistrationMeta] = None
    fcmToken: Optional[str] = None
    provider: Optional[str] = Field(default=None, max_length=40)
    photoUrl: Optional[str] = Field(default=None, max_length=1000)


class FcmTokenRequest(BaseModel):
    token: str = Field(..., min_length=10, max_length=512)
    role: str = Field(default="user", pattern="^(user|provider)$")


class KycSubmitRequest(BaseModel):
    aadhaarLast4: str = Field(..., pattern="^[0-9]{4}$")
    frontStoragePath: str = Field(..., min_length=5, max_length=400)
    selfieStoragePath: str = Field(..., min_length=5, max_length=400)


class AdminKycDecisionRequest(BaseModel):
    target: str = Field(default="user", pattern="^(user|provider)$")
    approved: bool
    reason: Optional[str] = Field(default="", max_length=300)


class BookingQuoteRequest(BaseModel):
    productId: str
    planType: str = Field(default="days", pattern="^(days|week|month)$")
    startDate: str = Field(..., pattern="^\\d{4}-\\d{2}-\\d{2}$")
    endDate: str = Field(..., pattern="^\\d{4}-\\d{2}-\\d{2}$")
    quantity: int = Field(default=1, ge=1, le=10)
    promoCode: Optional[str] = None


class BookingCreateRequest(BaseModel):
    productId: str
    planType: str = Field(default="days", pattern="^(days|week|month)$")
    startDate: str = Field(..., pattern="^\\d{4}-\\d{2}-\\d{2}$")
    endDate: str = Field(..., pattern="^\\d{4}-\\d{2}-\\d{2}$")
    quantity: int = Field(default=1, ge=1, le=10)
    paymentMethod: str = Field(default="upi", pattern="^(upi|card|netBanking|wallets)$")
    addressSnapshot: Dict[str, Any]
    promoCode: Optional[str] = None
    paymentGatewayPaymentId: Optional[str] = None
    paymentGatewayOrderId: Optional[str] = None


class BookingClientStatusUpdate(BaseModel):
    action: str = Field(
        ...,
        pattern="^(confirm|decline|quality_check|out_for_delivery|handover_verify|complete_return|cancel)$",
    )
    otp: Optional[str] = None
    returnCondition: Optional[str] = Field(default="good", pattern="^(good|minorWear|damaged)$")
    returnPhotos: List[str] = Field(default_factory=list)
    damageDeduction: int = Field(default=0, ge=0)
    reason: Optional[str] = ""


class PaymentOrderRequest(BaseModel):
    bookingId: str


class PaymentVerifyRequest(BaseModel):
    bookingId: str
    razorpayOrderId: str
    razorpayPaymentId: str
    razorpaySignature: str


class ReviewCreateRequest(BaseModel):
    bookingId: str
    rating: float = Field(..., ge=1, le=5)
    tags: List[str] = Field(default_factory=list)
    comment: str = Field(..., min_length=2, max_length=1000)
    photoUrls: List[str] = Field(default_factory=list)


class ProviderProductCreateRequest(BaseModel):
    title: str = Field(..., min_length=2, max_length=140)
    categoryId: str
    categoryName: str
    customCategory: Optional[str] = Field(default=None, max_length=80)
    pricePerDay: int = Field(..., ge=1, le=999999)
    pricePerWeek: Optional[int] = Field(default=None, ge=0, le=999999)
    pricePerMonth: Optional[int] = Field(default=None, ge=0, le=999999)
    depositAmount: int = Field(..., ge=0, le=999999)
    description: str = Field(default="", max_length=2000)
    specifications: Dict[str, str] = Field(default_factory=dict)
    stock: int = Field(default=1, ge=0)
    quantity: Optional[int] = Field(default=None, ge=0)
    instantBooking: bool = True
    isDraft: bool = False
    images: List[str] = Field(default_factory=list)


class ProviderProductUpdateRequest(BaseModel):
    title: Optional[str] = None
    categoryId: Optional[str] = None
    categoryName: Optional[str] = None
    pricePerDay: Optional[int] = Field(default=None, ge=1, le=999999)
    pricePerWeek: Optional[int] = Field(default=None, ge=0, le=999999)
    pricePerMonth: Optional[int] = Field(default=None, ge=0, le=999999)
    depositAmount: Optional[int] = Field(default=None, ge=0, le=999999)
    description: Optional[str] = None
    stock: Optional[int] = Field(default=None, ge=0)
    quantity: Optional[int] = Field(default=None, ge=0)
    available: Optional[bool] = None
    instantBooking: Optional[bool] = None
    status: Optional[str] = None
    blockedDates: Optional[List[str]] = None
    images: Optional[List[str]] = None


class ProviderProfileMeUpdate(BaseModel):
    businessName: Optional[str] = Field(default=None, min_length=2, max_length=140)
    ownerName: Optional[str] = Field(default=None, min_length=2, max_length=120)
    email: Optional[EmailStr] = None
    phone: Optional[str] = None
    gstin: Optional[str] = Field(default=None, min_length=10, max_length=20)
    avatarUrl: Optional[str] = None
    pickupZone: Optional[str] = None
    sameDayHandoff: Optional[bool] = None
    serviceRadiusKm: Optional[int] = Field(default=None, ge=1, le=200)
    bankAccount: Optional[Dict[str, Any]] = None

    @field_validator("phone")
    @classmethod
    def check_phone(cls, v: Optional[str]) -> Optional[str]:
        return _validate_phone_10(v, allow_empty=True)


class WithdrawalCreateRequest(BaseModel):
    amount: int = Field(..., ge=1, le=999999)
    destinationKind: str = Field(..., pattern="^(bank|upi)$")


class AdminWithdrawalUpdate(BaseModel):
    status: str = Field(..., pattern="^(processing|completed|failed)$")
    utrNumber: Optional[str] = None
    failureReason: Optional[str] = None


class AdminProductApproveRequest(BaseModel):
    approved: bool
    flagReason: Optional[str] = ""


class ChatStartRequest(BaseModel):
    providerId: str
    productId: Optional[str] = None
    bookingId: Optional[str] = None
    productTitle: Optional[str] = None


class ChatReportRequest(BaseModel):
    reason: str = Field(..., min_length=3, max_length=400)


class SupportTicketCreate(BaseModel):
    subject: str = Field(..., min_length=2, max_length=160)
    message: str = Field(..., min_length=5, max_length=20000)
    bookingId: Optional[str] = None


class AdminSupportTicketUpdate(BaseModel):
    status: str = Field(..., pattern="^(open|in_progress|resolved|closed)$")
    adminReply: Optional[str] = Field(default="", max_length=1000)


class BannerPayload(BaseModel):
    title: str = Field(..., min_length=2, max_length=120)
    subtitle: str = Field(default="", max_length=160)
    pricePerDayLabel: str = Field(default="", max_length=40)
    ctaLabel: Optional[str] = Field(default=None, max_length=40)
    imageUrl: str = Field(..., min_length=3, max_length=600)
    productId: Optional[str] = None
    categoryId: Optional[str] = None
    targetCategoryName: Optional[str] = None
    targetType: Optional[str] = Field(default=None, pattern="^(product|category|sale|external)$")
    targetId: Optional[str] = Field(default=None, max_length=200)
    targetUrl: Optional[str] = Field(default=None, max_length=600)
    accentColorHex: Optional[str] = Field(default=None, max_length=16)
    hideTextOverlay: bool = False
    previousImageUrl: Optional[str] = Field(default=None, max_length=600)
    sortOrder: int = Field(default=0, ge=0)
    active: bool = True


class SaleCampaignPayload(BaseModel):
    title: str = Field(..., min_length=2, max_length=120)
    type: str = Field(default="flash_sale", pattern="^(flash_sale|top_value)$")
    productIds: List[str] = Field(default_factory=list)
    discountPercent: int = Field(default=15, ge=0, le=90)
    badgeLabel: str = Field(default="LIMITED DEAL", max_length=40)
    endsAt: str
    active: bool = True


class FaqPayload(BaseModel):
    question: str = Field(..., min_length=4, max_length=200)
    answer: str = Field(..., min_length=4, max_length=1500)
    category: str = Field(default="General", max_length=60)
    sortOrder: int = Field(default=0, ge=0)
    active: bool = True


class AppConfigUpdate(BaseModel):
    helplinePhone: Optional[str] = None
    minWithdrawalAmount: Optional[int] = Field(default=None, ge=1, le=999999)
    carouselIntervalSeconds: Optional[int] = Field(default=None, ge=1, le=30)
    saleCountdownSeconds: Optional[int] = Field(default=None, ge=60)
    appVersion: Optional[str] = None
    latest_version: Optional[str] = None
    apk_url: Optional[str] = None
    legalTerms: Optional[str] = None
    privacyPolicy: Optional[str] = None
    rentalTerms: Optional[str] = None

    @field_validator("helplinePhone")
    @classmethod
    def check_phone(cls, v: Optional[str]) -> Optional[str]:
        return _validate_phone_10(v, allow_empty=True)


class CityCreateRequest(BaseModel):
    name: str = Field(..., min_length=2, max_length=80)
    state: Optional[str] = Field(default="", max_length=80)
    active: bool = True


class CityUpdateRequest(BaseModel):
    name: Optional[str] = Field(default=None, min_length=2, max_length=80)
    state: Optional[str] = Field(default=None, max_length=80)
    active: Optional[bool] = None


class TargetedNotificationRequest(BaseModel):
    recipientUid: Optional[str] = None
    audience: Optional[str] = Field(default=None, pattern="^(all_users|all_providers|both|city)$")
    city: Optional[str] = ""
    title: str = Field(..., min_length=2, max_length=120)
    body: str = Field(..., min_length=2, max_length=500)
    category: str = Field(default="offer")
    targetRoute: str = Field(default="/notifications")
    refId: Optional[str] = None
    sendPush: bool = True
