import uuid
from datetime import date, datetime
from typing import Any

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.orm import Session

from app.modules.backoffice.models import (
    MakerCheckerRequest,
    OpsEscalation,
    ReconciliationMismatch,
    ReconciliationRun,
    StaffSession,
    StaffUser,
)


class BackofficeRepository:
    # --- Staff Users & Sessions ---
    def get_staff_by_email(self, db: Session, email: str) -> StaffUser | None:
        stmt = select(StaffUser).where(StaffUser.email == email.strip().lower())
        return db.execute(stmt).scalar_one_or_none()

    def get_staff_by_id(self, db: Session, staff_user_id: uuid.UUID) -> StaffUser | None:
        return db.get(StaffUser, staff_user_id)

    def create_staff_session(
        self,
        db: Session,
        *,
        staff_user_id: uuid.UUID,
        refresh_token_hash: str,
        expires_at: datetime,
    ) -> StaffSession:
        session = StaffSession(
            staff_user_id=staff_user_id,
            refresh_token_hash=refresh_token_hash,
            expires_at=expires_at,
        )
        db.add(session)
        db.flush()
        return session

    def get_staff_session_by_id(
        self, db: Session, session_id: uuid.UUID
    ) -> StaffSession | None:
        return db.get(StaffSession, session_id)

    def get_staff_session_by_refresh_hash_for_update(
        self, db: Session, refresh_token_hash: str
    ) -> StaffSession | None:
        stmt = (
            select(StaffSession)
            .where(StaffSession.refresh_token_hash == refresh_token_hash)
            .with_for_update()
        )
        return db.execute(stmt).scalar_one_or_none()

    # --- Escalations ---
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

    def list_escalations(self, db: Session, *, limit: int = 100) -> list[OpsEscalation]:
        stmt = (
            select(OpsEscalation)
            .order_by(OpsEscalation.created_at.desc())
            .limit(limit)
        )
        return list(db.execute(stmt).scalars().all())

    # --- Maker-Checker ---
    def create_maker_checker_request(
        self,
        db: Session,
        *,
        request_type: str,
        target_transaction_id: uuid.UUID | None,
        target_account_id: uuid.UUID | None,
        amount_pesewas: int,
        reason: str,
        maker_staff_id: uuid.UUID,
    ) -> MakerCheckerRequest:
        req = MakerCheckerRequest(
            request_type=request_type,
            target_transaction_id=target_transaction_id,
            target_account_id=target_account_id,
            amount_pesewas=amount_pesewas,
            reason=reason,
            status="PENDING_APPROVAL",
            maker_staff_id=maker_staff_id,
        )
        db.add(req)
        db.flush()
        return req

    def lock_maker_checker_request(
        self, db: Session, request_id: uuid.UUID
    ) -> MakerCheckerRequest | None:
        stmt = (
            select(MakerCheckerRequest)
            .where(MakerCheckerRequest.id == request_id)
            .with_for_update()
        )
        return db.execute(stmt).scalar_one_or_none()

    def list_maker_checker_requests(
        self,
        db: Session,
        *,
        status: str | None = None,
        limit: int = 100,
    ) -> list[MakerCheckerRequest]:
        stmt = select(MakerCheckerRequest)
        if status:
            stmt = stmt.where(MakerCheckerRequest.status == status.strip().upper())
        stmt = stmt.order_by(MakerCheckerRequest.created_at.desc()).limit(limit)
        return list(db.execute(stmt).scalars().all())

    # --- Reconciliation ---
    def create_reconciliation_run(
        self, db: Session, *, run_date: date
    ) -> ReconciliationRun:
        run = ReconciliationRun(run_date=run_date, status="RUNNING")
        db.add(run)
        db.flush()
        return run

    def add_reconciliation_mismatch(
        self,
        db: Session,
        *,
        run_id: uuid.UUID,
        reference: str | None,
        provider_ref: str | None,
        mismatch_type: str,
        ledger_amount_pesewas: int | None,
        provider_amount_pesewas: int | None,
        details: dict[str, Any],
    ) -> ReconciliationMismatch:
        mm = ReconciliationMismatch(
            run_id=run_id,
            reference=reference,
            provider_ref=provider_ref,
            mismatch_type=mismatch_type,
            ledger_amount_pesewas=ledger_amount_pesewas,
            provider_amount_pesewas=provider_amount_pesewas,
            details=details,
        )
        db.add(mm)
        db.flush()
        return mm

    def list_reconciliation_runs(
        self, db: Session, *, limit: int = 50
    ) -> list[ReconciliationRun]:
        stmt = (
            select(ReconciliationRun)
            .order_by(ReconciliationRun.started_at.desc())
            .limit(limit)
        )
        return list(db.execute(stmt).scalars().all())

    def get_reconciliation_run(
        self, db: Session, run_id: uuid.UUID
    ) -> ReconciliationRun | None:
        return db.get(ReconciliationRun, run_id)

    def list_mismatches_for_run(
        self, db: Session, run_id: uuid.UUID
    ) -> list[ReconciliationMismatch]:
        stmt = select(ReconciliationMismatch).where(
            ReconciliationMismatch.run_id == run_id
        )
        return list(db.execute(stmt).scalars().all())
