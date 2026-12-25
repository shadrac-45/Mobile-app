import uuid
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field

from app.modules.payments.state_machine import ExternalStatus, ReversalStatus

PaymentKind = Literal["transfer", "payment", "purchase"]


class TransactionReceiptResponse(BaseModel):
    transaction_id: uuid.UUID
    reference: str
    kind: str
    type_label: str
    spending_category: str | None = None
    direction: str
    status: ExternalStatus
    money_deducted: bool
    reversal_status: ReversalStatus
    source_account_masked: str
    counterparty_name: str
    counterparty_details: dict[str, Any]
    amount_pesewas: int
    fee_pesewas: int
    total_pesewas: int
    currency: str
    authorisation_note: str
    failure_reason: str | None = None
    created_at: datetime
    updated_at: datetime


class TransactionSnapshotDTO(BaseModel):
    id: uuid.UUID
    reference: str
    user_id: uuid.UUID
    account_id: uuid.UUID
    kind: str
    type_label: str
    spending_category: str | None = None
    counterparty_name: str
    internal_status: str
    reversal_status: str
    money_deducted: bool
    amount_pesewas: int
    fee_pesewas: int
    total_pesewas: int
    currency: str
    provider_ref: str | None = None
    settlement_account: str = "SYS-EXTERNAL-SETTLEMENT"


class CreateQuoteRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    kind: PaymentKind
    account_id: uuid.UUID
    amount_pesewas: int = Field(gt=0)
    # Transfer fields
    bank_id: uuid.UUID | None = None
    account_number: str | None = Field(default=None, max_length=32)
    note: str | None = Field(default=None, max_length=120)
    # Bill payment fields
    biller_id: uuid.UUID | None = None
    customer_ref: str | None = Field(default=None, max_length=32)
    option: str | None = Field(default=None, max_length=64)
    # Airtime purchase fields
    network_id: uuid.UUID | None = None
    phone_number: str | None = Field(default=None, max_length=24)


class QuoteResponse(BaseModel):
    quote_id: uuid.UUID
    kind: PaymentKind
    amount_pesewas: int
    fee_pesewas: int
    total_pesewas: int
    currency: str
    config_version: int
    expires_at: datetime
    summary: dict[str, Any]


class ConfirmPaymentRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    quote_id: uuid.UUID
    pin: str = Field(min_length=4, max_length=4)


class TransactionStatusResponse(BaseModel):
    transaction_id: uuid.UUID
    reference: str
    kind: str
    type_label: str
    spending_category: str | None = None
    counterparty_name: str
    status: ExternalStatus
    money_deducted: bool
    reversal_status: ReversalStatus
    amount_pesewas: int
    fee_pesewas: int
    total_pesewas: int
    currency: str
    failure_reason: str | None = None
    created_at: datetime
    updated_at: datetime


class IdempotencyLookupResponse(BaseModel):
    found: bool
    voided: bool
    money_deducted: bool
    message: str
    transaction: TransactionStatusResponse | None = None
