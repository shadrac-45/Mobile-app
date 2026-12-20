import uuid
from collections.abc import Sequence
from datetime import UTC, datetime
from typing import cast

from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.core.logging import mask_account_number
from app.modules.accounts.models import Account
from app.modules.accounts.repository import AccountRepository
from app.modules.accounts.schemas import (
    AccountPublicResponse,
    AccountRevealResponse,
    AccountSnapshot,
    AccountStatus,
    AccountType,
)
from app.modules.audit.service import AuditService

REVEAL_MASK_AFTER_SECONDS = 8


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
    def __init__(
        self,
        repo: AccountRepository | None = None,
        audit_service: AuditService | None = None,
    ) -> None:
        self._repo = repo or AccountRepository()
        self._audit = audit_service or AuditService()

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

    def _to_public_response(self, db: Session, account: Account) -> AccountPublicResponse:
        # Lazy import avoids top-level circular dependency with LedgerService.
        from app.modules.ledger.service import LedgerService

        balance = LedgerService(account_service=self).get_balance(db, account.id)
        return AccountPublicResponse(
            id=account.id,
            account_name=account.account_name,
            account_number_masked=mask_account_number(account.account_number),
            account_type=cast(AccountType, account.account_type),
            status=cast(AccountStatus, account.status),
            currency=account.currency,
            posted_balance_pesewas=balance.posted_balance_pesewas,
            active_holds_pesewas=balance.active_holds_pesewas,
            available_balance_pesewas=balance.available_balance_pesewas,
            created_at=account.created_at,
        )

    def list_customer_accounts(
        self, db: Session, user_id: uuid.UUID
    ) -> list[AccountPublicResponse]:
        rows = self._repo.list_by_user_id(db, user_id)
        return [self._to_public_response(db, row) for row in rows]

    def get_customer_account(
        self, db: Session, user_id: uuid.UUID, account_id: uuid.UUID
    ) -> AccountPublicResponse:
        account = self._repo.get_by_id_for_user(db, account_id, user_id)
        if account is None:
            raise AppError(
                code="NOT_FOUND",
                title="Account not found",
                detail="Account was not found.",
                status_code=404,
            )
        return self._to_public_response(db, account)

    def reveal_account_number(
        self, db: Session, user_id: uuid.UUID, account_id: uuid.UUID
    ) -> AccountRevealResponse:
        account = self._repo.get_by_id_for_user(db, account_id, user_id)
        if account is None:
            raise AppError(
                code="NOT_FOUND",
                title="Account not found",
                detail="Account was not found.",
                status_code=404,
            )
        masked = mask_account_number(account.account_number)
        self._audit.record(
            db,
            actor_type="CUSTOMER",
            actor_id=user_id,
            action="ACCOUNT_NUMBER_REVEALED",
            resource_type="account",
            resource_id=str(account.id),
            details={"account_masked": masked},
        )
        db.commit()
        return AccountRevealResponse(
            id=account.id,
            account_number=account.account_number,
            account_number_masked=masked,
            mask_after_seconds=REVEAL_MASK_AFTER_SECONDS,
        )

    def freeze_account(
        self,
        db: Session,
        account_id: uuid.UUID,
        *,
        reason: str,
        staff_user_id: uuid.UUID,
    ) -> AccountSnapshot:
        account = self._repo.get_by_id(db, account_id)
        if account is None:
            raise AppError(
                code="NOT_FOUND",
                title="Account not found",
                detail="Account was not found.",
                status_code=404,
            )
        now = datetime.now(UTC)
        self._repo.set_status(
            db,
            account,
            status="FROZEN",
            frozen_at=now,
            freeze_reason=reason.strip(),
        )
        self._audit.record(
            db,
            actor_type="STAFF",
            actor_id=staff_user_id,
            action="ACCOUNT_FROZEN_BY_STAFF",
            resource_type="account",
            resource_id=str(account.id),
            details={
                "reason": reason.strip(),
                "account_masked": mask_account_number(account.account_number),
            },
        )
        db.commit()
        return _to_snapshot(account)

    def unfreeze_account(
        self,
        db: Session,
        account_id: uuid.UUID,
        *,
        reason: str,
        staff_user_id: uuid.UUID,
    ) -> AccountSnapshot:
        account = self._repo.get_by_id(db, account_id)
        if account is None:
            raise AppError(
                code="NOT_FOUND",
                title="Account not found",
                detail="Account was not found.",
                status_code=404,
            )
        self._repo.set_status(
            db,
            account,
            status="ACTIVE",
            frozen_at=None,
            freeze_reason=None,
        )
        self._audit.record(
            db,
            actor_type="STAFF",
            actor_id=staff_user_id,
            action="ACCOUNT_UNFROZEN_BY_STAFF",
            resource_type="account",
            resource_id=str(account.id),
            details={
                "reason": reason.strip(),
                "account_masked": mask_account_number(account.account_number),
            },
        )
        db.commit()
        return _to_snapshot(account)
