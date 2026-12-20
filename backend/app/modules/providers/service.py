from sqlalchemy.orm import Session

from app.core.config import Settings, get_settings
from app.core.errors import AppError
from app.modules.providers.client import ProviderClient
from app.modules.providers.repository import ProvidersRepository
from app.modules.providers.schemas import ALLOWED_SCENARIOS

_SCENARIO_KEY = "simulator_scenario"


class ProvidersService:
    def __init__(
        self,
        *,
        settings: Settings | None = None,
        repo: ProvidersRepository | None = None,
        client: ProviderClient | None = None,
    ) -> None:
        self._settings = settings or get_settings()
        self._repo = repo or ProvidersRepository()
        self._client = client or ProviderClient(self._settings)

    def get_scenario(self, db: Session) -> str:
        if not self._settings.scenario_switch_enabled:
            return self._settings.default_scenario
        row = self._repo.get_state(db, _SCENARIO_KEY)
        return row.value if row is not None else self._settings.default_scenario

    def set_scenario(self, db: Session, scenario: str) -> str:
        if not (self._settings.dev_tools_enabled and self._settings.scenario_switch_enabled):
            raise AppError(
                code="NOT_FOUND",
                title="Not found",
                detail="Endpoint is not available.",
                status_code=404,
            )
        normalized = scenario.strip().lower()
        if normalized not in ALLOWED_SCENARIOS:
            raise AppError(
                code="VALIDATION_ERROR",
                title="Invalid scenario",
                detail=f"Unsupported scenario '{scenario}'.",
                status_code=422,
            )
        self._repo.upsert_state(db, _SCENARIO_KEY, normalized)
        db.commit()
        return normalized

    def reset_simulator(self) -> None:
        if not self._settings.dev_tools_enabled:
            raise AppError(
                code="NOT_FOUND",
                title="Not found",
                detail="Endpoint is not available.",
                status_code=404,
            )
        self._client.reset()
