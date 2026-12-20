import uuid
from datetime import datetime

from sqlalchemy import and_, or_, select
from sqlalchemy.orm import Session

from app.modules.disputes.models import DisputeEvent, DisputeReport


class DisputesRepository:
    def create_report(
        self,
        db: Session,
        *,
        reference: str,
        user_id: uuid.UUID,
        transaction_id: uuid.UUID | None,
        title: str,
        reason: str,
        status: str = "UNDER_REVIEW",
    ) -> DisputeReport:
        report = DisputeReport(
            reference=reference,
            user_id=user_id,
            transaction_id=transaction_id,
            title=title,
            reason=reason,
            status=status,
        )
        db.add(report)
        db.flush()
        return report

    def add_event(
        self,
        db: Session,
        *,
        dispute_id: uuid.UUID,
        stage: str,
        description: str,
    ) -> DisputeEvent:
        event = DisputeEvent(
            dispute_id=dispute_id,
            stage=stage,
            description=description,
        )
        db.add(event)
        db.flush()
        return event

    def get_by_id(self, db: Session, dispute_id: uuid.UUID) -> DisputeReport | None:
        return db.get(DisputeReport, dispute_id)

    def get_for_user(
        self, db: Session, user_id: uuid.UUID, dispute_id: uuid.UUID
    ) -> DisputeReport | None:
        stmt = select(DisputeReport).where(
            DisputeReport.id == dispute_id, DisputeReport.user_id == user_id
        )
        return db.execute(stmt).scalar_one_or_none()

    def list_events(self, db: Session, dispute_id: uuid.UUID) -> list[DisputeEvent]:
        stmt = (
            select(DisputeEvent)
            .where(DisputeEvent.dispute_id == dispute_id)
            .order_by(DisputeEvent.created_at.asc(), DisputeEvent.id.asc())
        )
        return list(db.execute(stmt).scalars().all())

    def list_paginated(
        self,
        db: Session,
        *,
        user_id: uuid.UUID | None = None,
        status: str | None = None,
        cursor: tuple[datetime, uuid.UUID] | None = None,
        limit: int = 20,
    ) -> list[DisputeReport]:
        stmt = select(DisputeReport)
        if user_id is not None:
            stmt = stmt.where(DisputeReport.user_id == user_id)
        if status:
            stmt = stmt.where(DisputeReport.status == status.strip().upper())
        if cursor is not None:
            cursor_dt, cursor_id = cursor
            stmt = stmt.where(
                or_(
                    DisputeReport.created_at < cursor_dt,
                    and_(DisputeReport.created_at == cursor_dt, DisputeReport.id < cursor_id),
                )
            )
        stmt = stmt.order_by(
            DisputeReport.created_at.desc(), DisputeReport.id.desc()
        ).limit(limit + 1)
        return list(db.execute(stmt).scalars().all())
