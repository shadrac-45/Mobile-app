import uuid

from fastapi import APIRouter, Query, status

from app.core.dependencies import DbSession
from app.core.pagination import CursorPage
from app.modules.disputes.schemas import (
    CreateDisputeRequest,
    DisputeDetailResponse,
    DisputeSummaryResponse,
)
from app.modules.disputes.service import DisputesService
from app.modules.identity.dependencies import CurrentPrincipal

router = APIRouter(prefix="/disputes", tags=["disputes"])


@router.post(
    "",
    response_model=DisputeDetailResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_dispute(
    payload: CreateDisputeRequest,
    principal: CurrentPrincipal,
    db: DbSession,
) -> DisputeDetailResponse:
    return DisputesService().create_dispute(
        db, user_id=principal.user_id, payload=payload
    )


@router.get("", response_model=CursorPage[DisputeSummaryResponse])
def list_disputes(
    principal: CurrentPrincipal,
    db: DbSession,
    limit: int = Query(default=20, ge=1, le=100),
    cursor: str | None = Query(default=None),
) -> CursorPage[DisputeSummaryResponse]:
    return DisputesService().list_disputes(
        db, user_id=principal.user_id, limit=limit, cursor=cursor
    )


@router.get("/{dispute_id}", response_model=DisputeDetailResponse)
def get_dispute(
    dispute_id: uuid.UUID,
    principal: CurrentPrincipal,
    db: DbSession,
) -> DisputeDetailResponse:
    return DisputesService().get_dispute(
        db, user_id=principal.user_id, dispute_id=dispute_id
    )
