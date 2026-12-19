import uuid
from dataclasses import dataclass
from datetime import datetime
from typing import Literal

EntryType = Literal["DEBIT", "CREDIT"]
HoldStatus = Literal["ACTIVE", "CAPTURED", "RELEASED"]


def require_positive_int_pesewas(value: int, field_name: str = "amount_pesewas") -> int:
    """Reject booleans, floats, strings, zero, or negative monetary amounts."""
    if isinstance(value, bool) or not isinstance(value, int) or value <= 0:
        raise ValueError(f"{field_name} must be a positive integer (pesewas).")
    return value


@dataclass(frozen=True, slots=True)
class JournalLine:
    account_id: uuid.UUID
    entry_type: EntryType
    amount_pesewas: int
    description: str
    reverses_entry_id: uuid.UUID | None = None

    def __post_init__(self) -> None:
        require_positive_int_pesewas(self.amount_pesewas, "amount_pesewas")

    @property
    def signed_amount_pesewas(self) -> int:
        return self.amount_pesewas if self.entry_type == "CREDIT" else -self.amount_pesewas


@dataclass(frozen=True, slots=True)
class PostedEntry:
    id: uuid.UUID
    journal_id: uuid.UUID
    account_id: uuid.UUID
    entry_type: EntryType
    signed_amount_pesewas: int
    currency: str
    description: str
    reverses_entry_id: uuid.UUID | None


@dataclass(frozen=True, slots=True)
class PostedJournal:
    id: uuid.UUID
    journal_type: str
    description: str
    transaction_id: uuid.UUID | None
    reverses_journal_id: uuid.UUID | None
    idempotency_ref: str | None
    created_at: datetime
    entries: tuple[PostedEntry, ...]


@dataclass(frozen=True, slots=True)
class AccountBalance:
    account_id: uuid.UUID
    currency: str
    posted_balance_pesewas: int
    active_holds_pesewas: int
    available_balance_pesewas: int


@dataclass(frozen=True, slots=True)
class HoldRecord:
    id: uuid.UUID
    account_id: uuid.UUID
    transaction_id: uuid.UUID
    amount_pesewas: int
    currency: str
    status: HoldStatus
    created_at: datetime
    released_at: datetime | None
