import uuid

from fastapi import APIRouter, Header, status

from app.core.dependencies import AppSettings, DbSession
from app.modules.identity.dependencies import CurrentPrincipal
from app.modules.payments.schemas import (
    ConfirmPaymentRequest,
    CreateQuoteRequest,
    IdempotencyLookupResponse,
    QuoteResponse,
    TransactionStatusResponse,
)
from app.modules.payments.service import PaymentService

router = APIRouter(tags=["payments"])


@router.post(
    "/payments/quotes",
    response_model=QuoteResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_quote(
    payload: CreateQuoteRequest,
    principal: CurrentPrincipal,
    db: DbSession,
    settings: AppSettings,
) -> QuoteResponse:
    return PaymentService(settings=settings).create_quote(
        db, user_id=principal.user_id, payload=payload
    )


@router.post("/payments/confirm", response_model=TransactionStatusResponse)
def confirm_payment(
    payload: ConfirmPaymentRequest,
    principal: CurrentPrincipal,
    db: DbSession,
    settings: AppSettings,
    idempotency_key: str | None = Header(default=None, alias="Idempotency-Key"),
) -> TransactionStatusResponse:
    return PaymentService(settings=settings).confirm_payment(
        db,
        user_id=principal.user_id,
        idempotency_key=idempotency_key,
        payload=payload,
    )


@router.get(
    "/transactions/by-idempotency/{key}",
    response_model=IdempotencyLookupResponse,
)
def lookup_by_idempotency_key(
    key: str,
    principal: CurrentPrincipal,
    db: DbSession,
    settings: AppSettings,
) -> IdempotencyLookupResponse:
    return PaymentService(settings=settings).lookup_by_idempotency_key(
        db, user_id=principal.user_id, key=key
    )


@router.get(
    "/transactions/{transaction_id}",
    response_model=TransactionStatusResponse,
)
def get_transaction(
    transaction_id: uuid.UUID,
    principal: CurrentPrincipal,
    db: DbSession,
    settings: AppSettings,
) -> TransactionStatusResponse:
    return PaymentService(settings=settings).get_transaction(
        db, user_id=principal.user_id, transaction_id=transaction_id
    )


@router.post(
    "/transactions/{transaction_id}/refresh",
    response_model=TransactionStatusResponse,
)
def refresh_transaction(
    transaction_id: uuid.UUID,
    principal: CurrentPrincipal,
    db: DbSession,
    settings: AppSettings,
) -> TransactionStatusResponse:
    return PaymentService(settings=settings).refresh_transaction(
        db, user_id=principal.user_id, transaction_id=transaction_id
    )
