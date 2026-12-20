from fastapi import APIRouter, Query

from app.core.dependencies import AppSettings, DbSession
from app.modules.identity.schemas import DevOtpInboxItem
from app.modules.identity.service import IdentityService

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
