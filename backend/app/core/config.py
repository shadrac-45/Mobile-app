from functools import lru_cache

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_name: str = "Nova Bank API"
    app_env: str = Field(default="development")
    dev_tools_enabled: bool = Field(default=False)

    database_url: str = Field(
        default="postgresql+psycopg://novabank:novabank_dev_password@localhost:5432/novabank"
    )

    jwt_secret_key: str = Field(
        default="dev-only-change-me-32-bytes-minimum-secret-key-nova-bank"
    )
    jwt_algorithm: str = Field(default="HS256")
    access_token_expire_minutes: int = Field(default=15)
    refresh_token_expire_days: int = Field(default=7)
    session_inactivity_timeout_seconds: int = Field(default=600)

    cors_origins: str = Field(
        default="http://localhost:3000,http://localhost:8080,http://127.0.0.1:8080"
    )
    worker_poll_interval_seconds: float = Field(default=2.0)

    @property
    def cors_origin_list(self) -> list[str]:
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


@lru_cache
def get_settings() -> Settings:
    return Settings()
