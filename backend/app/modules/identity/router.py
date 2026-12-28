import uuid

from fastapi import APIRouter, Query, Request, Response, status

from app.core.config import Settings
from app.core.dependencies import AppSettings, DbSession
from app.core.network import resolve_client_ip
from app.modules.identity.dependencies import CurrentPrincipal
from app.modules.identity.schemas import (
    AuthSuccessResponse,
    DeviceResponse,
    DevOtpInboxItem,
    OtpChallengeResponse,
    PinChangeRequest,
    PinResetConfirmRequest,
    PinResetRequest,
    PinResetTokenResponse,
    RefreshRequest,
    RegisterChallengeResponse,
    RegisterRequest,
    RegisterVerifyRequest,
    SignInRequest,
    SignOutRequest,
    StatusMessageResponse,
    TokenPairResponse,
    UpdateDeviceBiometricRequest,
    VerifyCodeRequest,
)
from app.modules.identity.service import IdentityService

router = APIRouter(prefix="/auth", tags=["auth"])


def _client_key(request: Request, settings: Settings) -> str:
    return resolve_client_ip(request, settings)


@router.post(
    "/register",
    response_model=RegisterChallengeResponse,
    status_code=status.HTTP_202_ACCEPTED,
)
def register(
    request: Request,
    payload: RegisterRequest,
    db: DbSession,
    settings: AppSettings,
) -> RegisterChallengeResponse:
    return IdentityService(settings=settings).register(
        db, payload, client_key=_client_key(request, settings)
    )


@router.post(
    "/register/verify",
    response_model=AuthSuccessResponse,
    status_code=status.HTTP_201_CREATED,
)
def verify_registration(
    request: Request,
    response: Response,
    payload: RegisterVerifyRequest,
    db: DbSession,
    settings: AppSettings,
) -> AuthSuccessResponse:
    result, created = IdentityService(settings=settings).verify_registration(
        db, payload, client_key=_client_key(request, settings)
    )
    response.status_code = status.HTTP_201_CREATED if created else status.HTTP_200_OK
    return result


@router.post(
    "/sign-in",
    response_model=AuthSuccessResponse | OtpChallengeResponse,
)
def sign_in(
    request: Request,
    response: Response,
    payload: SignInRequest,
    db: DbSession,
    settings: AppSettings,
) -> AuthSuccessResponse | OtpChallengeResponse:
    result = IdentityService(settings=settings).sign_in(
        db, payload, client_key=_client_key(request, settings)
    )
    if isinstance(result, OtpChallengeResponse):
        response.status_code = status.HTTP_202_ACCEPTED
    return result


@router.post(
    "/verify-code",
    response_model=AuthSuccessResponse | PinResetTokenResponse,
)
def verify_code(
    request: Request,
    payload: VerifyCodeRequest,
    db: DbSession,
    settings: AppSettings,
) -> AuthSuccessResponse | PinResetTokenResponse:
    return IdentityService(settings=settings).verify_code(
        db, payload, client_key=_client_key(request, settings)
    )


@router.post("/refresh", response_model=TokenPairResponse)
def refresh_session(
    payload: RefreshRequest,
    db: DbSession,
    settings: AppSettings,
) -> TokenPairResponse:
    return IdentityService(settings=settings).refresh_session(db, payload)


@router.post("/sign-out", status_code=status.HTTP_204_NO_CONTENT)
def sign_out(
    principal: CurrentPrincipal,
    db: DbSession,
    settings: AppSettings,
    payload: SignOutRequest | None = None,
) -> Response:
    IdentityService(settings=settings).sign_out(
        db, principal, all_devices=bool(payload.all_devices) if payload else False
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.post(
    "/pin/reset/request",
    response_model=StatusMessageResponse,
    status_code=status.HTTP_202_ACCEPTED,
)
def request_pin_reset(
    request: Request,
    payload: PinResetRequest,
    db: DbSession,
    settings: AppSettings,
) -> StatusMessageResponse:
    return IdentityService(settings=settings).request_pin_reset(
        db, payload, client_key=_client_key(request, settings)
    )


@router.post("/pin/reset/confirm", response_model=StatusMessageResponse)
def confirm_pin_reset(
    payload: PinResetConfirmRequest,
    db: DbSession,
    settings: AppSettings,
) -> StatusMessageResponse:
    return IdentityService(settings=settings).confirm_pin_reset(db, payload)


@router.post("/pin/change", response_model=StatusMessageResponse)
def change_pin(
    principal: CurrentPrincipal,
    payload: PinChangeRequest,
    db: DbSession,
    settings: AppSettings,
) -> StatusMessageResponse:
    return IdentityService(settings=settings).change_pin(db, principal, payload)


@router.get("/devices", response_model=list[DeviceResponse])
def list_devices(
    principal: CurrentPrincipal,
    db: DbSession,
    settings: AppSettings,
) -> list[DeviceResponse]:
    return IdentityService(settings=settings).list_devices(db, principal)


@router.patch("/devices/current/biometric", response_model=DeviceResponse)
def update_current_device_biometric(
    payload: UpdateDeviceBiometricRequest,
    principal: CurrentPrincipal,
    db: DbSession,
    settings: AppSettings,
) -> DeviceResponse:
    return IdentityService(settings=settings).update_current_device_biometric(
        db, principal, payload
    )


@router.delete("/devices/{device_id}", status_code=status.HTTP_204_NO_CONTENT)
def revoke_device(
    device_id: uuid.UUID,
    principal: CurrentPrincipal,
    db: DbSession,
    settings: AppSettings,
) -> Response:
    IdentityService(settings=settings).revoke_device(db, principal, device_id)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


@router.get(
    "/dev/otp-inbox",
    response_model=list[DevOtpInboxItem],
    deprecated=True,
)
def dev_otp_inbox(
    db: DbSession,
    settings: AppSettings,
    mobile_number: str | None = Query(default=None),
) -> list[DevOtpInboxItem]:
    return IdentityService(settings=settings).list_dev_otp_inbox(
        db, mobile_number=mobile_number
    )
