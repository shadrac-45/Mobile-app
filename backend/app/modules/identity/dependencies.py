from typing import Annotated

from fastapi import Depends
from fastapi.security import HTTPAuthorizationCredentials, HTTPBearer

from app.core.dependencies import AppSettings, DbSession
from app.core.errors import AppError
from app.modules.identity.schemas import AuthenticatedPrincipal
from app.modules.identity.service import IdentityService

_bearer_scheme = HTTPBearer(auto_error=False)


def get_current_principal(
    db: DbSession,
    settings: AppSettings,
    credentials: Annotated[HTTPAuthorizationCredentials | None, Depends(_bearer_scheme)],
) -> AuthenticatedPrincipal:
    if credentials is None or not credentials.credentials:
        raise AppError(
            code="UNAUTHORIZED",
            title="Authentication required",
            detail="Please provide a valid Bearer access token.",
            status_code=401,
        )
    return IdentityService(settings=settings).authenticate_access_token(
        db, credentials.credentials
    )


CurrentPrincipal = Annotated[AuthenticatedPrincipal, Depends(get_current_principal)]
