import uuid
from dataclasses import dataclass
from datetime import date, datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field

from app.modules.accounts.schemas import AccountPublicResponse
from app.modules.backoffice.auth import StaffRole

MakerCheckerRequestType = Literal["REVERSAL", "CREDIT_ADJUSTMENT", "DEBIT_ADJUSTMENT"]
MakerCheckerStatus = Literal["PENDING_APPROVAL", "APPROVED", "REJECTED", "EXECUTED"]


@dataclass(frozen=True, slots=True)
class StaffPrincipal:
    staff_user_id: uuid.UUID
    session_id: uuid.UUID
    role: StaffRole
    email: str
    full_name: str


class StaffSignInRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    email: str = Field(min_length=5, max_length=160)
    password: str = Field(min_length=6, max_length=128)


class StaffRefreshRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    refresh_token: str = Field(min_length=16, max_length=256)


class StaffProfileResponse(BaseModel):
    id: uuid.UUID
    email: str
    full_name: str
    role: StaffRole


class StaffTokenPairResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: Literal["bearer"] = "bearer"  # noqa: S105
    expires_in: int


class StaffAuthResponse(StaffTokenPairResponse):
    staff: StaffProfileResponse


class BackofficeCustomerItem(BaseModel):
    id: uuid.UUID
    full_name: str
    mobile_number: str
    email: str
    region: str
    created_at: datetime
    accounts: list[AccountPublicResponse]


class AccountFreezeRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    reason: str = Field(min_length=4, max_length=200)


class EscalationResponse(BaseModel):
    id: uuid.UUID
    transaction_id: uuid.UUID
    reason: str
    status: str
    assigned_staff_id: uuid.UUID | None
    resolution_note: str | None
    created_at: datetime
    resolved_at: datetime | None


class CreateMakerCheckerRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    request_type: MakerCheckerRequestType
    target_transaction_id: uuid.UUID | None = None
    target_account_id: uuid.UUID | None = None
    amount_pesewas: int = Field(gt=0)
    reason: str = Field(min_length=4, max_length=300)


class MakerCheckerDecisionRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    note: str = Field(default="", max_length=300)


class MakerCheckerResponse(BaseModel):
    id: uuid.UUID
    request_type: str
    target_transaction_id: uuid.UUID | None
    target_account_id: uuid.UUID | None
    amount_pesewas: int
    reason: str
    status: str
    maker_staff_id: uuid.UUID
    checker_staff_id: uuid.UUID | None
    checker_note: str | None
    created_at: datetime
    decided_at: datetime | None


class ReconciliationMismatchResponse(BaseModel):
    id: uuid.UUID
    reference: str | None
    provider_ref: str | None
    mismatch_type: str
    ledger_amount_pesewas: int | None
    provider_amount_pesewas: int | None
    details: dict[str, Any]


class ReconciliationRunResponse(BaseModel):
    id: uuid.UUID
    run_date: date
    status: str
    provider_count: int
    ledger_count: int
    mismatch_count: int
    started_at: datetime
    completed_at: datetime | None


class ReconciliationRunDetailResponse(ReconciliationRunResponse):
    mismatches: list[ReconciliationMismatchResponse]


class AuditLogItemResponse(BaseModel):
    id: uuid.UUID
    actor_type: str
    actor_id: uuid.UUID | None
    action: str
    resource_type: str
    resource_id: str | None
    details: dict[str, Any]
    request_id: str | None
    created_at: datetime
