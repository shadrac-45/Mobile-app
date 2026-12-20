import uuid
from dataclasses import dataclass
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict


@dataclass(frozen=True, slots=True)
class CustomerDTO:
    id: uuid.UUID
    full_name: str
    mobile_number: str
    email: str
    region: str
    consent_accepted: bool
    consent_accepted_at: datetime
    preferences: dict[str, Any]
    created_at: datetime


class CustomerPreferencesResponse(BaseModel):
    theme: str = "light"
    text_scale: str = "1"
    reduce_transparency: bool = False
    reduce_motion: bool = False
    hide_balance_on_signin: bool = False
    alerts_enabled: bool = True


class CustomerProfileResponse(BaseModel):
    id: uuid.UUID
    full_name: str
    mobile_number: str
    email: str
    region: str
    consent_accepted: bool
    consent_accepted_at: datetime
    preferences: CustomerPreferencesResponse
    created_at: datetime


class UpdateSettingsRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    theme: Literal["light", "dark", "system"] | None = None
    text_scale: Literal["0.9", "1", "1.1", "1.2", "1.3"] | None = None
    reduce_transparency: bool | None = None
    reduce_motion: bool | None = None
    hide_balance_on_signin: bool | None = None
    alerts_enabled: bool | None = None
