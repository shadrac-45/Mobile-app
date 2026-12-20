import uuid
from datetime import datetime

from sqlalchemy import and_, or_, select
from sqlalchemy.orm import Session

from app.modules.recipients.models import Bank, ExternalDirectoryAccount, Recipient


class RecipientsRepository:
    def list_banks(self, db: Session, *, query: str | None = None) -> list[Bank]:
        stmt = select(Bank)
        if query and query.strip():
            pattern = f"%{query.strip()}%"
            stmt = stmt.where(
                or_(
                    Bank.name.ilike(pattern),
                    Bank.official_name.ilike(pattern),
                    Bank.search_terms.ilike(pattern),
                )
            )
        return list(db.execute(stmt.order_by(Bank.name.asc())).scalars().all())

    def get_bank_by_id(self, db: Session, bank_id: uuid.UUID) -> Bank | None:
        return db.get(Bank, bank_id)

    def lookup_directory_account(
        self, db: Session, bank_id: uuid.UUID, account_number: str
    ) -> ExternalDirectoryAccount | None:
        stmt = select(ExternalDirectoryAccount).where(
            ExternalDirectoryAccount.bank_id == bank_id,
            ExternalDirectoryAccount.account_number == account_number,
        )
        return db.execute(stmt).scalar_one_or_none()

    def get_recipient_for_user(
        self, db: Session, user_id: uuid.UUID, recipient_id: uuid.UUID
    ) -> Recipient | None:
        stmt = select(Recipient).where(
            Recipient.id == recipient_id, Recipient.user_id == user_id
        )
        return db.execute(stmt).scalar_one_or_none()

    def get_recipient_by_target(
        self,
        db: Session,
        user_id: uuid.UUID,
        bank_id: uuid.UUID,
        account_number: str,
    ) -> Recipient | None:
        stmt = select(Recipient).where(
            Recipient.user_id == user_id,
            Recipient.bank_id == bank_id,
            Recipient.account_number == account_number,
        )
        return db.execute(stmt).scalar_one_or_none()

    def list_recipients_paginated(
        self,
        db: Session,
        user_id: uuid.UUID,
        *,
        query: str | None,
        cursor: tuple[datetime, uuid.UUID] | None,
        limit: int,
    ) -> list[tuple[Recipient, Bank]]:
        stmt = (
            select(Recipient, Bank)
            .join(Bank, Bank.id == Recipient.bank_id)
            .where(Recipient.user_id == user_id)
        )
        if query:
            pattern = f"%{query.strip()}%"
            stmt = stmt.where(
                or_(
                    Recipient.recipient_name.ilike(pattern),
                    Bank.name.ilike(pattern),
                    Recipient.account_number.ilike(pattern),
                )
            )
        if cursor is not None:
            cursor_dt, cursor_id = cursor
            stmt = stmt.where(
                or_(
                    Recipient.created_at < cursor_dt,
                    and_(Recipient.created_at == cursor_dt, Recipient.id < cursor_id),
                )
            )
        stmt = stmt.order_by(Recipient.created_at.desc(), Recipient.id.desc()).limit(
            limit + 1
        )
        return [(row[0], row[1]) for row in db.execute(stmt).all()]

    def create_recipient(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        bank_id: uuid.UUID,
        account_number: str,
        recipient_name: str,
    ) -> Recipient:
        recipient = Recipient(
            user_id=user_id,
            bank_id=bank_id,
            account_number=account_number,
            recipient_name=recipient_name,
        )
        db.add(recipient)
        db.flush()
        return recipient

    def delete_recipient(self, db: Session, recipient: Recipient) -> None:
        db.delete(recipient)
        db.flush()
