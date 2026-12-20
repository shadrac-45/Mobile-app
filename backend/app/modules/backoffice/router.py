import uuid

from fastapi import APIRouter, Depends, Query, Response, status

from app.core.dependencies import AppSettings, DbSession
from app.core.pagination import CursorPage
from app.modules.backoffice.dependencies import CurrentStaff, require_staff_roles
from app.modules.backoffice.schemas import (
    AccountFreezeRequest,
    AuditLogItemResponse,
    BackofficeCustomerItem,
    CreateMakerCheckerRequest,
    EscalationResponse,
    MakerCheckerDecisionRequest,
    MakerCheckerResponse,
    ReconciliationRunDetailResponse,
    ReconciliationRunResponse,
    StaffAuthResponse,
    StaffPrincipal,
    StaffRefreshRequest,
    StaffSignInRequest,
    StaffTokenPairResponse,
)
from app.modules.backoffice.service import BackofficeService
from app.modules.disputes.schemas import (
    DisputeDetailResponse,
    DisputeSummaryResponse,
    UpdateDisputeStageRequest,
)

router = APIRouter(prefix="/backoffice", tags=["backoffice"])

_SUPPORT_OR_ABOVE = require_staff_roles("support", "operations", "supervisor")
_OPS_OR_SUPERVISOR = require_staff_roles("operations", "supervisor")
_SUPERVISOR_ONLY = require_staff_roles("supervisor")


# --- Auth ---
@router.post("/auth/sign-in", response_model=StaffAuthResponse)
def staff_sign_in(
    payload: StaffSignInRequest, db: DbSession, settings: AppSettings
) -> StaffAuthResponse:
    return BackofficeService(settings=settings).sign_in(db, payload)


@router.post("/auth/refresh", response_model=StaffTokenPairResponse)
def staff_refresh(
    payload: StaffRefreshRequest, db: DbSession, settings: AppSettings
) -> StaffTokenPairResponse:
    return BackofficeService(settings=settings).refresh_session(db, payload)


@router.post("/auth/sign-out", status_code=status.HTTP_204_NO_CONTENT)
def staff_sign_out(
    principal: CurrentStaff, db: DbSession, settings: AppSettings
) -> Response:
    BackofficeService(settings=settings).sign_out(db, principal)
    return Response(status_code=status.HTTP_204_NO_CONTENT)


# --- Customers & Accounts ---
@router.get("/customers", response_model=CursorPage[BackofficeCustomerItem])
def search_customers(
    db: DbSession,
    settings: AppSettings,
    _principal: StaffPrincipal = Depends(_SUPPORT_OR_ABOVE),
    q: str | None = Query(default=None),
    limit: int = Query(default=20, ge=1, le=100),
    cursor: str | None = Query(default=None),
) -> CursorPage[BackofficeCustomerItem]:
    return BackofficeService(settings=settings).search_customers(
        db, query=q, limit=limit, cursor=cursor
    )


@router.post("/accounts/{account_id}/freeze")
def freeze_account(
    account_id: uuid.UUID,
    payload: AccountFreezeRequest,
    db: DbSession,
    settings: AppSettings,
    principal: StaffPrincipal = Depends(_OPS_OR_SUPERVISOR),
) -> dict[str, str]:
    return BackofficeService(settings=settings).freeze_account(
        db, account_id=account_id, reason=payload.reason, principal=principal
    )


@router.post("/accounts/{account_id}/unfreeze")
def unfreeze_account(
    account_id: uuid.UUID,
    payload: AccountFreezeRequest,
    db: DbSession,
    settings: AppSettings,
    principal: StaffPrincipal = Depends(_SUPERVISOR_ONLY),
) -> dict[str, str]:
    return BackofficeService(settings=settings).unfreeze_account(
        db, account_id=account_id, reason=payload.reason, principal=principal
    )


# --- Disputes & Escalations ---
@router.get("/disputes", response_model=CursorPage[DisputeSummaryResponse])
def list_disputes(
    db: DbSession,
    settings: AppSettings,
    _principal: StaffPrincipal = Depends(_SUPPORT_OR_ABOVE),
    status_filter: str | None = Query(default=None, alias="status"),
    limit: int = Query(default=20, ge=1, le=100),
    cursor: str | None = Query(default=None),
) -> CursorPage[DisputeSummaryResponse]:
    return BackofficeService(settings=settings).list_disputes(
        db, status=status_filter, limit=limit, cursor=cursor
    )


@router.patch("/disputes/{dispute_id}", response_model=DisputeDetailResponse)
def update_dispute(
    dispute_id: uuid.UUID,
    payload: UpdateDisputeStageRequest,
    db: DbSession,
    settings: AppSettings,
    principal: StaffPrincipal = Depends(_SUPPORT_OR_ABOVE),
) -> DisputeDetailResponse:
    return BackofficeService(settings=settings).update_dispute(
        db, dispute_id=dispute_id, payload=payload, principal=principal
    )


@router.get("/escalations", response_model=list[EscalationResponse])
def list_escalations(
    db: DbSession,
    settings: AppSettings,
    _principal: StaffPrincipal = Depends(_OPS_OR_SUPERVISOR),
) -> list[EscalationResponse]:
    return BackofficeService(settings=settings).list_escalations(db)


# --- Maker-Checker ---
@router.post(
    "/maker-checker",
    response_model=MakerCheckerResponse,
    status_code=status.HTTP_201_CREATED,
)
def create_maker_checker(
    payload: CreateMakerCheckerRequest,
    db: DbSession,
    settings: AppSettings,
    principal: StaffPrincipal = Depends(_SUPPORT_OR_ABOVE),
) -> MakerCheckerResponse:
    return BackofficeService(settings=settings).create_maker_checker_request(
        db, payload=payload, principal=principal
    )


@router.get("/maker-checker", response_model=list[MakerCheckerResponse])
def list_maker_checker(
    db: DbSession,
    settings: AppSettings,
    _principal: StaffPrincipal = Depends(_OPS_OR_SUPERVISOR),
    status_filter: str | None = Query(default=None, alias="status"),
) -> list[MakerCheckerResponse]:
    return BackofficeService(settings=settings).list_maker_checker_requests(
        db, status=status_filter
    )


@router.post(
    "/maker-checker/{request_id}/approve",
    response_model=MakerCheckerResponse,
)
def approve_maker_checker(
    request_id: uuid.UUID,
    payload: MakerCheckerDecisionRequest,
    db: DbSession,
    settings: AppSettings,
    principal: StaffPrincipal = Depends(_OPS_OR_SUPERVISOR),
) -> MakerCheckerResponse:
    return BackofficeService(settings=settings).approve_maker_checker_request(
        db, request_id=request_id, note=payload.note, principal=principal
    )


@router.post(
    "/maker-checker/{request_id}/reject",
    response_model=MakerCheckerResponse,
)
def reject_maker_checker(
    request_id: uuid.UUID,
    payload: MakerCheckerDecisionRequest,
    db: DbSession,
    settings: AppSettings,
    principal: StaffPrincipal = Depends(_OPS_OR_SUPERVISOR),
) -> MakerCheckerResponse:
    return BackofficeService(settings=settings).reject_maker_checker_request(
        db, request_id=request_id, note=payload.note, principal=principal
    )


# --- Reconciliation ---
@router.post("/reconciliation/run", response_model=ReconciliationRunDetailResponse)
def run_reconciliation(
    db: DbSession,
    settings: AppSettings,
    principal: StaffPrincipal = Depends(_OPS_OR_SUPERVISOR),
) -> ReconciliationRunDetailResponse:
    return BackofficeService(settings=settings).run_reconciliation(
        db, principal=principal
    )


@router.get("/reconciliation/runs", response_model=list[ReconciliationRunResponse])
def list_reconciliation_runs(
    db: DbSession,
    settings: AppSettings,
    _principal: StaffPrincipal = Depends(_OPS_OR_SUPERVISOR),
) -> list[ReconciliationRunResponse]:
    return BackofficeService(settings=settings).list_reconciliation_runs(db)


@router.get(
    "/reconciliation/runs/{run_id}",
    response_model=ReconciliationRunDetailResponse,
)
def get_reconciliation_run(
    run_id: uuid.UUID,
    db: DbSession,
    settings: AppSettings,
    _principal: StaffPrincipal = Depends(_OPS_OR_SUPERVISOR),
) -> ReconciliationRunDetailResponse:
    return BackofficeService(settings=settings).get_reconciliation_run_detail(db, run_id)


# --- Audit Log (supervisor only) ---
@router.get("/audit-log", response_model=CursorPage[AuditLogItemResponse])
def list_audit_log(
    db: DbSession,
    settings: AppSettings,
    _principal: StaffPrincipal = Depends(_SUPERVISOR_ONLY),
    action: str | None = Query(default=None),
    actor_id: uuid.UUID | None = Query(default=None),
    limit: int = Query(default=20, ge=1, le=100),
    cursor: str | None = Query(default=None),
) -> CursorPage[AuditLogItemResponse]:
    return BackofficeService(settings=settings).list_audit_logs(
        db, action=action, actor_id=actor_id, limit=limit, cursor=cursor
    )
