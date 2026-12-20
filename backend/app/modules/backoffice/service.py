import uuid

from sqlalchemy.orm import Session

from app.modules.backoffice.repository import BackofficeRepository


class BackofficeService:
    """Back office operations service (full endpoints implemented in Phase 5)."""

    def __init__(self, repo: BackofficeRepository | None = None) -> None:
        self._repo = repo or BackofficeRepository()

    def create_escalation_if_missing(
        self,
        db: Session,
        *,
        transaction_id: uuid.UUID,
        reason: str,
    ) -> bool:
        return self._repo.create_escalation_if_missing(
            db, transaction_id=transaction_id, reason=reason
        )
