import uuid

from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.orm import Session

from app.modules.backoffice.models import OpsEscalation


class BackofficeRepository:
    def create_escalation_if_missing(
        self,
        db: Session,
        *,
        transaction_id: uuid.UUID,
        reason: str,
    ) -> bool:
        stmt = (
            pg_insert(OpsEscalation)
            .values(
                id=uuid.uuid4(),
                transaction_id=transaction_id,
                reason=reason,
                status="OPEN",
            )
            .on_conflict_do_nothing(index_elements=["transaction_id"])
            .returning(OpsEscalation.id)
        )
        inserted_id = db.execute(stmt).scalar_one_or_none()
        return inserted_id is not None
