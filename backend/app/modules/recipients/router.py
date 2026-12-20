import uuid

from fastapi import APIRouter, Query, Response, status

from app.core.dependencies import AppSettings, DbSession
from app.core.pagination import CursorPage
from app.modules.identity.dependencies import CurrentPrincipal
from app.modules.recipients.schemas import (
    BankResponse,
    CreateRecipientRequest,
    RecipientLookupRequest,
    RecipientLookupResponse,
    RecipientResponse,
)
from app.modules.recipients.service import RecipientsService

router = APIRouter(tags=["recipients"])


@router.get("/banks", response_model=list[BankResponse])
def list_banks(
    _principal: CurrentPrincipal,
    db: DbSession,
    settings: AppSettings,
    q: str | None = Query(default=None),
) -> list[BankResponse]:
    return RecipientsService(settings=settings).list_banks(db, query=q)


@router.post("/recipients/lookup", response_model=RecipientLookupResponse)
def lookup_recipient(
    payload: RecipientLookupRequest,
    principal: CurrentPrincipal,
    db: DbSession,
    settings: AppSettings,
) -> RecipientLookupResponse:
    return RecipientsService(settings=settings).lookup_recipient(
        db, user_id=principal.user_id, payload=payload
    )


@router.get("/recipients", response_model=CursorPage[RecipientResponse])
def list_recipients(
    principal: CurrentPrincipal,
    db: DbSession,
    settings: AppSettings,
    q: str | None = Query(default=None),
    limit: int = Query(default=20, ge=1, le=100),
    cursor: str | None = Query(default=None),
) -> CursorPage[RecipientResponse]:
    return RecipientsService(settings=settings).list_recipients(
        db, user_id=principal.user_id, query=q, limit=limit, cursor=cursor
    )


@router.post(
    "/recipients",
    response_model=RecipientResponse,
    status_code=status.HTTP_201_CREATED,
)
def save_recipient(
    payload: CreateRecipientRequest,
    principal: CurrentPrincipal,
    db: DbSession,
    settings: AppSettings,
) -> RecipientResponse:
    return RecipientsService(settings=settings).save_recipient(
        db, user_id=principal.user_id, payload=payload
    )


@router.delete("/recipients/{recipient_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_recipient(
    recipient_id: uuid.UUID,
    principal: CurrentPrincipal,
    db: DbSession,
    settings: AppSettings,
) -> Response:
    RecipientsService(settings=settings).delete_recipient(
        db, user_id=principal.user_id, recipient_id=recipient_id
    )
    return Response(status_code=status.HTTP_204_NO_CONTENT)
