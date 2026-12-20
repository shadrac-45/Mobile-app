from dataclasses import dataclass
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

ProviderOutcomeStatus = Literal["PENDING", "SUCCESSFUL", "FAILED", "FAILED_AFTER_DEBIT"]

ALLOWED_SCENARIOS = frozenset(
    {
        "auto",
        "success",
        "decline",
        "failed_not_deducted",
        "weak_connection",
        "pending",
        "timeout",
        "network_down",
        "reversal",
        "failed_after_debit",
        "duplicate_webhook",
        "out_of_order_webhook",
    }
)


@dataclass(frozen=True, slots=True)
class ProviderResult:
    status: ProviderOutcomeStatus
    provider_ref: str | None = None
    failure_reason: str | None = None


class ScenarioRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    scenario: str = Field(min_length=2, max_length=48)


class ScenarioResponse(BaseModel):
    scenario: str


class WebhookPayload(BaseModel):
    model_config = ConfigDict(extra="ignore")

    reference: str = Field(min_length=3, max_length=64)
    provider_ref: str | None = None
    status: Literal["PROCESSING", "SUCCESSFUL", "FAILED", "FAILED_AFTER_DEBIT"]
    amount_pesewas: int = Field(gt=0)
    fee_pesewas: int = Field(default=0, ge=0)
    currency: str = Field(default="GHS", min_length=3, max_length=3)
    failure_reason: str | None = None
    occurred_at: str | None = None
