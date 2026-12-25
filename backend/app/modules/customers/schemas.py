import uuid
from dataclasses import dataclass
from datetime import datetime
from typing import Any, Literal

from pydantic import BaseModel, ConfigDict, Field

OnboardingStatus = Literal["BASIC", "IN_PROGRESS", "COMPLETED"]
SimulatedKycStatus = Literal["NOT_STARTED", "PENDING", "VERIFIED", "UNSUCCESSFUL"]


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


class OnboardingProfileResponse(BaseModel):
    user_id: uuid.UUID
    onboarding_status: OnboardingStatus = "BASIC"
    email_verified_simulated: bool = False
    phone_verified_simulated: bool = False
    kyc_status_simulated: SimulatedKycStatus = "NOT_STARTED"
    id_document_type_simulated: str | None = None
    employment_status: str | None = None
    monthly_income_band: str | None = None
    source_of_funds: str | None = None
    account_purpose: str | None = None
    preferred_account_label: str | None = None
    communication_channel: str = "in_app_and_sms"
    security_questions_configured: bool = False
    terms_version: str = "v1.1"
    updated_at: datetime


class UpsertOnboardingProfileRequest(BaseModel):
    """Act-843 data-minimised update payload (`extra='forbid'` rejects raw ID numbers/secrets)."""

    model_config = ConfigDict(extra="forbid")

    onboarding_status: OnboardingStatus = "COMPLETED"
    email_verified_simulated: bool = False
    phone_verified_simulated: bool = False
    kyc_status_simulated: SimulatedKycStatus = "NOT_STARTED"
    id_document_type_simulated: str | None = Field(default=None, max_length=32)
    employment_status: str | None = Field(default=None, max_length=48)
    monthly_income_band: str | None = Field(default=None, max_length=48)
    source_of_funds: str | None = Field(default=None, max_length=48)
    account_purpose: str | None = Field(default=None, max_length=64)
    preferred_account_label: str | None = Field(default=None, max_length=48)
    communication_channel: str = Field(default="in_app_and_sms", max_length=32)
    security_questions_configured: bool = False
    terms_version: str = Field(default="v1.1", max_length=24)
