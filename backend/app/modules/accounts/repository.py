import uuid
from collections.abc import Sequence
from datetime import datetime

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.modules.accounts.models import Account


class AccountRepository:
    def get_by_id(self, db: Session, account_id: uuid.UUID) -> Account | None:
        return db.get(Account, account_id)

    def get_by_id_for_user(
        self, db: Session, account_id: uuid.UUID, user_id: uuid.UUID
    ) -> Account | None:
        stmt = select(Account).where(Account.id == account_id, Account.user_id == user_id)
        return db.execute(stmt).scalar_one_or_none()

    def list_by_user_id(self, db: Session, user_id: uuid.UUID) -> list[Account]:
        stmt = (
            select(Account)
            .where(Account.user_id == user_id)
            .order_by(Account.created_at.asc(), Account.id.asc())
        )
        return list(db.execute(stmt).scalars().all())

    def get_by_account_number(self, db: Session, account_number: str) -> Account | None:
        stmt = select(Account).where(Account.account_number == account_number)
        return db.execute(stmt).scalar_one_or_none()

    def lock_by_ids_ordered(
        self, db: Session, account_ids: Sequence[uuid.UUID]
    ) -> list[Account]:
        """Lock accounts with SELECT ... FOR UPDATE always ordered by id ASC."""
        unique_sorted = sorted(set(account_ids))
        if not unique_sorted:
            return []
        stmt = (
            select(Account)
            .where(Account.id.in_(unique_sorted))
            .order_by(Account.id.asc())
            .with_for_update()
        )
        return list(db.execute(stmt).scalars().all())

    def create(
        self,
        db: Session,
        *,
        user_id: uuid.UUID | None,
        account_number: str,
        account_name: str,
        account_type: str = "EVERYDAY",
        status: str = "ACTIVE",
        currency: str = "GHS",
    ) -> Account:
        account = Account(
            user_id=user_id,
            account_number=account_number,
            account_name=account_name,
            account_type=account_type,
            status=status,
            currency=currency,
            cached_posted_pesewas=0,
            cached_available_pesewas=0,
        )
        db.add(account)
        db.flush()
        return account

    def update_cached_balances(
        self,
        db: Session,
        account_id: uuid.UUID,
        *,
        posted_pesewas: int,
        available_pesewas: int,
    ) -> None:
        account = db.get(Account, account_id)
        if account is None:
            return
        account.cached_posted_pesewas = posted_pesewas
        account.cached_available_pesewas = available_pesewas
        db.flush()

    def set_status(
        self,
        db: Session,
        account: Account,
        *,
        status: str,
        frozen_at: datetime | None,
        freeze_reason: str | None,
    ) -> Account:
        account.status = status
        account.frozen_at = frozen_at
        account.freeze_reason = freeze_reason
        db.flush()
        return account
