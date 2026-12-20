import uuid

from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.pagination import CursorPage, decode_cursor, encode_cursor
from app.modules.audit.service import AuditService
from app.modules.notifications.models import Alert
from app.modules.notifications.repository import NotificationsRepository
from app.modules.notifications.schemas import AlertResponse, MarkAlertsReadResponse


def _to_response(alert: Alert) -> AlertResponse:
    return AlertResponse(
        id=alert.id,
        transaction_id=alert.transaction_id,
        kind=alert.kind,
        title=alert.title,
        subtitle=alert.subtitle,
        unread=alert.unread,
        resolved=alert.resolved,
        created_at=alert.created_at,
    )


class NotificationsService:
    def __init__(
        self,
        *,
        repo: NotificationsRepository | None = None,
        audit: AuditService | None = None,
    ) -> None:
        self._repo = repo or NotificationsRepository()
        self._audit = audit or AuditService()

    def list_alerts(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        include_resolved: bool = False,
        limit: int = 20,
        cursor: str | None = None,
    ) -> CursorPage[AlertResponse]:
        decoded = decode_cursor(cursor) if cursor else None
        rows = self._repo.list_paginated(
            db,
            user_id=user_id,
            include_resolved=include_resolved,
            cursor=decoded,
            limit=limit,
        )
        has_more = len(rows) > limit
        page_rows = rows[:limit]
        items = [_to_response(r) for r in page_rows]
        next_cursor = (
            encode_cursor(page_rows[-1].created_at, page_rows[-1].id)
            if has_more and page_rows
            else None
        )
        return CursorPage(items=items, next_cursor=next_cursor, has_more=has_more)

    def mark_all_read(self, db: Session, user_id: uuid.UUID) -> MarkAlertsReadResponse:
        updated = self._repo.mark_all_read(db, user_id)
        db.commit()
        return MarkAlertsReadResponse(updated_count=updated)

    def recognise_alert(
        self, db: Session, *, user_id: uuid.UUID, alert_id: uuid.UUID
    ) -> AlertResponse:
        alert = self._repo.get_for_user(db, user_id, alert_id)
        if alert is None:
            raise AppError(
                code="NOT_FOUND",
                title="Alert not found",
                detail="Alert was not found.",
                status_code=404,
            )
        alert.resolved = True
        alert.unread = False
        self._audit.record(
            db,
            actor_type="CUSTOMER",
            actor_id=user_id,
            action="ALERT_RECOGNISED",
            resource_type="alert",
            resource_id=str(alert.id),
            details={"transaction_id": str(alert.transaction_id) if alert.transaction_id else None},
        )
        db.commit()
        return _to_response(alert)

    def resolve_alerts_for_transaction(
        self, db: Session, *, user_id: uuid.UUID, transaction_id: uuid.UUID
    ) -> int:
        return self._repo.resolve_for_transaction(db, user_id, transaction_id)
