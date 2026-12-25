import uuid
from datetime import UTC, datetime, timedelta
from typing import Any, cast

from sqlalchemy.orm import Session

from app.core.config import Settings, get_settings
from app.core.database import SessionLocal
from app.core.errors import AppError
from app.core.pagination import CursorPage
from app.modules.accounts.service import AccountService
from app.modules.audit.service import AuditService
from app.modules.backoffice.auth import (
    StaffRole,
    create_staff_access_token,
    decode_staff_access_token,
    dummy_verify_staff_password,
    generate_staff_refresh_token,
    hash_staff_refresh_token,
    verify_staff_password,
)
from app.modules.backoffice.models import (
    MakerCheckerRequest,
    ReconciliationMismatch,
    ReconciliationRun,
)
from app.modules.backoffice.repository import BackofficeRepository
from app.modules.backoffice.schemas import (
    AuditLogItemResponse,
    BackofficeCustomerItem,
    CreateMakerCheckerRequest,
    EscalationResponse,
    MakerCheckerResponse,
    ReconciliationMismatchResponse,
    ReconciliationRunDetailResponse,
    ReconciliationRunResponse,
    StaffAuthResponse,
    StaffPrincipal,
    StaffProfileResponse,
    StaffRefreshRequest,
    StaffSignInRequest,
    StaffTokenPairResponse,
)
from app.modules.customers.service import CustomerService
from app.modules.disputes.schemas import (
    DisputeDetailResponse,
    DisputeSummaryResponse,
    UpdateDisputeStageRequest,
)
from app.modules.disputes.service import DisputesService
from app.modules.identity.service import IdentityService
from app.modules.ledger.schemas import JournalLine
from app.modules.ledger.service import LedgerService
from app.modules.payments.service import PaymentService
from app.modules.providers.client import ProviderClient


def _to_mc_response(row: MakerCheckerRequest) -> MakerCheckerResponse:
    return MakerCheckerResponse(
        id=row.id,
        request_type=row.request_type,
        target_transaction_id=row.target_transaction_id,
        target_account_id=row.target_account_id,
        amount_pesewas=row.amount_pesewas,
        reason=row.reason,
        status=row.status,
        maker_staff_id=row.maker_staff_id,
        checker_staff_id=row.checker_staff_id,
        checker_note=row.checker_note,
        created_at=row.created_at,
        decided_at=row.decided_at,
    )


def _to_run_response(run: ReconciliationRun) -> ReconciliationRunResponse:
    return ReconciliationRunResponse(
        id=run.id,
        run_date=run.run_date,
        status=run.status,
        provider_count=run.provider_count,
        ledger_count=run.ledger_count,
        mismatch_count=run.mismatch_count,
        started_at=run.started_at,
        completed_at=run.completed_at,
    )


def _to_mismatch_response(mm: ReconciliationMismatch) -> ReconciliationMismatchResponse:
    return ReconciliationMismatchResponse(
        id=mm.id,
        reference=mm.reference,
        provider_ref=mm.provider_ref,
        mismatch_type=mm.mismatch_type,
        ledger_amount_pesewas=mm.ledger_amount_pesewas,
        provider_amount_pesewas=mm.provider_amount_pesewas,
        details=dict(mm.details or {}),
    )


class BackofficeService:
    """Staff authentication, RBAC operations, maker-checker, and reconciliation."""

    def __init__(
        self,
        *,
        settings: Settings | None = None,
        repo: BackofficeRepository | None = None,
        customers: CustomerService | None = None,
        accounts: AccountService | None = None,
        ledger: LedgerService | None = None,
        payments: PaymentService | None = None,
        disputes: DisputesService | None = None,
        identity: IdentityService | None = None,
        provider_client: ProviderClient | None = None,
        audit: AuditService | None = None,
    ) -> None:
        self._settings = settings or get_settings()
        self._repo = repo or BackofficeRepository()
        self._customers = customers or CustomerService()
        self._accounts = accounts or AccountService()
        self._ledger = ledger or LedgerService(account_service=self._accounts)
        self._payments = payments or PaymentService(
            settings=self._settings,
            accounts=self._accounts,
            ledger=self._ledger,
        )
        self._disputes = disputes or DisputesService()
        self._identity = identity or IdentityService(settings=self._settings)
        self._provider_client = provider_client or ProviderClient(self._settings)
        self._audit = audit or AuditService()

    def _now(self) -> datetime:
        return datetime.now(UTC)

    # --- Worker Escalation Hook ---
    def create_escalation_if_missing(
        self,
        db: Session,
        *,
        transaction_id: uuid.UUID,
        reason: str,
    ) -> bool:
        return self._repo.create_escalation_if_missing(
            db, transaction_id=transaction_id, reason=reason
        )

    # --- Staff Authentication ---
    def sign_in(self, db: Session, payload: StaffSignInRequest) -> StaffAuthResponse:
        email = payload.email.strip().lower()
        self._identity.enforce_rate_limit(f"staff_signin:{email}", 10, 300)

        staff = self._repo.get_staff_by_email(db, email)
        if staff is None or not staff.is_active:
            dummy_verify_staff_password(payload.password, self._settings.pin_pepper)
            raise AppError(
                code="INVALID_CREDENTIALS",
                title="Invalid credentials",
                detail="Invalid email or password.",
                status_code=401,
            )
        if not verify_staff_password(
            payload.password, staff.password_hash, self._settings.pin_pepper
        ):
            with SessionLocal() as fail_db:
                self._audit.record(
                    fail_db,
                    actor_type="STAFF",
                    actor_id=staff.id,
                    action="STAFF_SIGN_IN_FAILED",
                    resource_type="staff_user",
                    resource_id=str(staff.id),
                )
                fail_db.commit()
            raise AppError(
                code="INVALID_CREDENTIALS",
                title="Invalid credentials",
                detail="Invalid email or password.",
                status_code=401,
            )

        now = self._now()
        raw_refresh = generate_staff_refresh_token()
        session = self._repo.create_staff_session(
            db,
            staff_user_id=staff.id,
            refresh_token_hash=hash_staff_refresh_token(raw_refresh),
            expires_at=now + timedelta(days=1),
        )
        role = cast(StaffRole, staff.role)
        access_token, expires_in = create_staff_access_token(
            staff_user_id=staff.id,
            session_id=session.id,
            role=role,
            settings=self._settings,
        )
        self._audit.record(
            db,
            actor_type="STAFF",
            actor_id=staff.id,
            action="STAFF_SIGNED_IN",
            resource_type="staff_user",
            resource_id=str(staff.id),
            details={"role": role},
        )
        db.commit()
        return StaffAuthResponse(
            access_token=access_token,
            refresh_token=raw_refresh,
            expires_in=expires_in,
            staff=StaffProfileResponse(
                id=staff.id,
                email=staff.email,
                full_name=staff.full_name,
                role=role,
            ),
        )

    def refresh_session(
        self, db: Session, payload: StaffRefreshRequest
    ) -> StaffTokenPairResponse:
        now = self._now()
        token_hash = hash_staff_refresh_token(payload.refresh_token)
        session = self._repo.get_staff_session_by_refresh_hash_for_update(db, token_hash)
        if session is None or session.revoked_at is not None or session.expires_at <= now:
            raise AppError(
                code="SESSION_EXPIRED",
                title="Session expired",
                detail="Staff session is invalid or expired.",
                status_code=401,
            )
        staff = self._repo.get_staff_by_id(db, session.staff_user_id)
        if staff is None or not staff.is_active:
            raise AppError(
                code="UNAUTHORIZED",
                title="Unauthorized",
                detail="Staff account is inactive.",
                status_code=401,
            )
        session.revoked_at = now
        raw_refresh = generate_staff_refresh_token()
        new_session = self._repo.create_staff_session(
            db,
            staff_user_id=staff.id,
            refresh_token_hash=hash_staff_refresh_token(raw_refresh),
            expires_at=now + timedelta(days=1),
        )
        access_token, expires_in = create_staff_access_token(
            staff_user_id=staff.id,
            session_id=new_session.id,
            role=cast(StaffRole, staff.role),
            settings=self._settings,
        )
        db.commit()
        return StaffTokenPairResponse(
            access_token=access_token,
            refresh_token=raw_refresh,
            expires_in=expires_in,
        )

    def sign_out(self, db: Session, principal: StaffPrincipal) -> None:
        session = self._repo.get_staff_session_by_id(db, principal.session_id)
        if session is not None and session.revoked_at is None:
            session.revoked_at = self._now()
        self._audit.record(
            db,
            actor_type="STAFF",
            actor_id=principal.staff_user_id,
            action="STAFF_SIGNED_OUT",
            resource_type="staff_session",
            resource_id=str(principal.session_id),
        )
        db.commit()

    def authenticate_staff_token(self, db: Session, token: str) -> StaffPrincipal:
        staff_user_id, session_id, role = decode_staff_access_token(token, self._settings)
        now = self._now()
        session = self._repo.get_staff_session_by_id(db, session_id)
        if (
            session is None
            or session.staff_user_id != staff_user_id
            or session.revoked_at is not None
            or session.expires_at <= now
        ):
            raise AppError(
                code="SESSION_EXPIRED",
                title="Session expired",
                detail="Staff session is no longer active.",
                status_code=401,
            )
        staff = self._repo.get_staff_by_id(db, staff_user_id)
        if staff is None or not staff.is_active:
            raise AppError(
                code="UNAUTHORIZED",
                title="Unauthorized",
                detail="Staff account is inactive.",
                status_code=401,
            )
        return StaffPrincipal(
            staff_user_id=staff.id,
            session_id=session.id,
            role=role,
            email=staff.email,
            full_name=staff.full_name,
        )

    # --- Customers & Accounts ---
    def search_customers(
        self,
        db: Session,
        *,
        query: str | None = None,
        limit: int = 20,
        cursor: str | None = None,
    ) -> CursorPage[BackofficeCustomerItem]:
        page = self._customers.search_customers(db, query=query, limit=limit, cursor=cursor)
        items = [
            BackofficeCustomerItem(
                id=c.id,
                full_name=c.full_name,
                mobile_number=c.mobile_number,
                email=c.email,
                region=c.region,
                created_at=c.created_at,
                accounts=self._accounts.list_customer_accounts(db, c.id),
            )
            for c in page.items
        ]
        return CursorPage(items=items, next_cursor=page.next_cursor, has_more=page.has_more)

    def freeze_account(
        self,
        db: Session,
        *,
        account_id: uuid.UUID,
        reason: str,
        principal: StaffPrincipal,
    ) -> dict[str, str]:
        snap = self._accounts.freeze_account(
            db, account_id, reason=reason, staff_user_id=principal.staff_user_id
        )
        return {"account_id": str(snap.id), "status": snap.status}

    def unfreeze_account(
        self,
        db: Session,
        *,
        account_id: uuid.UUID,
        reason: str,
        principal: StaffPrincipal,
    ) -> dict[str, str]:
        snap = self._accounts.unfreeze_account(
            db, account_id, reason=reason, staff_user_id=principal.staff_user_id
        )
        return {"account_id": str(snap.id), "status": snap.status}

    # --- Disputes & Escalations ---
    def list_disputes(
        self,
        db: Session,
        *,
        status: str | None = None,
        limit: int = 20,
        cursor: str | None = None,
    ) -> CursorPage[DisputeSummaryResponse]:
        return self._disputes.list_all_disputes(
            db, status=status, limit=limit, cursor=cursor
        )

    def update_dispute(
        self,
        db: Session,
        *,
        dispute_id: uuid.UUID,
        payload: UpdateDisputeStageRequest,
        principal: StaffPrincipal,
    ) -> DisputeDetailResponse:
        return self._disputes.update_dispute_stage(
            db,
            dispute_id=dispute_id,
            status=payload.status,
            note=payload.note,
            staff_user_id=principal.staff_user_id,
        )

    def list_escalations(self, db: Session) -> list[EscalationResponse]:
        rows = self._repo.list_escalations(db)
        return [
            EscalationResponse(
                id=r.id,
                transaction_id=r.transaction_id,
                reason=r.reason,
                status=r.status,
                assigned_staff_id=r.assigned_staff_id,
                resolution_note=r.resolution_note,
                created_at=r.created_at,
                resolved_at=r.resolved_at,
            )
            for r in rows
        ]

    # --- Maker-Checker ---
    def create_maker_checker_request(
        self,
        db: Session,
        *,
        payload: CreateMakerCheckerRequest,
        principal: StaffPrincipal,
    ) -> MakerCheckerResponse:
        if payload.request_type == "REVERSAL" and payload.target_transaction_id is None:
            raise AppError(
                code="VALIDATION_ERROR",
                title="Missing transaction",
                detail="target_transaction_id is required for REVERSAL requests.",
                status_code=422,
            )
        if (
            payload.request_type in ("CREDIT_ADJUSTMENT", "DEBIT_ADJUSTMENT")
            and payload.target_account_id is None
        ):
            raise AppError(
                code="VALIDATION_ERROR",
                title="Missing account",
                detail="target_account_id is required for adjustment requests.",
                status_code=422,
            )
        row = self._repo.create_maker_checker_request(
            db,
            request_type=payload.request_type,
            target_transaction_id=payload.target_transaction_id,
            target_account_id=payload.target_account_id,
            amount_pesewas=payload.amount_pesewas,
            reason=payload.reason.strip(),
            maker_staff_id=principal.staff_user_id,
        )
        self._audit.record(
            db,
            actor_type="STAFF",
            actor_id=principal.staff_user_id,
            action="MAKER_CHECKER_REQUESTED",
            resource_type="maker_checker_request",
            resource_id=str(row.id),
            details={"request_type": row.request_type, "amount_pesewas": row.amount_pesewas},
        )
        db.commit()
        return _to_mc_response(row)

    def list_maker_checker_requests(
        self, db: Session, *, status: str | None = None
    ) -> list[MakerCheckerResponse]:
        return [
            _to_mc_response(r)
            for r in self._repo.list_maker_checker_requests(db, status=status)
        ]

    def approve_maker_checker_request(
        self,
        db: Session,
        *,
        request_id: uuid.UUID,
        note: str,
        principal: StaffPrincipal,
    ) -> MakerCheckerResponse:
        row = self._repo.lock_maker_checker_request(db, request_id)
        if row is None:
            raise AppError(
                code="NOT_FOUND",
                title="Request not found",
                detail="Maker-checker request was not found.",
                status_code=404,
            )
        if row.maker_staff_id == principal.staff_user_id:
            raise AppError(
                code="MAKER_CHECKER_SELF_APPROVAL_FORBIDDEN",
                title="Self-approval forbidden",
                detail="A maker cannot approve their own request.",
                status_code=403,
            )
        if row.status != "PENDING_APPROVAL":
            raise AppError(
                code="INVALID_STATE_TRANSITION",
                title="Request already decided",
                detail=f"Cannot approve request in status {row.status}.",
                status_code=409,
            )

        if row.request_type == "REVERSAL":
            if row.target_transaction_id is None:
                raise AppError(
                    code="VALIDATION_ERROR",
                    title="Missing transaction",
                    detail="No target transaction specified.",
                    status_code=422,
                )
            orig_journal_id = self._ledger.get_journal_id_by_idempotency_ref(
                db, f"settle:{row.target_transaction_id}"
            )
            if orig_journal_id is None:
                raise AppError(
                    code="NOT_FOUND",
                    title="Settlement journal not found",
                    detail="No settlement journal exists for that transaction.",
                    status_code=404,
                )
            self._ledger.post_reversal_journal(
                db,
                original_journal_id=orig_journal_id,
                description=f"Maker-checker reversal: {row.reason}",
                transaction_id=row.target_transaction_id,
                idempotency_ref=f"mc-reversal:{row.id}",
            )
        else:
            if row.target_account_id is None:
                raise AppError(
                    code="VALIDATION_ERROR",
                    title="Missing account",
                    detail="No target account specified.",
                    status_code=422,
                )
            suspense = self._accounts.get_by_account_number(db, "SYS-SUSPENSE")
            if suspense is None:
                raise AppError(
                    code="INTERNAL_SERVER_ERROR",
                    title="System account missing",
                    detail="SYS-SUSPENSE account is missing.",
                    status_code=500,
                )
            if row.request_type == "CREDIT_ADJUSTMENT":
                lines = [
                    JournalLine(
                        account_id=suspense.id,
                        entry_type="DEBIT",
                        amount_pesewas=row.amount_pesewas,
                        description=f"Adjustment: {row.reason}",
                    ),
                    JournalLine(
                        account_id=row.target_account_id,
                        entry_type="CREDIT",
                        amount_pesewas=row.amount_pesewas,
                        description=f"Adjustment: {row.reason}",
                    ),
                ]
                idem_ref = f"mc-credit:{row.id}"
            else:
                lines = [
                    JournalLine(
                        account_id=row.target_account_id,
                        entry_type="DEBIT",
                        amount_pesewas=row.amount_pesewas,
                        description=f"Adjustment: {row.reason}",
                    ),
                    JournalLine(
                        account_id=suspense.id,
                        entry_type="CREDIT",
                        amount_pesewas=row.amount_pesewas,
                        description=f"Adjustment: {row.reason}",
                    ),
                ]
                idem_ref = f"mc-debit:{row.id}"
            self._ledger.post_journal(
                db,
                journal_type="ADJUSTMENT",
                description=f"Maker-checker {row.request_type}: {row.reason}",
                idempotency_ref=idem_ref,
                lines=lines,
            )

        row.checker_staff_id = principal.staff_user_id
        row.checker_note = note.strip() or None
        row.decided_at = self._now()
        row.status = "EXECUTED"
        self._audit.record(
            db,
            actor_type="STAFF",
            actor_id=principal.staff_user_id,
            action="MAKER_CHECKER_APPROVED_AND_EXECUTED",
            resource_type="maker_checker_request",
            resource_id=str(row.id),
            details={"request_type": row.request_type, "amount_pesewas": row.amount_pesewas},
        )
        db.commit()
        return _to_mc_response(row)

    def reject_maker_checker_request(
        self,
        db: Session,
        *,
        request_id: uuid.UUID,
        note: str,
        principal: StaffPrincipal,
    ) -> MakerCheckerResponse:
        row = self._repo.lock_maker_checker_request(db, request_id)
        if row is None:
            raise AppError(
                code="NOT_FOUND",
                title="Request not found",
                detail="Maker-checker request was not found.",
                status_code=404,
            )
        if row.maker_staff_id == principal.staff_user_id:
            raise AppError(
                code="MAKER_CHECKER_SELF_APPROVAL_FORBIDDEN",
                title="Self-rejection forbidden",
                detail="A maker cannot decide their own request.",
                status_code=403,
            )
        if row.status != "PENDING_APPROVAL":
            raise AppError(
                code="INVALID_STATE_TRANSITION",
                title="Request already decided",
                detail=f"Cannot reject request in status {row.status}.",
                status_code=409,
            )
        row.checker_staff_id = principal.staff_user_id
        row.checker_note = note.strip() or None
        row.decided_at = self._now()
        row.status = "REJECTED"
        self._audit.record(
            db,
            actor_type="STAFF",
            actor_id=principal.staff_user_id,
            action="MAKER_CHECKER_REJECTED",
            resource_type="maker_checker_request",
            resource_id=str(row.id),
            details={"note": note.strip()},
        )
        db.commit()
        return _to_mc_response(row)

    # --- Reconciliation ---
    def run_reconciliation(
        self, db: Session, *, principal: StaffPrincipal
    ) -> ReconciliationRunDetailResponse:
        # Fetch provider settlements outside any DB transaction/lock.
        provider_items = self._provider_client.list_settlements(include_all=True)
        provider_by_ref: dict[str, dict[str, Any]] = {
            str(item["reference"]): item for item in provider_items if item.get("reference")
        }

        ledger_txs = self._payments.list_transactions_for_reconciliation(db)
        ledger_by_ref = {tx.reference: tx for tx in ledger_txs}

        now = self._now()
        run = self._repo.create_reconciliation_run(db, run_date=now.date())
        mismatches: list[ReconciliationMismatch] = []

        for ref, prov in provider_by_ref.items():
            tx = ledger_by_ref.get(ref)
            prov_amount = int(prov.get("amount_pesewas", 0))
            prov_status = str(prov.get("status", "")).upper()
            prov_ref = str(prov.get("provider_ref")) if prov.get("provider_ref") else None
            if tx is None:
                mismatches.append(
                    self._repo.add_reconciliation_mismatch(
                        db,
                        run_id=run.id,
                        reference=ref,
                        provider_ref=prov_ref,
                        mismatch_type="MISSING_IN_LEDGER",
                        ledger_amount_pesewas=None,
                        provider_amount_pesewas=prov_amount,
                        details={"provider_status": prov_status},
                    )
                )
                continue
            if tx.amount_pesewas != prov_amount:
                mismatches.append(
                    self._repo.add_reconciliation_mismatch(
                        db,
                        run_id=run.id,
                        reference=ref,
                        provider_ref=prov_ref,
                        mismatch_type="AMOUNT_MISMATCH",
                        ledger_amount_pesewas=tx.amount_pesewas,
                        provider_amount_pesewas=prov_amount,
                        details={
                            "ledger_status": tx.internal_status,
                            "provider_status": prov_status,
                        },
                    )
                )
            elif (
                (prov_status == "SUCCESSFUL" and tx.internal_status != "SUCCESSFUL")
                or (prov_status == "FAILED" and tx.internal_status == "SUCCESSFUL")
                or (prov_status == "FAILED_AFTER_DEBIT" and tx.internal_status != "FAILED")
            ):
                mismatches.append(
                    self._repo.add_reconciliation_mismatch(
                        db,
                        run_id=run.id,
                        reference=ref,
                        provider_ref=prov_ref,
                        mismatch_type="STATUS_MISMATCH",
                        ledger_amount_pesewas=tx.amount_pesewas,
                        provider_amount_pesewas=prov_amount,
                        details={
                            "ledger_status": tx.internal_status,
                            "provider_status": prov_status,
                        },
                    )
                )

        for ref, tx in ledger_by_ref.items():
            if tx.provider_ref is not None and ref not in provider_by_ref:
                mismatches.append(
                    self._repo.add_reconciliation_mismatch(
                        db,
                        run_id=run.id,
                        reference=ref,
                        provider_ref=tx.provider_ref,
                        mismatch_type="MISSING_IN_PROVIDER",
                        ledger_amount_pesewas=tx.amount_pesewas,
                        provider_amount_pesewas=None,
                        details={"ledger_status": tx.internal_status},
                    )
                )

        run.provider_count = len(provider_by_ref)
        run.ledger_count = len(ledger_by_ref)
        run.mismatch_count = len(mismatches)
        run.status = "COMPLETED"
        run.completed_at = self._now()

        self._audit.record(
            db,
            actor_type="STAFF",
            actor_id=principal.staff_user_id,
            action="RECONCILIATION_RUN_COMPLETED",
            resource_type="reconciliation_run",
            resource_id=str(run.id),
            details={
                "provider_count": run.provider_count,
                "ledger_count": run.ledger_count,
                "mismatch_count": run.mismatch_count,
            },
        )
        db.commit()
        return ReconciliationRunDetailResponse(
            **_to_run_response(run).model_dump(),
            mismatches=[_to_mismatch_response(m) for m in mismatches],
        )

    def list_reconciliation_runs(self, db: Session) -> list[ReconciliationRunResponse]:
        return [_to_run_response(r) for r in self._repo.list_reconciliation_runs(db)]

    def get_reconciliation_run_detail(
        self, db: Session, run_id: uuid.UUID
    ) -> ReconciliationRunDetailResponse:
        run = self._repo.get_reconciliation_run(db, run_id)
        if run is None:
            raise AppError(
                code="NOT_FOUND",
                title="Reconciliation run not found",
                detail="Reconciliation run was not found.",
                status_code=404,
            )
        mismatches = self._repo.list_mismatches_for_run(db, run.id)
        return ReconciliationRunDetailResponse(
            **_to_run_response(run).model_dump(),
            mismatches=[_to_mismatch_response(m) for m in mismatches],
        )

    # --- Audit Log Query (supervisor only) ---
    def list_audit_logs(
        self,
        db: Session,
        *,
        action: str | None = None,
        actor_id: uuid.UUID | None = None,
        limit: int = 20,
        cursor: str | None = None,
    ) -> CursorPage[AuditLogItemResponse]:
        page = self._audit.list_audit_logs(
            db, action=action, actor_id=actor_id, limit=limit, cursor=cursor
        )
        items = [
            AuditLogItemResponse(
                id=e.id,
                actor_type=e.actor_type,
                actor_id=e.actor_id,
                action=e.action,
                resource_type=e.resource_type,
                resource_id=e.resource_id,
                details=e.details,
                request_id=e.request_id,
                created_at=e.created_at,
            )
            for e in page.items
        ]
        return CursorPage(items=items, next_cursor=page.next_cursor, has_more=page.has_more)
