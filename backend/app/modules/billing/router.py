import uuid

from fastapi import APIRouter, Query

from app.core.dependencies import AppSettings, DbSession
from app.modules.billing.schemas import (
    BillerLookupRequest,
    BillerLookupResponse,
    BillerResponse,
    NetworkResponse,
)
from app.modules.billing.service import BillingService
from app.modules.identity.dependencies import CurrentPrincipal

router = APIRouter(tags=["billing"])


@router.get("/billers", response_model=list[BillerResponse])
def list_billers(
    _principal: CurrentPrincipal,
    db: DbSession,
    settings: AppSettings,
    category: str | None = Query(default=None),
    q: str | None = Query(default=None),
) -> list[BillerResponse]:
    return BillingService(settings=settings).list_billers(
        db, category=category, query=q
    )


@router.post("/billers/{biller_id}/lookup", response_model=BillerLookupResponse)
def lookup_biller_customer(
    biller_id: uuid.UUID,
    payload: BillerLookupRequest,
    principal: CurrentPrincipal,
    db: DbSession,
    settings: AppSettings,
) -> BillerLookupResponse:
    return BillingService(settings=settings).lookup_biller_customer(
        db, user_id=principal.user_id, biller_id=biller_id, payload=payload
    )


@router.get("/networks", response_model=list[NetworkResponse])
def list_networks(
    _principal: CurrentPrincipal,
    db: DbSession,
    settings: AppSettings,
) -> list[NetworkResponse]:
    return BillingService(settings=settings).list_networks(db)
