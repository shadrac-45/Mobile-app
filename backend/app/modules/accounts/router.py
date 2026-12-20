import uuid

from fastapi import APIRouter

from app.core.dependencies import DbSession
from app.modules.accounts.schemas import AccountPublicResponse, AccountRevealResponse
from app.modules.accounts.service import AccountService
from app.modules.identity.dependencies import CurrentPrincipal

router = APIRouter(prefix="/accounts", tags=["accounts"])


@router.get("", response_model=list[AccountPublicResponse])
def list_accounts(
    principal: CurrentPrincipal, db: DbSession
) -> list[AccountPublicResponse]:
    return AccountService().list_customer_accounts(db, principal.user_id)


@router.get("/{account_id}", response_model=AccountPublicResponse)
def get_account(
    account_id: uuid.UUID,
    principal: CurrentPrincipal,
    db: DbSession,
) -> AccountPublicResponse:
    return AccountService().get_customer_account(db, principal.user_id, account_id)


@router.post("/{account_id}/reveal", response_model=AccountRevealResponse)
def reveal_account_number(
    account_id: uuid.UUID,
    principal: CurrentPrincipal,
    db: DbSession,
) -> AccountRevealResponse:
    return AccountService().reveal_account_number(db, principal.user_id, account_id)
