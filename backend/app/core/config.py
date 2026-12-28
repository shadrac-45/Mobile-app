import ipaddress
from functools import lru_cache

from pydantic import Field
from pydantic_settings import BaseSettings, SettingsConfigDict

_DEFAULT_SECRET_MARKERS = ("dev-only", "change-me", "placeholder", "example")
_DEFAULT_DB_PASSWORDS = ("emberbank_app_dev_password", "emberbank_dev_password")
_PRIVILEGED_DB_ROLES = ("emberbank_owner", "postgres")


class StartupConfigurationError(RuntimeError):
    """Raised when the service refuses to start due to unsafe configuration."""


class Settings(BaseSettings):
    model_config = SettingsConfigDict(
        env_file=".env",
        env_file_encoding="utf-8",
        extra="ignore",
    )

    app_name: str = "Ember Bank API"
    app_env: str = Field(default="development")
    dev_tools_enabled: bool = Field(default=False)
    scenario_switch_enabled: bool = Field(default=False)
    default_scenario: str = Field(default="auto")

    # Runtime database connection MUST use the least-privilege non-owner role.
    database_url: str = Field(
        default="postgresql+psycopg://emberbank_app:emberbank_app_dev_password@db:5432/emberbank"
    )
    # Table-owning role used strictly by Alembic migrations.
    migration_database_url: str = Field(
        default="postgresql+psycopg://emberbank_owner:emberbank_owner_dev_password@db:5432/emberbank"
    )
    app_db_user: str = Field(default="emberbank_app")
    app_db_password: str = Field(default="emberbank_app_dev_password")

    simulator_base_url: str = Field(default="http://simulator:8010")

    jwt_secret_key: str = Field(
        default="dev-only-change-me-32-bytes-minimum-jwt-secret-key"
    )
    jwt_algorithm: str = Field(default="HS256")
    pin_pepper: str = Field(
        default="dev-only-change-me-32-bytes-minimum-pin-pepper-key"
    )
    webhook_secret: str = Field(
        default="dev-only-change-me-32-bytes-minimum-webhook-secret"
    )

    access_token_expire_minutes: int = Field(default=15)
    refresh_token_expire_days: int = Field(default=7)
    session_inactivity_timeout_seconds: int = Field(default=600)

    cors_origins: str = Field(default="http://localhost:3000,http://localhost:8080")
    trusted_proxy_cidrs: str = Field(
        default="127.0.0.1/32,::1/128,172.16.0.0/12"
    )
    worker_poll_interval_seconds: float = Field(default=2.0)
    worker_heartbeat_path: str = Field(default="/tmp/worker_heartbeat")  # noqa: S108
    pending_escalation_age_seconds: int = Field(default=300)

    @property
    def cors_origin_list(self) -> list[str]:
        return [o.strip() for o in self.cors_origins.split(",") if o.strip()]


def _validate_secret(name: str, value: str, errors: list[str]) -> None:
    stripped = value.strip()
    if not stripped:
        errors.append(f"{name} must not be empty in production.")
        return
    if len(stripped) < 32:
        errors.append(f"{name} must be at least 32 characters in production.")
    lowered = stripped.lower()
    if any(marker in lowered for marker in _DEFAULT_SECRET_MARKERS):
        errors.append(f"{name} must not use a default/placeholder value in production.")


def validate_production_safety(settings: Settings) -> None:
    """Refuse to start in production with unsafe flags, secrets, or DB credentials."""
    if settings.app_env.strip().lower() != "production":
        return

    errors: list[str] = []

    if settings.dev_tools_enabled:
        errors.append("DEV_TOOLS_ENABLED must be false in production.")
    if settings.scenario_switch_enabled:
        errors.append("SCENARIO_SWITCH_ENABLED must be false in production.")
    if settings.default_scenario.strip().lower() != "auto":
        errors.append("DEFAULT_SCENARIO must be 'auto' in production.")

    _validate_secret("JWT_SECRET_KEY", settings.jwt_secret_key, errors)
    _validate_secret("PIN_PEPPER", settings.pin_pepper, errors)
    _validate_secret("WEBHOOK_SECRET", settings.webhook_secret, errors)

    db_url_lower = settings.database_url.lower()
    if any(f"//{role}:" in db_url_lower for role in _PRIVILEGED_DB_ROLES):
        errors.append("DATABASE_URL must not use a privileged/owner role in production.")
    if any(pwd in db_url_lower for pwd in _DEFAULT_DB_PASSWORDS):
        errors.append("DATABASE_URL must not use a default dev password in production.")

    for raw_cidr in settings.trusted_proxy_cidrs.split(","):
        cidr = raw_cidr.strip()
        if not cidr:
            continue
        if cidr == "*":
            errors.append(
                "TRUSTED_PROXY_CIDRS must not use wildcard '*' in production."
            )
            continue
        try:
            net = ipaddress.ip_network(cidr, strict=False)
            if net.prefixlen == 0:
                errors.append(
                    "TRUSTED_PROXY_CIDRS must not trust wildcard 0.0.0.0/0 or ::/0 in production."
                )
        except ValueError:
            errors.append(f"TRUSTED_PROXY_CIDRS contains invalid CIDR '{cidr}'.")

    if errors:
        raise StartupConfigurationError(
            "Unsafe production configuration detected: " + " ".join(errors)
        )


@lru_cache
def get_settings() -> Settings:
    return Settings()
