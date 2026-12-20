import uuid
from collections.abc import Sequence
from typing import cast

from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.modules.accounts.schemas import AccountSnapshot
from app.modules.accounts.service import AccountService
from app.modules.ledger.models import Hold, LedgerEntry, LedgerJournal
from app.modules.ledger.repository import LedgerRepository
from app.modules.ledger.schemas import (
    AccountBalance,
    EntryType,
    HoldRecord,
    HoldStatus,
    JournalLine,
    PostedEntry,
    PostedJournal,
    require_positive_int_pesewas,
)


def _to_posted_journal(
    journal: LedgerJournal, entries: Sequence[LedgerEntry]
) -> PostedJournal:
    return PostedJournal(
        id=journal.id,
        journal_type=journal.journal_type,
        description=journal.description,
        transaction_id=journal.transaction_id,
        reverses_journal_id=journal.reverses_journal_id,
        idempotency_ref=journal.idempotency_ref,
        created_at=journal.created_at,
        entries=tuple(
            PostedEntry(
                id=e.id,
                journal_id=e.journal_id,
                account_id=e.account_id,
                entry_type=cast(EntryType, e.entry_type),
                signed_amount_pesewas=e.signed_amount_pesewas,
                currency=e.currency,
                description=e.description,
                reverses_entry_id=e.reverses_entry_id,
            )
            for e in entries
        ),
    )


def _to_hold_record(hold: Hold) -> HoldRecord:
    return HoldRecord(
        id=hold.id,
        account_id=hold.account_id,
        transaction_id=hold.transaction_id,
        amount_pesewas=hold.amount_pesewas,
        currency=hold.currency,
        status=cast(HoldStatus, hold.status),
        created_at=hold.created_at,
        released_at=hold.released_at,
    )


class LedgerService:
    """Sole writer of double-entry journals, ledger entries, and balance holds."""

    def __init__(
        self,
        repo: LedgerRepository | None = None,
        account_service: AccountService | None = None,
    ) -> None:
        self._repo = repo or LedgerRepository()
        self._accounts = account_service or AccountService()

    def _sync_account_balance(self, db: Session, account_id: uuid.UUID) -> tuple[int, int]:
        posted = self._repo.compute_posted_balance(db, account_id)
        holds = self._repo.compute_active_holds_total(db, account_id)
        available = posted - holds
        self._accounts.sync_cached_balances(
            db,
            account_id,
            posted_pesewas=posted,
            available_pesewas=available,
        )
        return posted, available

    def _lock_and_index_accounts(
        self,
        db: Session,
        account_ids: Sequence[uuid.UUID],
        currency: str,
    ) -> dict[uuid.UUID, AccountSnapshot]:
        unique_ids = sorted(set(account_ids))
        locked = self._accounts.lock_accounts_ordered(db, unique_ids)
        by_id = {acct.id: acct for acct in locked}
        if len(by_id) != len(unique_ids):
            missing = [str(aid) for aid in unique_ids if aid not in by_id]
            raise AppError(
                code="ACCOUNT_NOT_FOUND",
                title="Account not found",
                detail=f"Account(s) not found: {', '.join(missing)}.",
                status_code=404,
            )
        for acct in locked:
            if acct.currency != currency:
                raise AppError(
                    code="CURRENCY_MISMATCH",
                    title="Currency mismatch",
                    detail=f"Account {acct.id} uses {acct.currency}, expected {currency}.",
                    status_code=422,
                )
        return by_id

    def get_balance(self, db: Session, account_id: uuid.UUID) -> AccountBalance:
        acct = self._accounts.get_account(db, account_id)
        if acct is None:
            raise AppError(
                code="ACCOUNT_NOT_FOUND",
                title="Account not found",
                detail=f"Account {account_id} does not exist.",
                status_code=404,
            )
        posted = self._repo.compute_posted_balance(db, account_id)
        holds = self._repo.compute_active_holds_total(db, account_id)
        return AccountBalance(
            account_id=account_id,
            currency=acct.currency,
            posted_balance_pesewas=posted,
            active_holds_pesewas=holds,
            available_balance_pesewas=posted - holds,
        )

    def get_global_net_sum(self, db: Session) -> int:
        return self._repo.get_global_net_sum(db)

    def get_journal_id_by_idempotency_ref(
        self, db: Session, idempotency_ref: str
    ) -> uuid.UUID | None:
        journal = self._repo.get_journal_by_idempotency_ref(db, idempotency_ref)
        return journal.id if journal is not None else None

    def post_journal(
        self,
        db: Session,
        *,
        journal_type: str,
        description: str,
        lines: Sequence[JournalLine],
        currency: str = "GHS",
        transaction_id: uuid.UUID | None = None,
        idempotency_ref: str | None = None,
        reverses_journal_id: uuid.UUID | None = None,
        allow_negative_customer: bool = False,
        ignore_frozen_account: bool = False,
    ) -> PostedJournal:
        """Atomically lock accounts (id ASC), validate balance, and post zero-sum journal."""
        if idempotency_ref is not None:
            existing = self._repo.get_journal_by_idempotency_ref(db, idempotency_ref)
            if existing is not None:
                return _to_posted_journal(
                    existing, self._repo.get_entries_for_journal(db, existing.id)
                )

        if len(lines) < 2:
            raise AppError(
                code="UNBALANCED_JOURNAL",
                title="Unbalanced journal",
                detail="A double-entry journal requires at least two entries.",
                status_code=422,
            )

        net_sum = sum(line.signed_amount_pesewas for line in lines)
        if net_sum != 0:
            raise AppError(
                code="UNBALANCED_JOURNAL",
                title="Unbalanced journal",
                detail=f"Journal entries must sum to zero (got {net_sum} pesewas).",
                status_code=422,
            )

        locked_by_id = self._lock_and_index_accounts(
            db, [line.account_id for line in lines], currency
        )

        # Aggregate net delta per account so multi-leg entries for the same account are exact.
        net_delta_by_account: dict[uuid.UUID, int] = {}
        has_debit_by_account: dict[uuid.UUID, bool] = {}
        for line in lines:
            net_delta_by_account[line.account_id] = (
                net_delta_by_account.get(line.account_id, 0) + line.signed_amount_pesewas
            )
            if line.entry_type == "DEBIT":
                has_debit_by_account[line.account_id] = True

        for account_id, acct in locked_by_id.items():
            if acct.account_type == "SYSTEM":
                continue
            if has_debit_by_account.get(account_id, False) and acct.status == "FROZEN":
                if not ignore_frozen_account:
                    raise AppError(
                        code="ACCOUNT_FROZEN",
                        title="Account frozen",
                        detail="This account is frozen and cannot process debits.",
                        status_code=403,
                    )
            delta = net_delta_by_account[account_id]
            if delta < 0 and not allow_negative_customer:
                posted = self._repo.compute_posted_balance(db, account_id)
                holds = self._repo.compute_active_holds_total(db, account_id)
                available = posted - holds
                if available + delta < 0:
                    raise AppError(
                        code="INSUFFICIENT_FUNDS",
                        title="Insufficient available balance",
                        detail="That is more than your available balance once the fee is added.",
                        status_code=422,
                    )

        journal, entries = self._repo.insert_journal_and_entries(
            db,
            journal_type=journal_type,
            description=description,
            currency=currency,
            lines=lines,
            transaction_id=transaction_id,
            idempotency_ref=idempotency_ref,
            reverses_journal_id=reverses_journal_id,
        )

        for account_id in locked_by_id:
            self._sync_account_balance(db, account_id)

        return _to_posted_journal(journal, entries)

    def post_reversal_journal(
        self,
        db: Session,
        *,
        original_journal_id: uuid.UUID,
        description: str,
        transaction_id: uuid.UUID | None = None,
        idempotency_ref: str | None = None,
    ) -> PostedJournal:
        """Post a new balancing journal reversing every leg of an existing journal."""
        if idempotency_ref is not None:
            existing = self._repo.get_journal_by_idempotency_ref(db, idempotency_ref)
            if existing is not None:
                return _to_posted_journal(
                    existing, self._repo.get_entries_for_journal(db, existing.id)
                )

        orig = self._repo.get_journal_by_id(db, original_journal_id)
        if orig is None:
            raise AppError(
                code="JOURNAL_NOT_FOUND",
                title="Journal not found",
                detail=f"Original journal {original_journal_id} does not exist.",
                status_code=404,
            )

        orig_entries = self._repo.get_entries_for_journal(db, original_journal_id)
        currency = orig_entries[0].currency
        reversal_lines: list[JournalLine] = [
            JournalLine(
                account_id=entry.account_id,
                entry_type="CREDIT" if entry.entry_type == "DEBIT" else "DEBIT",
                amount_pesewas=abs(entry.signed_amount_pesewas),
                description=f"Reversal: {entry.description}",
                reverses_entry_id=entry.id,
            )
            for entry in orig_entries
        ]
        return self.post_journal(
            db,
            journal_type="REVERSAL",
            description=description,
            currency=currency,
            lines=reversal_lines,
            transaction_id=transaction_id or orig.transaction_id,
            idempotency_ref=idempotency_ref,
            reverses_journal_id=orig.id,
            allow_negative_customer=True,
            ignore_frozen_account=True,
        )

    def place_hold(
        self,
        db: Session,
        *,
        account_id: uuid.UUID,
        transaction_id: uuid.UUID,
        amount_pesewas: int,
        currency: str = "GHS",
    ) -> HoldRecord:
        """Lock account (id ASC), verify available funds, and place an active hold."""
        require_positive_int_pesewas(amount_pesewas, "amount_pesewas")
        acct = self._lock_and_index_accounts(db, [account_id], currency)[account_id]

        existing = self._repo.get_hold_by_transaction_id_for_update(db, transaction_id)
        if existing is not None:
            if (
                existing.status == "ACTIVE"
                and existing.account_id == account_id
                and existing.amount_pesewas == amount_pesewas
            ):
                return _to_hold_record(existing)
            raise AppError(
                code="INVALID_STATE_TRANSITION",
                title="Hold already exists",
                detail="A hold with a different state or amount already exists.",
                status_code=409,
            )

        if acct.account_type != "SYSTEM" and acct.status == "FROZEN":
            raise AppError(
                code="ACCOUNT_FROZEN",
                title="Account frozen",
                detail="This account is frozen and cannot place new holds.",
                status_code=403,
            )

        posted = self._repo.compute_posted_balance(db, account_id)
        holds = self._repo.compute_active_holds_total(db, account_id)
        available = posted - holds
        if acct.account_type != "SYSTEM" and available < amount_pesewas:
            raise AppError(
                code="INSUFFICIENT_FUNDS",
                title="Insufficient available balance",
                detail="That is more than your available balance once the fee is added.",
                status_code=422,
            )

        hold = self._repo.insert_hold(
            db,
            account_id=account_id,
            transaction_id=transaction_id,
            amount_pesewas=amount_pesewas,
            currency=currency,
        )
        self._sync_account_balance(db, account_id)
        return _to_hold_record(hold)

    def capture_hold_and_post(
        self,
        db: Session,
        *,
        transaction_id: uuid.UUID,
        journal_type: str,
        description: str,
        credit_legs: Sequence[JournalLine],
        idempotency_ref: str | None = None,
    ) -> PostedJournal:
        """Atomically capture an ACTIVE hold and post its balanced debit/credit journal."""
        if idempotency_ref is not None:
            existing_journal = self._repo.get_journal_by_idempotency_ref(db, idempotency_ref)
            if existing_journal is not None:
                return _to_posted_journal(
                    existing_journal,
                    self._repo.get_entries_for_journal(db, existing_journal.id),
                )

        hold = self._repo.get_hold_by_transaction_id_for_update(db, transaction_id)
        if hold is None:
            raise AppError(
                code="HOLD_NOT_FOUND",
                title="Hold not found",
                detail=f"No hold exists for transaction {transaction_id}.",
                status_code=404,
            )
        if hold.status != "ACTIVE":
            raise AppError(
                code="INVALID_STATE_TRANSITION",
                title="Hold cannot be captured",
                detail=f"Cannot capture hold in state {hold.status}.",
                status_code=409,
            )
        if not credit_legs or any(leg.entry_type != "CREDIT" for leg in credit_legs):
            raise AppError(
                code="UNBALANCED_JOURNAL",
                title="Invalid credit legs",
                detail="Capture requires one or more CREDIT legs.",
                status_code=422,
            )
        credit_total = sum(leg.amount_pesewas for leg in credit_legs)
        if credit_total != hold.amount_pesewas:
            raise AppError(
                code="UNBALANCED_JOURNAL",
                title="Unbalanced capture",
                detail=(
                    f"Credit legs ({credit_total}) must equal hold amount ({hold.amount_pesewas})."
                ),
                status_code=422,
            )

        all_lines: list[JournalLine] = [
            JournalLine(
                account_id=hold.account_id,
                entry_type="DEBIT",
                amount_pesewas=hold.amount_pesewas,
                description=description,
            ),
            *credit_legs,
        ]
        locked_by_id = self._lock_and_index_accounts(
            db, [line.account_id for line in all_lines], hold.currency
        )

        # Mark hold CAPTURED before syncing balances so held funds are converted cleanly.
        self._repo.transition_hold(db, hold, "CAPTURED")

        journal, entries = self._repo.insert_journal_and_entries(
            db,
            journal_type=journal_type,
            description=description,
            currency=hold.currency,
            lines=all_lines,
            transaction_id=transaction_id,
            idempotency_ref=idempotency_ref,
        )

        for account_id in locked_by_id:
            self._sync_account_balance(db, account_id)

        return _to_posted_journal(journal, entries)

    def release_hold(self, db: Session, *, transaction_id: uuid.UUID) -> HoldRecord:
        """Release an ACTIVE hold and restore available balance; idempotent if already RELEASED."""
        hold = self._repo.get_hold_by_transaction_id_for_update(db, transaction_id)
        if hold is None:
            raise AppError(
                code="HOLD_NOT_FOUND",
                title="Hold not found",
                detail=f"No hold exists for transaction {transaction_id}.",
                status_code=404,
            )
        if hold.status == "RELEASED":
            return _to_hold_record(hold)
        if hold.status == "CAPTURED":
            raise AppError(
                code="INVALID_STATE_TRANSITION",
                title="Hold already captured",
                detail="A captured hold cannot be released; post a reversing journal instead.",
                status_code=409,
            )

        self._accounts.lock_accounts_ordered(db, [hold.account_id])
        self._repo.transition_hold(db, hold, "RELEASED")
        self._sync_account_balance(db, hold.account_id)
        return _to_hold_record(hold)
