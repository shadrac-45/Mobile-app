import uuid
from datetime import datetime

from sqlalchemy import and_, or_, select
from sqlalchemy.orm import Session

from app.modules.notifications.models import Alert


class NotificationsRepository:
    def create(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        kind: str,
        category: str,
        severity: str,
        title: str,
        subtitle: str,
        transaction_id: uuid.UUID | None = None,
    ) -> Alert:
        alert = Alert(
            user_id=user_id,
            transaction_id=transaction_id,
            kind=kind,
            category=category,
            severity=severity,
            title=title[:160],
            subtitle=subtitle[:200],
            unread=True,
            resolved=False,
        )
        db.add(alert)
        db.flush()
        return alert

    def list_paginated(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        include_resolved: bool = False,
        cursor: tuple[datetime, uuid.UUID] | None = None,
        limit: int = 20,
    ) -> list[Alert]:
        stmt = select(Alert).where(Alert.user_id == user_id)
        if not include_resolved:
            stmt = stmt.where(Alert.resolved.is_(False))
        if cursor is not None:
            cursor_dt, cursor_id = cursor
            stmt = stmt.where(
                or_(
                    Alert.created_at < cursor_dt,
                    and_(Alert.created_at == cursor_dt, Alert.id < cursor_id),
                )
            )
        stmt = stmt.order_by(Alert.created_at.desc(), Alert.id.desc()).limit(limit + 1)
        return list(db.execute(stmt).scalars().all())

    def get_for_user(
        self, db: Session, user_id: uuid.UUID, alert_id: uuid.UUID
    ) -> Alert | None:
        stmt = select(Alert).where(Alert.id == alert_id, Alert.user_id == user_id)
        return db.execute(stmt).scalar_one_or_none()

    def mark_all_read(self, db: Session, user_id: uuid.UUID) -> int:
        stmt = select(Alert).where(Alert.user_id == user_id, Alert.unread.is_(True))
        rows = list(db.execute(stmt).scalars().all())
        for row in rows:
            row.unread = False
        db.flush()
        return len(rows)

    def resolve_for_transaction(
        self, db: Session, user_id: uuid.UUID, transaction_id: uuid.UUID
    ) -> int:
        stmt = select(Alert).where(
            Alert.user_id == user_id,
            Alert.transaction_id == transaction_id,
            Alert.resolved.is_(False),
        )
        rows = list(db.execute(stmt).scalars().all())
        for row in rows:
            row.resolved = True
            row.unread = False
        db.flush()
        return len(rows)
