import secrets
import uuid
from typing import cast

from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.pagination import CursorPage, decode_cursor, encode_cursor
from app.modules.audit.service import AuditService
from app.modules.disputes.models import DisputeEvent, DisputeReport
from app.modules.disputes.repository import DisputesRepository
from app.modules.disputes.schemas import (
    CreateDisputeRequest,
    DisputeDetailResponse,
    DisputeEventResponse,
    DisputeStatus,
    DisputeSummaryResponse,
)
from app.modules.notifications.service import NotificationsService
from app.modules.payments.service import PaymentService


def _generate_report_ref() -> str:
    return f"NB-RPT-{secrets.randbelow(90000) + 10000}"


def _to_summary(report: DisputeReport) -> DisputeSummaryResponse:
    return DisputeSummaryResponse(
        id=report.id,
        reference=report.reference,
        user_id=report.user_id,
        transaction_id=report.transaction_id,
        title=report.title,
        reason=report.reason,
        status=cast(DisputeStatus, report.status),
        created_at=report.created_at,
        updated_at=report.updated_at,
    )


def _to_detail(
    report: DisputeReport, events: list[DisputeEvent]
) -> DisputeDetailResponse:
    return DisputeDetailResponse(
        id=report.id,
        reference=report.reference,
        user_id=report.user_id,
        transaction_id=report.transaction_id,
        title=report.title,
        reason=report.reason,
        status=cast(DisputeStatus, report.status),
        created_at=report.created_at,
        updated_at=report.updated_at,
        events=[
            DisputeEventResponse(
                id=e.id,
                stage=e.stage,
                description=e.description,
                created_at=e.created_at,
            )
            for e in events
        ],
    )


class DisputesService:
    def __init__(
        self,
        *,
        repo: DisputesRepository | None = None,
        payments: PaymentService | None = None,
        notifications: NotificationsService | None = None,
        audit: AuditService | None = None,
    ) -> None:
        self._repo = repo or DisputesRepository()
        self._payments = payments or PaymentService()
        self._notifications = notifications or NotificationsService()
        self._audit = audit or AuditService()

    def create_dispute(
        self, db: Session, *, user_id: uuid.UUID, payload: CreateDisputeRequest
    ) -> DisputeDetailResponse:
        title = "Account issue report"
        if payload.transaction_id is not None:
            tx = self._payments.get_transaction_for_user_snapshot(
                db, user_id, payload.transaction_id
            )
            if tx is None:
                raise AppError(
                    code="NOT_FOUND",
                    title="Transaction not found",
                    detail="Referenced transaction was not found.",
                    status_code=404,
                )
            title = f"Dispute: {tx.counterparty_name} ({tx.reference})"

        report = self._repo.create_report(
            db,
            reference=_generate_report_ref(),
            user_id=user_id,
            transaction_id=payload.transaction_id,
            title=title[:160],
            reason=payload.reason.strip(),
            status="UNDER_REVIEW",
        )
        ev1 = self._repo.add_event(
            db,
            dispute_id=report.id,
            stage="RECEIVED",
            description="Your report has been received by Ember Bank.",
        )
        ev2 = self._repo.add_event(
            db,
            dispute_id=report.id,
            stage="UNDER_REVIEW",
            description="Our support team is reviewing your report.",
        )
        if payload.transaction_id is not None:
            self._notifications.resolve_alerts_for_transaction(
                db, user_id=user_id, transaction_id=payload.transaction_id
            )
        self._audit.record(
            db,
            actor_type="CUSTOMER",
            actor_id=user_id,
            action="DISPUTE_CREATED",
            resource_type="dispute",
            resource_id=str(report.id),
            details={"reference": report.reference},
        )
        db.commit()
        return _to_detail(report, [ev1, ev2])

    def list_disputes(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        limit: int = 20,
        cursor: str | None = None,
    ) -> CursorPage[DisputeSummaryResponse]:
        decoded = decode_cursor(cursor) if cursor else None
        rows = self._repo.list_paginated(
            db, user_id=user_id, cursor=decoded, limit=limit
        )
        has_more = len(rows) > limit
        page_rows = rows[:limit]
        next_cursor = (
            encode_cursor(page_rows[-1].created_at, page_rows[-1].id)
            if has_more and page_rows
            else None
        )
        return CursorPage(
            items=[_to_summary(r) for r in page_rows],
            next_cursor=next_cursor,
            has_more=has_more,
        )

    def get_dispute(
        self, db: Session, *, user_id: uuid.UUID, dispute_id: uuid.UUID
    ) -> DisputeDetailResponse:
        report = self._repo.get_for_user(db, user_id, dispute_id)
        if report is None:
            raise AppError(
                code="NOT_FOUND",
                title="Dispute not found",
                detail="Dispute report was not found.",
                status_code=404,
            )
        return _to_detail(report, self._repo.list_events(db, report.id))

    def list_all_disputes(
        self,
        db: Session,
        *,
        status: str | None = None,
        limit: int = 20,
        cursor: str | None = None,
    ) -> CursorPage[DisputeSummaryResponse]:
        decoded = decode_cursor(cursor) if cursor else None
        rows = self._repo.list_paginated(
            db, user_id=None, status=status, cursor=decoded, limit=limit
        )
        has_more = len(rows) > limit
        page_rows = rows[:limit]
        next_cursor = (
            encode_cursor(page_rows[-1].created_at, page_rows[-1].id)
            if has_more and page_rows
            else None
        )
        return CursorPage(
            items=[_to_summary(r) for r in page_rows],
            next_cursor=next_cursor,
            has_more=has_more,
        )

    def update_dispute_stage(
        self,
        db: Session,
        *,
        dispute_id: uuid.UUID,
        status: DisputeStatus,
        note: str,
        staff_user_id: uuid.UUID,
    ) -> DisputeDetailResponse:
        report = self._repo.get_by_id(db, dispute_id)
        if report is None:
            raise AppError(
                code="NOT_FOUND",
                title="Dispute not found",
                detail="Dispute report was not found.",
                status_code=404,
            )
        report.status = status
        self._repo.add_event(
            db,
            dispute_id=report.id,
            stage=status,
            description=note.strip(),
        )
        self._audit.record(
            db,
            actor_type="STAFF",
            actor_id=staff_user_id,
            action="DISPUTE_UPDATED_BY_STAFF",
            resource_type="dispute",
            resource_id=str(report.id),
            details={"status": status, "note": note.strip()},
        )
        db.commit()
        return _to_detail(report, self._repo.list_events(db, report.id))
