import uuid
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

DisputeStatus = Literal["RECEIVED", "UNDER_REVIEW", "RESOLVED"]


class CreateDisputeRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    transaction_id: uuid.UUID | None = None
    reason: str = Field(min_length=4, max_length=200)


class DisputeEventResponse(BaseModel):
    id: uuid.UUID
    stage: str
    description: str
    created_at: datetime


class DisputeSummaryResponse(BaseModel):
    id: uuid.UUID
    reference: str
    user_id: uuid.UUID
    transaction_id: uuid.UUID | None
    title: str
    reason: str
    status: DisputeStatus
    created_at: datetime
    updated_at: datetime


class DisputeDetailResponse(DisputeSummaryResponse):
    events: list[DisputeEventResponse]


class UpdateDisputeStageRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    status: DisputeStatus
    note: str = Field(min_length=2, max_length=240)
