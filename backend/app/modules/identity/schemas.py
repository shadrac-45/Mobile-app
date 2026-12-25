import uuid
from dataclasses import dataclass
from datetime import datetime
from typing import Literal

from pydantic import BaseModel, ConfigDict, Field

from app.modules.customers.schemas import CustomerProfileResponse

OtpPurpose = Literal["REGISTER", "DEVICE_BIND", "PIN_RESET"]


@dataclass(frozen=True, slots=True)
class AuthenticatedPrincipal:
    user_id: uuid.UUID
    session_id: uuid.UUID
    device_id: uuid.UUID


class RegisterRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    full_name: str = Field(min_length=2, max_length=120)
    mobile_number: str = Field(min_length=9, max_length=24)
    region: str = Field(min_length=2, max_length=64)
    consent_accepted: bool
    pin: str = Field(min_length=4, max_length=4)
    device_fingerprint: str = Field(min_length=4, max_length=128)
    device_name: str = Field(default="Mobile Device", min_length=1, max_length=120)


class RegisterChallengeResponse(BaseModel):
    registration_challenge_id: uuid.UUID
    otp_required: bool = True
    expires_in_seconds: int


class RegisterVerifyRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    challenge_id: uuid.UUID
    otp_code: str = Field(min_length=6, max_length=6)


class SignInRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    mobile_number: str = Field(min_length=9, max_length=24)
    pin: str = Field(min_length=4, max_length=4)
    device_fingerprint: str = Field(min_length=4, max_length=128)
    device_name: str = Field(default="Mobile Device", min_length=1, max_length=120)


class VerifyCodeRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    challenge_id: uuid.UUID
    otp_code: str = Field(min_length=6, max_length=6)


class RefreshRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    refresh_token: str = Field(min_length=16, max_length=256)


class SignOutRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    all_devices: bool = False


class PinResetRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    mobile_number: str = Field(min_length=9, max_length=24)


class PinResetConfirmRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    reset_token: str = Field(min_length=16, max_length=2048)
    new_pin: str = Field(min_length=4, max_length=4)


class PinChangeRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    current_pin: str = Field(min_length=4, max_length=4)
    new_pin: str = Field(min_length=4, max_length=4)


class TokenPairResponse(BaseModel):
    access_token: str
    refresh_token: str
    token_type: Literal["bearer"] = "bearer"  # noqa: S105
    expires_in: int


class AuthSuccessResponse(TokenPairResponse):
    otp_required: bool = False
    user: CustomerProfileResponse


class OtpChallengeResponse(BaseModel):
    otp_required: bool = True
    challenge_id: uuid.UUID
    purpose: OtpPurpose
    expires_in_seconds: int


class PinResetTokenResponse(BaseModel):
    reset_token: str
    expires_in: int


class StatusMessageResponse(BaseModel):
    message: str


class DeviceResponse(BaseModel):
    id: uuid.UUID
    device_name: str
    is_trusted: bool
    biometric_enabled: bool = False
    biometric_enrolled_at: datetime | None = None
    last_seen_at: datetime
    revoked_at: datetime | None
    created_at: datetime
    is_current: bool = False


class UpdateDeviceBiometricRequest(BaseModel):
    model_config = ConfigDict(extra="forbid")

    enabled: bool


class DevOtpInboxItem(BaseModel):
    challenge_id: uuid.UUID
    mobile_number: str
    purpose: str
    otp_code: str
    expires_at: datetime
    consumed_at: datetime | None
    created_at: datetime
