from functools import lru_cache
from typing import List
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    """Application configuration loaded from environment variables."""

    app_name: str = "RentLux Admin API"
    api_v1_prefix: str = "/api/v1"
    app_env: str = "development"
    demo_mode: bool = False

    firebase_project_id: str = ""
    firebase_storage_bucket: str = ""
    firebase_service_account_path: str = ""
    firebase_service_account_json: str = ""

    cors_origins: str = "http://localhost:5500,http://127.0.0.1:5500,http://localhost:3000"
    login_rate_limit: str = "10/minute"

    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    @property
    def cors_origin_list(self) -> List[str]:
        return [origin.strip() for origin in self.cors_origins.split(",") if origin.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
