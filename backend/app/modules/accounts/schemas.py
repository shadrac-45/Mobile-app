import uuid
from dataclasses import dataclass
from typing import Literal

AccountType = Literal["EVERYDAY", "SYSTEM"]
AccountStatus = Literal["ACTIVE", "FROZEN"]


@dataclass(frozen=True, slots=True)
class AccountSnapshot:
    id: uuid.UUID
    user_id: uuid.UUID | None
    account_number: str
    account_name: str
    account_type: AccountType
    status: AccountStatus
    currency: str
    cached_posted_pesewas: int
    cached_available_pesewas: int
