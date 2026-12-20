import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import and_, or_, select
from sqlalchemy.orm import Session

from app.modules.audit.models import AuditLog


class AuditRepository:
    def insert(
        self,
        db: Session,
        *,
        actor_type: str,
        actor_id: uuid.UUID | None,
        action: str,
        resource_type: str,
        resource_id: str | None,
        details: dict[str, Any],
        request_id: str | None,
    ) -> AuditLog:
        entry = AuditLog(
            actor_type=actor_type,
            actor_id=actor_id,
            action=action,
            resource_type=resource_type,
            resource_id=resource_id,
            details=details,
            request_id=request_id,
        )
        db.add(entry)
        db.flush()
        return entry

    def list_paginated(
        self,
        db: Session,
        *,
        action: str | None = None,
        actor_id: uuid.UUID | None = None,
        cursor: tuple[datetime, uuid.UUID] | None = None,
        limit: int = 20,
    ) -> list[AuditLog]:
        stmt = select(AuditLog)
        if action:
            stmt = stmt.where(AuditLog.action == action.strip())
        if actor_id is not None:
            stmt = stmt.where(AuditLog.actor_id == actor_id)
        if cursor is not None:
            cursor_dt, cursor_id = cursor
            stmt = stmt.where(
                or_(
                    AuditLog.created_at < cursor_dt,
                    and_(AuditLog.created_at == cursor_dt, AuditLog.id < cursor_id),
                )
            )
        stmt = stmt.order_by(AuditLog.created_at.desc(), AuditLog.id.desc()).limit(
            limit + 1
        )
        return list(db.execute(stmt).scalars().all())
