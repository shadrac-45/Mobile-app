import uuid
from dataclasses import dataclass
from datetime import date, datetime
from typing import Literal

PaymentKind = Literal["transfer", "payment", "purchase"]


@dataclass(frozen=True, slots=True)
class FeeLimitConfigDTO:
    id: uuid.UUID
    version: int
    is_active: bool
    transfer_fee_tier1_pesewas: int
    transfer_tier1_max_pesewas: int
    transfer_fee_tier2_pesewas: int
    bill_fee_pesewas: int
    airtime_fee_pesewas: int
    per_tx_limit_pesewas: int
    daily_limit_pesewas: int
    effective_from: datetime


@dataclass(frozen=True, slots=True)
class FeeQuoteCalculation:
    kind: PaymentKind
    config_version: int
    amount_pesewas: int
    fee_pesewas: int
    total_pesewas: int
    currency: str


@dataclass(frozen=True, slots=True)
class DailyUsageDTO:
    account_id: uuid.UUID
    usage_date: date
    total_debited_pesewas: int
    per_tx_limit_pesewas: int
    daily_limit_pesewas: int
    remaining_daily_pesewas: int
