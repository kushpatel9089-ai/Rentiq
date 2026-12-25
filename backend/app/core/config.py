from functools import lru_cache
from typing import List
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Application configuration loaded exclusively from environment variables."""

    app_name: str = "Rentiq Admin API"
    api_v1_prefix: str = "/api/v1"
    app_env: str = "development"
    demo_mode: bool = False
    app_check_enforce: bool = False

    firebase_project_id: str = "rentiq-8220f"
    firebase_service_account_path: str = ""
    firebase_service_account_json: str = ""

    # Cloudinary Free Tier Storage (keeps Firebase 100% on Spark Free Plan)
    cloudinary_cloud_name: str = ""
    cloudinary_api_key: str = ""
    cloudinary_api_secret: str = ""

    cors_origins: str = (
        "http://localhost:5500,http://127.0.0.1:5500,"
        "https://rentiq-8220f.web.app,https://rentiq-8220f.firebaseapp.com,"
        "https://rentiq-app-8220f.web.app,https://rentiq-app-8220f.firebaseapp.com"
    )
    login_rate_limit: str = "10/minute"
    otp_pepper: str = "dev-only-otp-pepper-override-in-prod"
    otp_expiry_seconds: int = 300
    otp_max_attempts: int = 5
    otp_resend_seconds: int = 30

    smtp_host: str = "smtp.gmail.com"
    smtp_port: int = 465
    rentiq_smtp_email: str = ""
    rentiq_smtp_app_key: str = ""
    resend_api_key: str = ""
    resend_from_email: str = "Rentiq <noreply@rentiq.in>"
    brevo_api_key: str = ""
    brevo_sender_email: str = ""

    razorpay_key_id: str = ""
    razorpay_key_secret: str = ""
    razorpay_webhook_secret: str = ""

    # Free-tier external APIs (never required — automatic fallbacks keep app working at ₹0)
    ors_api_key: str = ""
    gemini_api_key: str = ""
    nominatim_user_agent: str = "RentiqApp/1.0 (support@rentiq.in)"
    nominatim_base_url: str = "https://nominatim.openstreetmap.org"
    ors_base_url: str = "https://api.openrouteservice.org"

    # Server-driven tracking & rental rules
    tracking_fast_test_mode: bool = False
    cron_secret: str = ""
    max_rental_days: int = 90
    admin_session_ttl_minutes: int = 720  # 12 hours absolute session lifetime
    admin_idle_timeout_minutes: int = 30  # 30 minutes inactivity timeout

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    @property
    def cors_origin_list(self) -> List[str]:
        return [origin.strip() for origin in self.cors_origins.split(",") if origin.strip()]

    @property
    def mail_configured(self) -> bool:
        return (
            bool(self.brevo_api_key.strip())
            or bool(self.resend_api_key.strip())
            or (
                bool(self.rentiq_smtp_email.strip())
                and bool(self.rentiq_smtp_app_key.strip())
            )
        )

    @property
    def razorpay_configured(self) -> bool:
        return bool(self.razorpay_key_id.strip()) and bool(self.razorpay_key_secret.strip())

    @property
    def cloudinary_configured(self) -> bool:
        return (
            bool(self.cloudinary_cloud_name.strip())
            and bool(self.cloudinary_api_key.strip())
            and bool(self.cloudinary_api_secret.strip())
        )


@lru_cache
def get_settings() -> Settings:
    return Settings()
