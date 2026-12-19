import uuid
from collections.abc import Sequence
from typing import cast

from sqlalchemy.orm import Session

from app.modules.accounts.models import Account
from app.modules.accounts.repository import AccountRepository
from app.modules.accounts.schemas import AccountSnapshot, AccountStatus, AccountType


def _to_snapshot(account: Account) -> AccountSnapshot:
    return AccountSnapshot(
        id=account.id,
        user_id=account.user_id,
        account_number=account.account_number,
        account_name=account.account_name,
        account_type=cast(AccountType, account.account_type),
        status=cast(AccountStatus, account.status),
        currency=account.currency,
        cached_posted_pesewas=account.cached_posted_pesewas,
        cached_available_pesewas=account.cached_available_pesewas,
    )


class AccountService:
    def __init__(self, repo: AccountRepository | None = None) -> None:
        self._repo = repo or AccountRepository()

    def get_account(self, db: Session, account_id: uuid.UUID) -> AccountSnapshot | None:
        account = self._repo.get_by_id(db, account_id)
        return _to_snapshot(account) if account is not None else None

    def get_by_account_number(
        self, db: Session, account_number: str
    ) -> AccountSnapshot | None:
        account = self._repo.get_by_account_number(db, account_number)
        return _to_snapshot(account) if account is not None else None

    def lock_accounts_ordered(
        self, db: Session, account_ids: Sequence[uuid.UUID]
    ) -> list[AccountSnapshot]:
        """Lock account rows in deterministic ascending UUID order to avoid deadlocks."""
        rows = self._repo.lock_by_ids_ordered(db, account_ids)
        return [_to_snapshot(row) for row in rows]

    def create_account(
        self,
        db: Session,
        *,
        user_id: uuid.UUID | None,
        account_number: str,
        account_name: str,
        account_type: AccountType = "EVERYDAY",
        status: AccountStatus = "ACTIVE",
        currency: str = "GHS",
    ) -> AccountSnapshot:
        account = self._repo.create(
            db,
            user_id=user_id,
            account_number=account_number,
            account_name=account_name,
            account_type=account_type,
            status=status,
            currency=currency,
        )
        return _to_snapshot(account)

    def sync_cached_balances(
        self,
        db: Session,
        account_id: uuid.UUID,
        *,
        posted_pesewas: int,
        available_pesewas: int,
    ) -> None:
        self._repo.update_cached_balances(
            db,
            account_id,
            posted_pesewas=posted_pesewas,
            available_pesewas=available_pesewas,
        )
