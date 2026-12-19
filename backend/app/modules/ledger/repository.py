import uuid
from collections.abc import Sequence

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.db.base import utcnow
from app.modules.ledger.models import Hold, LedgerEntry, LedgerJournal
from app.modules.ledger.schemas import JournalLine


class LedgerRepository:
    def get_journal_by_idempotency_ref(
        self, db: Session, idempotency_ref: str
    ) -> LedgerJournal | None:
        stmt = select(LedgerJournal).where(LedgerJournal.idempotency_ref == idempotency_ref)
        return db.execute(stmt).scalar_one_or_none()

    def get_journal_by_id(self, db: Session, journal_id: uuid.UUID) -> LedgerJournal | None:
        return db.get(LedgerJournal, journal_id)

    def get_entries_for_journal(
        self, db: Session, journal_id: uuid.UUID
    ) -> list[LedgerEntry]:
        stmt = (
            select(LedgerEntry)
            .where(LedgerEntry.journal_id == journal_id)
            .order_by(LedgerEntry.created_at.asc(), LedgerEntry.id.asc())
        )
        return list(db.execute(stmt).scalars().all())

    def insert_journal_and_entries(
        self,
        db: Session,
        *,
        journal_type: str,
        description: str,
        currency: str,
        lines: Sequence[JournalLine],
        transaction_id: uuid.UUID | None = None,
        idempotency_ref: str | None = None,
        reverses_journal_id: uuid.UUID | None = None,
    ) -> tuple[LedgerJournal, list[LedgerEntry]]:
        journal = LedgerJournal(
            id=uuid.uuid4(),
            transaction_id=transaction_id,
            reverses_journal_id=reverses_journal_id,
            idempotency_ref=idempotency_ref,
            journal_type=journal_type,
            description=description,
        )
        db.add(journal)
        db.flush()

        entries: list[LedgerEntry] = []
        for line in lines:
            entry = LedgerEntry(
                id=uuid.uuid4(),
                journal_id=journal.id,
                account_id=line.account_id,
                reverses_entry_id=line.reverses_entry_id,
                entry_type=line.entry_type,
                signed_amount_pesewas=line.signed_amount_pesewas,
                currency=currency,
                description=line.description,
            )
            db.add(entry)
            entries.append(entry)
        db.flush()
        return journal, entries

    def compute_posted_balance(self, db: Session, account_id: uuid.UUID) -> int:
        stmt = select(func.coalesce(func.sum(LedgerEntry.signed_amount_pesewas), 0)).where(
            LedgerEntry.account_id == account_id
        )
        return int(db.execute(stmt).scalar_one())

    def compute_active_holds_total(self, db: Session, account_id: uuid.UUID) -> int:
        stmt = select(func.coalesce(func.sum(Hold.amount_pesewas), 0)).where(
            Hold.account_id == account_id,
            Hold.status == "ACTIVE",
        )
        return int(db.execute(stmt).scalar_one())

    def get_hold_by_transaction_id_for_update(
        self, db: Session, transaction_id: uuid.UUID
    ) -> Hold | None:
        stmt = select(Hold).where(Hold.transaction_id == transaction_id).with_for_update()
        return db.execute(stmt).scalar_one_or_none()

    def insert_hold(
        self,
        db: Session,
        *,
        account_id: uuid.UUID,
        transaction_id: uuid.UUID,
        amount_pesewas: int,
        currency: str,
    ) -> Hold:
        hold = Hold(
            id=uuid.uuid4(),
            account_id=account_id,
            transaction_id=transaction_id,
            amount_pesewas=amount_pesewas,
            currency=currency,
            status="ACTIVE",
        )
        db.add(hold)
        db.flush()
        return hold

    def transition_hold(self, db: Session, hold: Hold, new_status: str) -> Hold:
        hold.status = new_status
        hold.released_at = utcnow()
        db.flush()
        return hold

    def get_global_net_sum(self, db: Session) -> int:
        stmt = select(func.coalesce(func.sum(LedgerEntry.signed_amount_pesewas), 0))
        return int(db.execute(stmt).scalar_one())
