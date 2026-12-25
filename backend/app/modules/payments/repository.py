import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import and_, or_, select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.orm import Session

from app.modules.payments.models import (
    IdempotencyKey,
    Job,
    OutboxEvent,
    Quote,
    Transaction,
    WebhookReceipt,
)


class PaymentsRepository:
    # --- Quotes ---
    def create_quote(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        account_id: uuid.UUID,
        config_version: int,
        kind: str,
        payload: dict[str, Any],
        amount_pesewas: int,
        fee_pesewas: int,
        total_pesewas: int,
        currency: str,
        expires_at: datetime,
    ) -> Quote:
        quote = Quote(
            user_id=user_id,
            account_id=account_id,
            config_version=config_version,
            kind=kind,
            payload=payload,
            amount_pesewas=amount_pesewas,
            fee_pesewas=fee_pesewas,
            total_pesewas=total_pesewas,
            currency=currency,
            expires_at=expires_at,
        )
        db.add(quote)
        db.flush()
        return quote

    def get_quote_for_update(
        self, db: Session, quote_id: uuid.UUID, user_id: uuid.UUID
    ) -> Quote | None:
        stmt = (
            select(Quote)
            .where(Quote.id == quote_id, Quote.user_id == user_id)
            .with_for_update()
        )
        return db.execute(stmt).scalar_one_or_none()

    # --- Idempotency Keys ---
    def insert_or_lock_idempotency_key(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        scope: str,
        key: str,
        state: str,
        request_hash: str,
    ) -> tuple[IdempotencyKey, bool]:
        ins = (
            pg_insert(IdempotencyKey)
            .values(
                id=uuid.uuid4(),
                user_id=user_id,
                scope=scope,
                key=key,
                state=state,
                request_hash=request_hash,
                response_body={},
            )
            .on_conflict_do_nothing(index_elements=["user_id", "scope", "key"])
            .returning(IdempotencyKey.id)
        )
        inserted_id = db.execute(ins).scalar_one_or_none()
        stmt = (
            select(IdempotencyKey)
            .where(
                IdempotencyKey.user_id == user_id,
                IdempotencyKey.scope == scope,
                IdempotencyKey.key == key,
            )
            .with_for_update()
        )
        row = db.execute(stmt).scalar_one()
        return row, (inserted_id is not None)

    def get_idempotency_key_by_tx_for_update(
        self, db: Session, transaction_id: uuid.UUID
    ) -> IdempotencyKey | None:
        stmt = (
            select(IdempotencyKey)
            .where(IdempotencyKey.transaction_id == transaction_id)
            .with_for_update()
        )
        return db.execute(stmt).scalar_one_or_none()

    # --- Transactions ---
    def create_transaction(
        self,
        db: Session,
        *,
        reference: str,
        user_id: uuid.UUID,
        account_id: uuid.UUID,
        quote_id: uuid.UUID,
        idempotency_key: str,
        kind: str,
        type_label: str,
        counterparty_name: str,
        amount_pesewas: int,
        fee_pesewas: int,
        total_pesewas: int,
        currency: str,
        extra_data: dict[str, Any],
        spending_category: str | None = None,
    ) -> Transaction:
        tx = Transaction(
            reference=reference,
            user_id=user_id,
            account_id=account_id,
            quote_id=quote_id,
            idempotency_key=idempotency_key,
            kind=kind,
            type_label=type_label,
            spending_category=spending_category,
            direction="out",
            counterparty_name=counterparty_name,
            internal_status="CREATED",
            reversal_status="NONE",
            money_deducted=False,
            amount_pesewas=amount_pesewas,
            fee_pesewas=fee_pesewas,
            total_pesewas=total_pesewas,
            currency=currency,
            extra_data=extra_data,
        )
        db.add(tx)
        db.flush()
        return tx

    def get_transaction_by_id(
        self, db: Session, transaction_id: uuid.UUID
    ) -> Transaction | None:
        return db.get(Transaction, transaction_id)

    def get_transaction_for_user(
        self, db: Session, transaction_id: uuid.UUID, user_id: uuid.UUID
    ) -> Transaction | None:
        stmt = select(Transaction).where(
            Transaction.id == transaction_id, Transaction.user_id == user_id
        )
        return db.execute(stmt).scalar_one_or_none()

    def lock_transaction_by_id(
        self, db: Session, transaction_id: uuid.UUID
    ) -> Transaction | None:
        stmt = (
            select(Transaction)
            .where(Transaction.id == transaction_id)
            .with_for_update()
        )
        return db.execute(stmt).scalar_one_or_none()

    def lock_transaction_by_reference(
        self, db: Session, reference: str
    ) -> Transaction | None:
        stmt = (
            select(Transaction)
            .where(Transaction.reference == reference)
            .with_for_update()
        )
        return db.execute(stmt).scalar_one_or_none()

    def list_stuck_pending_transactions(
        self, db: Session, *, older_than: datetime, limit: int = 50
    ) -> list[Transaction]:
        stmt = (
            select(Transaction)
            .where(
                Transaction.internal_status == "PROCESSING",
                Transaction.created_at <= older_than,
            )
            .order_by(Transaction.created_at.asc())
            .limit(limit)
        )
        return list(db.execute(stmt).scalars().all())

    def list_transactions_paginated(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        query: str | None = None,
        tx_type: str | None = None,
        status_filter: str | None = None,
        cursor: tuple[datetime, uuid.UUID] | None = None,
        limit: int = 20,
    ) -> list[Transaction]:
        stmt = select(Transaction).where(Transaction.user_id == user_id)
        if query:
            pattern = f"%{query.strip()}%"
            stmt = stmt.where(
                or_(
                    Transaction.reference.ilike(pattern),
                    Transaction.counterparty_name.ilike(pattern),
                    Transaction.type_label.ilike(pattern),
                )
            )
        if tx_type:
            stmt = stmt.where(Transaction.kind == tx_type.strip().lower())
        if status_filter:
            sf = status_filter.strip().upper()
            if sf == "PENDING":
                stmt = stmt.where(Transaction.internal_status.in_(("CREATED", "PROCESSING")))
            else:
                stmt = stmt.where(Transaction.internal_status == sf)
        if cursor is not None:
            cursor_dt, cursor_id = cursor
            stmt = stmt.where(
                or_(
                    Transaction.created_at < cursor_dt,
                    and_(Transaction.created_at == cursor_dt, Transaction.id < cursor_id),
                )
            )
        stmt = stmt.order_by(Transaction.created_at.desc(), Transaction.id.desc()).limit(
            limit + 1
        )
        return list(db.execute(stmt).scalars().all())

    def list_outgoing_for_reconciliation(
        self, db: Session, *, limit: int = 500
    ) -> list[Transaction]:
        stmt = (
            select(Transaction)
            .where(Transaction.direction == "out")
            .order_by(Transaction.created_at.desc())
            .limit(limit)
        )
        return list(db.execute(stmt).scalars().all())

    # --- Outbox Events ---
    def insert_outbox_event(
        self,
        db: Session,
        *,
        aggregate_type: str,
        aggregate_id: uuid.UUID,
        event_type: str,
        payload: dict[str, Any],
    ) -> OutboxEvent:
        event = OutboxEvent(
            aggregate_type=aggregate_type,
            aggregate_id=aggregate_id,
            event_type=event_type,
            payload=payload,
        )
        db.add(event)
        db.flush()
        return event

    def claim_unpublished_outbox_events(
        self, db: Session, *, limit: int = 20
    ) -> list[OutboxEvent]:
        stmt = (
            select(OutboxEvent)
            .where(OutboxEvent.published_at.is_(None))
            .order_by(OutboxEvent.created_at.asc())
            .limit(limit)
            .with_for_update(skip_locked=True)
        )
        return list(db.execute(stmt).scalars().all())

    # --- Jobs ---
    def enqueue_job_if_missing(
        self,
        db: Session,
        *,
        job_type: str,
        dedupe_key: str,
        payload: dict[str, Any],
        run_after: datetime,
    ) -> bool:
        ins = (
            pg_insert(Job)
            .values(
                id=uuid.uuid4(),
                job_type=job_type,
                dedupe_key=dedupe_key,
                payload=payload,
                status="PENDING",
                attempts=0,
                max_attempts=5,
                run_after=run_after,
            )
            .on_conflict_do_nothing(index_elements=["dedupe_key"])
            .returning(Job.id)
        )
        return db.execute(ins).scalar_one_or_none() is not None

    def claim_due_jobs(
        self, db: Session, *, now: datetime, limit: int = 20
    ) -> list[Job]:
        stmt = (
            select(Job)
            .where(Job.status == "PENDING", Job.run_after <= now)
            .order_by(Job.run_after.asc(), Job.created_at.asc())
            .limit(limit)
            .with_for_update(skip_locked=True)
        )
        jobs = list(db.execute(stmt).scalars().all())
        for job in jobs:
            job.status = "PROCESSING"
            job.locked_at = now
            job.attempts += 1
        db.flush()
        return jobs

    # --- Webhook Receipts ---
    def insert_webhook_receipt_if_new(
        self,
        db: Session,
        *,
        provider_event_id: str,
        signature: str,
        payload: dict[str, Any],
    ) -> bool:
        ins = (
            pg_insert(WebhookReceipt)
            .values(
                id=uuid.uuid4(),
                provider_event_id=provider_event_id,
                signature=signature,
                payload=payload,
            )
            .on_conflict_do_nothing(index_elements=["provider_event_id"])
            .returning(WebhookReceipt.id)
        )
        return db.execute(ins).scalar_one_or_none() is not None
