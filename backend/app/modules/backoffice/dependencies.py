from collections.abc import Callable
from typing import Annotated

from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.core.dependencies import AppSettings, DbSession
from app.core.errors import AppError
from app.modules.backoffice.auth import StaffRole
from app.modules.backoffice.schemas import StaffPrincipal
from app.modules.backoffice.service import BackofficeService

_bearer_scheme = HTTPBearer(auto_error=False)


def get_current_staff(
    db: DbSession,
    settings: AppSettings,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
) -> StaffPrincipal:
    if credentials is None or not credentials.credentials:
        raise AppError(
            code="UNAUTHORIZED",
            title="Authentication required",
            detail="Please provide a valid staff Bearer access token.",
            status_code=401,
        )
    return BackofficeService(settings=settings).authenticate_staff_token(
        db, credentials.credentials
    )


CurrentStaff = Annotated[StaffPrincipal, Depends(get_current_staff)]


def require_staff_roles(*allowed_roles: StaffRole) -> Callable[[StaffPrincipal], StaffPrincipal]:
    allowed = frozenset(allowed_roles)

    def _checker(principal: CurrentStaff) -> StaffPrincipal:
        if principal.role not in allowed:
            raise AppError(
                code="FORBIDDEN",
                title="Insufficient staff role",
                detail="Your staff role is not permitted to perform this action.",
                status_code=403,
            )
        return principal

    return _checker
