import uuid

from fastapi import APIRouter, Query

from app.core.dependencies import DbSession
from app.core.pagination import CursorPage
from app.modules.identity.dependencies import CurrentPrincipal
from app.modules.notifications.schemas import AlertResponse, MarkAlertsReadResponse
from app.modules.notifications.service import NotificationsService

router = APIRouter(prefix="/alerts", tags=["notifications"])


@router.get("", response_model=CursorPage[AlertResponse])
def list_alerts(
    principal: CurrentPrincipal,
    db: DbSession,
    include_resolved: bool = Query(default=False),
    limit: int = Query(default=20, ge=1, le=100),
    cursor: str | None = Query(default=None),
) -> CursorPage[AlertResponse]:
    return NotificationsService().list_alerts(
        db,
        user_id=principal.user_id,
        include_resolved=include_resolved,
        limit=limit,
        cursor=cursor,
    )


@router.post("/mark-read", response_model=MarkAlertsReadResponse)
def mark_alerts_read(
    principal: CurrentPrincipal,
    db: DbSession,
) -> MarkAlertsReadResponse:
    return NotificationsService().mark_all_read(db, principal.user_id)


@router.post("/{alert_id}/recognise", response_model=AlertResponse)
def recognise_alert(
    alert_id: uuid.UUID,
    principal: CurrentPrincipal,
    db: DbSession,
) -> AlertResponse:
    return NotificationsService().recognise_alert(
        db, user_id=principal.user_id, alert_id=alert_id
    )
