import pytest

from app.core.config import Settings, StartupConfigurationError, validate_production_safety
from app.main import create_app


def _valid_prod_settings(**overrides: object) -> Settings:
    base: dict[str, object] = {
        "app_env": "production",
        "dev_tools_enabled": False,
        "scenario_switch_enabled": False,
        "default_scenario": "auto",
        "database_url": "postgresql+psycopg://emberbank_runtime:s3cureR4nd0mPass99!@db.prod:5432/ember",
        "jwt_secret_key": "a" * 40,
        "pin_pepper": "b" * 40,
        "webhook_secret": "c" * 40,
    }
    base.update(overrides)
    return Settings(**base)  # type: ignore[arg-type]


def test_production_guard_accepts_safe_config() -> None:
    cfg = _valid_prod_settings()
    validate_production_safety(cfg)
    app = create_app(cfg)
    assert app.docs_url is None
    assert app.redoc_url is None


@pytest.mark.parametrize(
    ("overrides", "expected_fragment"),
    [
        ({"dev_tools_enabled": True}, "DEV_TOOLS_ENABLED"),
        ({"scenario_switch_enabled": True}, "SCENARIO_SWITCH_ENABLED"),
        ({"default_scenario": "weak_connection"}, "DEFAULT_SCENARIO"),
        ({"jwt_secret_key": ""}, "JWT_SECRET_KEY"),
        ({"jwt_secret_key": "short-secret"}, "JWT_SECRET_KEY"),
        (
            {"jwt_secret_key": "dev-only-change-me-32-bytes-minimum-jwt-secret-key"},
            "JWT_SECRET_KEY",
        ),
        ({"pin_pepper": "placeholder-secret-value-at-least-32-bytes"}, "PIN_PEPPER"),
        ({"webhook_secret": ""}, "WEBHOOK_SECRET"),
        (
            {"database_url": "postgresql+psycopg://emberbank_owner:strongpass@db:5432/ember"},
            "privileged/owner role",
        ),
        (
            {
                "database_url": (
                    "postgresql+psycopg://emberbank_app:emberbank_app_dev_password@db:5432/ember"
                )
            },
            "default dev password",
        ),
    ],
)
def test_production_guard_refuses_unsafe_startup(
    overrides: dict[str, object], expected_fragment: str
) -> None:
    cfg = _valid_prod_settings(**overrides)
    with pytest.raises(StartupConfigurationError, match=expected_fragment):
        create_app(cfg)
