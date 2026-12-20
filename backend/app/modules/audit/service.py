import uuid
from typing import Any, cast

from sqlalchemy.orm import Session

from app.core.logging import redact_value, request_id_var
from app.core.pagination import CursorPage, decode_cursor, encode_cursor
from app.modules.audit.models import AuditLog
from app.modules.audit.repository import AuditRepository
from app.modules.audit.schemas import ActorType, AuditEntryDTO


def _to_dto(entry: AuditLog) -> AuditEntryDTO:
    return AuditEntryDTO(
        id=entry.id,
        actor_type=cast(ActorType, entry.actor_type),
        actor_id=entry.actor_id,
        action=entry.action,
        resource_type=entry.resource_type,
        resource_id=entry.resource_id,
        details=dict(entry.details or {}),
        request_id=entry.request_id,
        created_at=entry.created_at,
    )


class AuditService:
    """Append-only audit trail writer with automatic sensitive-field redaction."""

    def __init__(self, repo: AuditRepository | None = None) -> None:
        self._repo = repo or AuditRepository()

    def record(
        self,
        db: Session,
        *,
        actor_type: ActorType,
        actor_id: uuid.UUID | None,
        action: str,
        resource_type: str,
        resource_id: str | None = None,
        details: dict[str, Any] | None = None,
        request_id: str | None = None,
    ) -> AuditEntryDTO:
        raw_details = details or {}
        sanitized = {
            str(k): redact_value(str(k), v) for k, v in raw_details.items()
        }
        req_id: str | None = request_id if request_id is not None else request_id_var.get()
        if req_id == "-":
            req_id = None
        row = self._repo.insert(
            db,
            actor_type=actor_type,
            actor_id=actor_id,
            action=action,
            resource_type=resource_type,
            resource_id=resource_id,
            details=sanitized,
            request_id=req_id,
        )
        return _to_dto(row)

    def list_audit_logs(
        self,
        db: Session,
        *,
        action: str | None = None,
        actor_id: uuid.UUID | None = None,
        limit: int = 20,
        cursor: str | None = None,
    ) -> CursorPage[AuditEntryDTO]:
        decoded = decode_cursor(cursor) if cursor else None
        rows = self._repo.list_paginated(
            db,
            action=action,
            actor_id=actor_id,
            cursor=decoded,
            limit=limit,
        )
        has_more = len(rows) > limit
        page_rows = rows[:limit]
        items = [_to_dto(row) for row in page_rows]
        next_cursor = (
            encode_cursor(page_rows[-1].created_at, page_rows[-1].id)
            if has_more and page_rows
            else None
        )
        return CursorPage(items=items, next_cursor=next_cursor, has_more=has_more)
