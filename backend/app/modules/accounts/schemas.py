import uuid
from dataclasses import dataclass
from datetime import datetime
from typing import Literal

from pydantic import BaseModel

AccountType = Literal["EVERYDAY", "SYSTEM"]
AccountStatus = Literal["ACTIVE", "FROZEN"]
VirtualCardStatus = Literal["ACTIVE", "FROZEN", "TERMINATED"]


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


class AccountPublicResponse(BaseModel):
    id: uuid.UUID
    account_name: str
    account_number_masked: str
    account_type: AccountType
    status: AccountStatus
    currency: str
    posted_balance_pesewas: int
    active_holds_pesewas: int
    available_balance_pesewas: int
    created_at: datetime


class AccountRevealResponse(BaseModel):
    id: uuid.UUID
    account_number: str
    account_number_masked: str
    mask_after_seconds: int = 8
