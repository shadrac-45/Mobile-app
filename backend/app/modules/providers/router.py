import json

from fastapi import APIRouter, Header, Query, Request

from app.core.dependencies import AppSettings, DbSession
from app.core.errors import AppError
from app.modules.identity.schemas import DevOtpInboxItem
from app.modules.identity.service import IdentityService
from app.modules.providers.schemas import (
    ScenarioRequest,
    ScenarioResponse,
    WebhookPayload,
)
from app.modules.providers.service import ProvidersService
from app.modules.providers.webhook import verify_webhook_signature

router = APIRouter(tags=["providers"])


@router.get("/dev/otp-inbox", response_model=list[DevOtpInboxItem])
def dev_otp_inbox_alias(
    db: DbSession,
    settings: AppSettings,
    mobile_number: str | None = Query(default=None),
) -> list[DevOtpInboxItem]:
    """Dev-only OTP inbox alias matching /v1/dev/otp-inbox in the API contract."""
    return IdentityService(settings=settings).list_dev_otp_inbox(
        db, mobile_number=mobile_number
    )


@router.post("/dev/scenario", response_model=ScenarioResponse)
def set_dev_scenario(
    payload: ScenarioRequest,
    db: DbSession,
    settings: AppSettings,
) -> ScenarioResponse:
    scenario = ProvidersService(settings=settings).set_scenario(db, payload.scenario)
    return ScenarioResponse(scenario=scenario)


@router.post("/dev/reset")
def reset_dev_simulator(settings: AppSettings) -> dict[str, str]:
    ProvidersService(settings=settings).reset_simulator()
    return {"status": "reset"}


@router.post("/webhooks/provider")
async def receive_provider_webhook(
    request: Request,
    db: DbSession,
    settings: AppSettings,
    x_provider_signature: str | None = Header(default=None),
    x_provider_timestamp: str | None = Header(default=None),
    x_provider_event_id: str | None = Header(default=None),
) -> dict[str, object]:
    raw_body = await request.body()
    verify_webhook_signature(
        secret=settings.webhook_secret,
        timestamp_header=x_provider_timestamp,
        signature_header=x_provider_signature,
        raw_body=raw_body,
    )
    if not x_provider_event_id or not x_provider_event_id.strip():
        raise AppError(
            code="VALIDATION_ERROR",
            title="Missing event ID",
            detail="X-Provider-Event-Id header is required.",
            status_code=422,
        )
    try:
        parsed = json.loads(raw_body.decode("utf-8"))
        webhook_payload = WebhookPayload.model_validate(parsed)
    except Exception as exc:
        raise AppError(
            code="VALIDATION_ERROR",
            title="Invalid webhook payload",
            detail="Webhook body is malformed.",
            status_code=422,
        ) from exc

    # Lazy import avoids top-level circular dependency with PaymentService.
    from app.modules.payments.service import PaymentService

    return PaymentService(settings=settings).handle_provider_webhook(
        db,
        event_id=x_provider_event_id.strip(),
        signature=(x_provider_signature or "").strip(),
        payload=webhook_payload,
    )
