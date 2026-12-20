import uuid
from dataclasses import dataclass
from datetime import datetime

from pydantic import BaseModel, ConfigDict, Field


@dataclass(frozen=True, slots=True)
class BankDTO:
    id: uuid.UUID
    code: str
    name: str
    official_name: str | None = None
    search_terms: str | None = None


@dataclass(frozen=True, slots=True)
class DirectoryLookupDTO:
    found: bool
    bank_id: uuid.UUID
    bank_name: str
    account_number: str
    recipient_name: str | None


class BankResponse(BaseModel):
    id: uuid.UUID
    code: str
    name: str
    official_name: str | None = None
    search_terms: str | None = None


class RecipientLookupRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    bank_id: uuid.UUID
    account_number: str = Field(min_length=4, max_length=32)


class RecipientLookupResponse(BaseModel):
    found: bool
    recipient_name: str | None = None
    account_masked: str
    bank_name: str


class CreateRecipientRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    bank_id: uuid.UUID
    account_number: str = Field(min_length=4, max_length=32)
    recipient_name: str = Field(min_length=2, max_length=120)


class RecipientResponse(BaseModel):
    id: uuid.UUID
    bank_id: uuid.UUID
    bank_name: str
    account_masked: str
    recipient_name: str
    created_at: datetime
