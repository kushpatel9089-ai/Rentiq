from typing import Any, Dict, List, Optional
from pydantic import BaseModel, EmailStr, Field


class UserCreate(BaseModel):
    name: str = Field(..., min_length=2, max_length=120)
    email: EmailStr
    phone: str = Field(..., min_length=8, max_length=20)
    city: str = Field(..., min_length=2, max_length=80)
    kycStatus: str = "pending"


class UserUpdate(BaseModel):
    name: Optional[str] = Field(default=None, min_length=2, max_length=120)
    email: Optional[EmailStr] = None
    phone: Optional[str] = Field(default=None, min_length=10, max_length=20)
    city: Optional[str] = Field(default=None, min_length=2, max_length=80)
    kycStatus: Optional[str] = None
    status: Optional[str] = None
    statusReason: Optional[str] = None
    trustScore: Optional[int] = Field(default=None, ge=0, le=100)
    permissions: Optional[Dict[str, bool]] = None


class StatusActionRequest(BaseModel):
    status: str = Field(default="suspended", pattern="^(active|suspended|banned)$")
    reason: Optional[str] = ""


class DepositAdjustRequest(BaseModel):
    amount: int = Field(..., ge=0)
    action: str = Field(..., pattern="^(refund|adjust)$")
    reason: Optional[str] = ""


class ProviderCreate(BaseModel):
    businessName: str = Field(..., min_length=2, max_length=140)
    ownerName: str = Field(..., min_length=2, max_length=120)
    email: Optional[EmailStr] = None
    phone: Optional[str] = None
    category: str
    gstin: str = Field(..., min_length=10, max_length=20)
    commissionRate: int = Field(default=12, ge=0, le=50)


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
    pricePerDay: int = Field(..., ge=1)
    pricePerWeek: Optional[int] = Field(default=None, ge=0)
    pricePerMonth: Optional[int] = Field(default=None, ge=0)
    depositAmount: int = Field(..., ge=0)
    stock: int = Field(default=1, ge=0)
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
    providerId: Optional[str] = None
    providerName: Optional[str] = None
    pricePerDay: Optional[int] = Field(default=None, ge=1)
    pricePerWeek: Optional[int] = Field(default=None, ge=0)
    pricePerMonth: Optional[int] = Field(default=None, ge=0)
    depositAmount: Optional[int] = Field(default=None, ge=0)
    stock: Optional[int] = Field(default=None, ge=0)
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
    maxDailyRate: int = Field(default=2500, ge=0)
    minDepositMultiplier: int = Field(default=10, ge=1)
    kycLevelRequired: str = "KYC Level 1"
    depositLock: bool = False
    imageUrl: Optional[str] = ""
    status: str = "active"


class CategoryUpdate(BaseModel):
    name: Optional[str] = Field(default=None, min_length=2, max_length=80)
    description: Optional[str] = None
    sortOrder: Optional[int] = Field(default=None, ge=0)
    maxDailyRate: Optional[int] = Field(default=None, ge=0)
    minDepositMultiplier: Optional[int] = Field(default=None, ge=1)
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
    latePenaltyPerDay: Optional[int] = Field(default=None, ge=0)
    gstRate: Optional[int] = Field(default=None, ge=0, le=30)
    autoReleaseDeposit24h: Optional[bool] = None
    instantPayoutThreshold: Optional[int] = Field(default=None, ge=0)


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
    minSecurityDeposit: Optional[int] = None
    autoHideBelowRating: Optional[bool] = None
    heroBanner: Optional[Dict[str, Any]] = None
