import hashlib
import json
import secrets
import uuid
from datetime import UTC, datetime, timedelta
from typing import Any, cast

from sqlalchemy.orm import Session

from app.core.config import Settings, get_settings
from app.core.errors import AppError
from app.core.logging import mask_account_number, redact_value
from app.core.pagination import CursorPage, decode_cursor, encode_cursor
from app.modules.accounts.service import AccountService
from app.modules.audit.service import AuditService
from app.modules.billing.service import BillingService
from app.modules.identity.crypto import normalize_mobile_number
from app.modules.identity.service import IdentityService
from app.modules.ledger.schemas import JournalLine
from app.modules.ledger.service import LedgerService
from app.modules.limits.service import LimitsService
from app.modules.notifications.service import NotificationsService
from app.modules.payments.models import Transaction
from app.modules.payments.repository import PaymentsRepository
from app.modules.payments.schemas import (
    ConfirmPaymentRequest,
    CreateQuoteRequest,
    IdempotencyLookupResponse,
    QuoteResponse,
    TransactionReceiptResponse,
    TransactionSnapshotDTO,
    TransactionStatusResponse,
)
from app.modules.payments.state_machine import (
    InternalStatus,
    ReversalStatus,
    to_external_status,
    validate_internal_transition,
    validate_reversal_transition,
)
from app.modules.providers.client import ProviderClient
from app.modules.providers.schemas import ProviderResult, WebhookPayload
from app.modules.providers.service import ProvidersService
from app.modules.recipients.service import RecipientsService

QUOTE_TTL_SECONDS = 300
IDEMPOTENCY_SCOPE_PAYMENT = "payment_confirm"


def _hash_request(payload: dict[str, Any]) -> str:
    raw = json.dumps(payload, sort_keys=True, separators=(",", ":")).encode("utf-8")
    return hashlib.sha256(raw).hexdigest()


def _generate_reference() -> str:
    return f"NB-TXN-{secrets.randbelow(900_000) + 100_000}"


def _to_snapshot_dto(tx: Transaction) -> TransactionSnapshotDTO:
    extra = dict(tx.extra_data or {})
    return TransactionSnapshotDTO(
        id=tx.id,
        reference=tx.reference,
        user_id=tx.user_id,
        account_id=tx.account_id,
        kind=tx.kind,
        type_label=tx.type_label,
        counterparty_name=tx.counterparty_name,
        internal_status=tx.internal_status,
        reversal_status=tx.reversal_status,
        money_deducted=tx.money_deducted,
        amount_pesewas=tx.amount_pesewas,
        fee_pesewas=tx.fee_pesewas,
        total_pesewas=tx.total_pesewas,
        currency=tx.currency,
        provider_ref=tx.provider_ref,
        settlement_account=str(
            extra.get("settlement_account", "SYS-EXTERNAL-SETTLEMENT")
        ),
    )


def _to_status_response(tx: Transaction) -> TransactionStatusResponse:
    internal = cast(InternalStatus, tx.internal_status)
    rev = cast(ReversalStatus, tx.reversal_status)
    return TransactionStatusResponse(
        transaction_id=tx.id,
        reference=tx.reference,
        kind=tx.kind,
        type_label=tx.type_label,
        spending_category=tx.spending_category,
        counterparty_name=tx.counterparty_name,
        status=to_external_status(internal),
        money_deducted=tx.money_deducted,
        reversal_status=rev,
        amount_pesewas=tx.amount_pesewas,
        fee_pesewas=tx.fee_pesewas,
        total_pesewas=tx.total_pesewas,
        currency=tx.currency,
        failure_reason=tx.failure_reason,
        created_at=tx.created_at,
        updated_at=tx.updated_at,
    )


class PaymentService:
    def __init__(
        self,
        *,
        settings: Settings | None = None,
        repo: PaymentsRepository | None = None,
        accounts: AccountService | None = None,
        ledger: LedgerService | None = None,
        limits: LimitsService | None = None,
        recipients: RecipientsService | None = None,
        billing: BillingService | None = None,
        identity: IdentityService | None = None,
        providers: ProvidersService | None = None,
        provider_client: ProviderClient | None = None,
        audit: AuditService | None = None,
        notifications: NotificationsService | None = None,
    ) -> None:
        self._settings = settings or get_settings()
        self._repo = repo or PaymentsRepository()
        self._accounts = accounts or AccountService()
        self._ledger = ledger or LedgerService(account_service=self._accounts)
        self._limits = limits or LimitsService()
        self._recipients = recipients or RecipientsService(settings=self._settings)
        self._billing = billing or BillingService(settings=self._settings)
        self._identity = identity or IdentityService(settings=self._settings)
        self._provider_client = provider_client or ProviderClient(self._settings)
        self._providers = providers or ProvidersService(
            settings=self._settings, client=self._provider_client
        )
        self._audit = audit or AuditService()
        self._notifications = notifications or NotificationsService()

    def _now(self) -> datetime:
        return datetime.now(UTC)

    # --- 1. Create Quote ---
    def create_quote(
        self, db: Session, *, user_id: uuid.UUID, payload: CreateQuoteRequest
    ) -> QuoteResponse:
        acct = self._accounts.get_account(db, payload.account_id)
        if acct is None or acct.user_id != user_id:
            raise AppError(
                code="NOT_FOUND",
                title="Account not found",
                detail="Source account was not found.",
                status_code=404,
            )
        if acct.status == "FROZEN":
            raise AppError(
                code="ACCOUNT_FROZEN",
                title="Account frozen",
                detail="This account is frozen and cannot initiate payments.",
                status_code=403,
            )

        target_data, summary = self._resolve_quote_target(db, payload)
        calc = self._limits.calculate_fee_and_total(
            db,
            kind=payload.kind,
            amount_pesewas=payload.amount_pesewas,
            currency=acct.currency,
        )
        self._limits.check_limits(
            db, account_id=acct.id, amount_pesewas=payload.amount_pesewas
        )
        balance = self._ledger.get_balance(db, acct.id)
        if balance.available_balance_pesewas < calc.total_pesewas:
            raise AppError(
                code="INSUFFICIENT_FUNDS",
                title="Insufficient available balance",
                detail="That is more than your available balance once the fee is added.",
                status_code=422,
            )

        expires_at = self._now() + timedelta(seconds=QUOTE_TTL_SECONDS)
        quote = self._repo.create_quote(
            db,
            user_id=user_id,
            account_id=acct.id,
            config_version=calc.config_version,
            kind=payload.kind,
            payload=target_data,
            amount_pesewas=calc.amount_pesewas,
            fee_pesewas=calc.fee_pesewas,
            total_pesewas=calc.total_pesewas,
            currency=calc.currency,
            expires_at=expires_at,
        )
        db.commit()
        return QuoteResponse(
            quote_id=quote.id,
            kind=payload.kind,
            amount_pesewas=quote.amount_pesewas,
            fee_pesewas=quote.fee_pesewas,
            total_pesewas=quote.total_pesewas,
            currency=quote.currency,
            config_version=quote.config_version,
            expires_at=quote.expires_at,
            summary=summary,
        )

    def _resolve_quote_target(
        self, db: Session, payload: CreateQuoteRequest
    ) -> tuple[dict[str, Any], dict[str, Any]]:
        if payload.kind == "transfer":
            if not payload.bank_id or not payload.account_number:
                raise AppError(
                    code="VALIDATION_ERROR",
                    title="Missing transfer details",
                    detail="Bank and account number are required for transfers.",
                    status_code=422,
                )
            lookup = self._recipients.lookup_directory_account(
                db, payload.bank_id, payload.account_number
            )
            if not lookup.found or lookup.recipient_name is None:
                raise AppError(
                    code="NOT_FOUND",
                    title="Recipient not found",
                    detail="Could not verify that recipient account at the selected bank.",
                    status_code=404,
                )
            masked = mask_account_number(lookup.account_number)
            extra = {
                "bank": lookup.bank_name,
                "account_number": lookup.account_number,
                "account_masked": masked,
                "note": (payload.note or "").strip(),
            }
            target = {
                "counterparty_name": lookup.recipient_name,
                "type_label": "Transfer",
                "spending_category": "transfers",
                "settlement_account": "SYS-EXTERNAL-SETTLEMENT",
                "auto_outcome": "success",
                "extra_data": extra,
            }
            summary: dict[str, Any] = {
                "counterparty_name": lookup.recipient_name,
                "bank_name": lookup.bank_name,
                "account_masked": masked,
            }
            return target, summary

        if payload.kind == "payment":
            if not payload.biller_id or not payload.customer_ref:
                raise AppError(
                    code="VALIDATION_ERROR",
                    title="Missing bill details",
                    detail="Biller and customer reference are required for bill payments.",
                    status_code=422,
                )
            biller = self._billing.get_biller(db, payload.biller_id)
            if biller is None:
                raise AppError(
                    code="NOT_FOUND",
                    title="Biller not found",
                    detail="The selected biller was not found.",
                    status_code=404,
                )
            cleaned_ref = payload.customer_ref.strip().replace(" ", "")
            customer_name = self._billing.lookup_customer_name(db, biller.id, cleaned_ref)
            masked = mask_account_number(cleaned_ref)
            auto_outcome = str(biller.options.get("auto_outcome", "success"))
            extra = {
                "biller_code": biller.code,
                "category_name": biller.category.title(),
                "account_type_or_plan": (payload.option or "").strip(),
                "customer_ref_masked": masked,
                "customer_name": customer_name or "",
            }
            target = {
                "counterparty_name": biller.name,
                "type_label": f"{biller.category.title()} bill",
                "spending_category": biller.category.lower(),
                "settlement_account": "SYS-BILLER-SETTLEMENT",
                "auto_outcome": auto_outcome,
                "extra_data": extra,
            }
            summary = {
                "counterparty_name": biller.name,
                "category": biller.category,
                "customer_ref_masked": masked,
                "customer_name": customer_name,
            }
            return target, summary

        # purchase (airtime)
        if not payload.network_id or not payload.phone_number:
            raise AppError(
                code="VALIDATION_ERROR",
                title="Missing airtime details",
                detail="Network and phone number are required for airtime purchases.",
                status_code=422,
            )
        network = self._billing.get_network(db, payload.network_id)
        if network is None:
            raise AppError(
                code="NOT_FOUND",
                title="Network not found",
                detail="The selected telecom network was not found.",
                status_code=404,
            )
        normalized_phone = normalize_mobile_number(payload.phone_number)
        masked = mask_account_number(normalized_phone)
        extra = {
            "network_code": network.code,
            "network_name": network.name,
            "phone_masked": masked,
        }
        target = {
            "counterparty_name": network.name,
            "type_label": "Airtime purchase",
            "spending_category": "airtime",
            "settlement_account": "SYS-TELECOM-SETTLEMENT",
            "auto_outcome": "success",
            "extra_data": extra,
        }
        summary = {
            "counterparty_name": network.name,
            "phone_masked": masked,
        }
        return target, summary

    # --- 2. Confirm Payment (Phase A commit -> Phase B HTTP -> Phase C settle) ---
    def confirm_payment(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        idempotency_key: str | None,
        payload: ConfirmPaymentRequest,
    ) -> TransactionStatusResponse:
        key = (idempotency_key or "").strip()
        if not key:
            raise AppError(
                code="IDEMPOTENCY_KEY_REQUIRED",
                title="Idempotency key required",
                detail="Provide an Idempotency-Key header to confirm this payment.",
                status_code=400,
            )

        req_hash = _hash_request({"quote_id": str(payload.quote_id)})
        idem, _created = self._repo.insert_or_lock_idempotency_key(
            db,
            user_id=user_id,
            scope=IDEMPOTENCY_SCOPE_PAYMENT,
            key=key,
            state="IN_PROGRESS",
            request_hash=req_hash,
        )

        if idem.state == "VOID":
            db.commit()
            raise AppError(
                code="IDEMPOTENCY_KEY_VOIDED",
                title="Request voided",
                detail="This request was previously voided and cannot be executed.",
                status_code=409,
            )
        if idem.request_hash != req_hash:
            db.rollback()
            raise AppError(
                code="IDEMPOTENCY_KEY_CONFLICT",
                title="Idempotency key conflict",
                detail="This Idempotency-Key was already used with a different request.",
                status_code=409,
            )
        if idem.transaction_id is not None:
            existing_tx = self._repo.get_transaction_by_id(db, idem.transaction_id)
            if existing_tx is not None:
                resp = _to_status_response(existing_tx)
                db.commit()
                return resp

        now = self._now()
        quote = self._repo.get_quote_for_update(db, payload.quote_id, user_id)
        if quote is None:
            db.rollback()
            raise AppError(
                code="NOT_FOUND",
                title="Quote not found",
                detail="Payment quote was not found.",
                status_code=404,
            )
        if quote.consumed_at is not None:
            db.rollback()
            raise AppError(
                code="QUOTE_ALREADY_USED",
                title="Quote already used",
                detail="This quote has already been confirmed.",
                status_code=409,
            )
        if quote.expires_at <= now:
            db.rollback()
            raise AppError(
                code="QUOTE_EXPIRED",
                title="Quote expired",
                detail="This quote has expired. Please review a fresh quote.",
                status_code=410,
            )

        # Verify PIN in independent session so failed guesses always commit.
        self._identity.verify_pin_with_lockout(
            user_id=user_id,
            pin=payload.pin,
            invalid_code="PIN_INVALID",
            invalid_detail="Incorrect PIN. Please try again.",
        )

        # Reserve daily limit + create tx + place hold + outbox + commit BEFORE HTTP call.
        self._limits.reserve_daily_limit(
            db, account_id=quote.account_id, amount_pesewas=quote.amount_pesewas
        )

        target = dict(quote.payload or {})
        reference = _generate_reference()
        scenario = self._providers.get_scenario(db)
        auto_outcome = str(target.get("auto_outcome", "success"))

        tx = self._repo.create_transaction(
            db,
            reference=reference,
            user_id=user_id,
            account_id=quote.account_id,
            quote_id=quote.id,
            idempotency_key=key,
            kind=quote.kind,
            type_label=str(target.get("type_label", quote.kind.title())),
            spending_category=str(target.get("spending_category") or quote.kind),
            counterparty_name=str(target.get("counterparty_name", "Counterparty")),
            amount_pesewas=quote.amount_pesewas,
            fee_pesewas=quote.fee_pesewas,
            total_pesewas=quote.total_pesewas,
            currency=quote.currency,
            extra_data={
                **dict(target.get("extra_data", {})),
                "settlement_account": str(
                    target.get("settlement_account", "SYS-EXTERNAL-SETTLEMENT")
                ),
                "auto_outcome": auto_outcome,
                "scenario": scenario,
            },
        )
        tx.internal_status = validate_internal_transition("CREATED", "PROCESSING")

        self._ledger.place_hold(
            db,
            account_id=quote.account_id,
            transaction_id=tx.id,
            amount_pesewas=quote.total_pesewas,
            currency=quote.currency,
        )

        quote.consumed_at = now
        idem.transaction_id = tx.id
        idem.response_status = 200

        self._repo.insert_outbox_event(
            db,
            aggregate_type="transaction",
            aggregate_id=tx.id,
            event_type="PAYMENT_INITIATED",
            payload={
                "transaction_id": str(tx.id),
                "reference": tx.reference,
                "kind": tx.kind,
                "amount_pesewas": tx.amount_pesewas,
                "fee_pesewas": tx.fee_pesewas,
                "currency": tx.currency,
                "counterparty": tx.counterparty_name,
                "scenario": scenario,
                "auto_outcome": auto_outcome,
            },
        )
        self._audit.record(
            db,
            actor_type="CUSTOMER",
            actor_id=user_id,
            action="PAYMENT_INITIATED",
            resource_type="transaction",
            resource_id=str(tx.id),
            details={"reference": tx.reference, "total_pesewas": tx.total_pesewas},
        )
        tx_id = tx.id
        tx_ref = tx.reference
        tx_kind = tx.kind
        tx_amount = tx.amount_pesewas
        tx_fee = tx.fee_pesewas
        tx_currency = tx.currency
        tx_counterparty = tx.counterparty_name
        db.commit()  # Release ALL DB locks before calling simulator!

        # Phase B: Call provider simulator outside any DB transaction.
        result = self._provider_client.submit_payment(
            reference=tx_ref,
            kind=tx_kind,
            amount_pesewas=tx_amount,
            fee_pesewas=tx_fee,
            currency=tx_currency,
            counterparty=tx_counterparty,
            scenario=scenario,
            auto_outcome=auto_outcome,
        )

        # Phase C: Apply definitive outcome (or keep PROCESSING + enqueue poll job).
        return self.apply_provider_outcome(db, transaction_id=tx_id, result=result)

    def apply_provider_outcome(
        self,
        db: Session,
        *,
        transaction_id: uuid.UUID,
        result: ProviderResult,
    ) -> TransactionStatusResponse:
        now = self._now()
        tx = self._repo.lock_transaction_by_id(db, transaction_id)
        if tx is None:
            raise AppError(
                code="NOT_FOUND",
                title="Transaction not found",
                detail="Transaction was not found.",
                status_code=404,
            )

        if result.provider_ref and not tx.provider_ref:
            tx.provider_ref = result.provider_ref

        # Already terminal -> ignore duplicate or out-of-order outcomes idempotently.
        if tx.internal_status in ("SUCCESSFUL", "FAILED"):
            resp = _to_status_response(tx)
            db.commit()
            return resp

        if result.status == "PENDING":
            self._repo.enqueue_job_if_missing(
                db,
                job_type="POLL_PROVIDER_STATUS",
                dedupe_key=f"poll:{tx.id}",
                payload={"transaction_id": str(tx.id)},
                run_after=now + timedelta(seconds=2),
            )
            resp = _to_status_response(tx)
            db.commit()
            return resp

        if result.status == "SUCCESSFUL":
            tx.internal_status = validate_internal_transition(
                cast(InternalStatus, tx.internal_status), "SUCCESSFUL"
            )
            credit_legs = self._build_settlement_credit_legs(db, tx)
            self._ledger.capture_hold_and_post(
                db,
                transaction_id=tx.id,
                journal_type=tx.kind.upper(),
                description=f"{tx.type_label}: {tx.counterparty_name}",
                credit_legs=credit_legs,
                idempotency_ref=f"settle:{tx.id}",
            )
            tx.money_deducted = True
            tx.failure_reason = None
            resp = _to_status_response(tx)
            self._mark_idempotency_completed(db, tx.id, resp)
            db.commit()
            return resp

        if result.status == "FAILED":
            tx.internal_status = validate_internal_transition(
                cast(InternalStatus, tx.internal_status), "FAILED"
            )
            self._ledger.release_hold(db, transaction_id=tx.id)
            self._limits.release_daily_limit(
                db, account_id=tx.account_id, amount_pesewas=tx.amount_pesewas
            )
            tx.money_deducted = False
            tx.failure_reason = result.failure_reason or "Transaction was declined."
            resp = _to_status_response(tx)
            self._mark_idempotency_completed(db, tx.id, resp)
            db.commit()
            return resp

        # FAILED_AFTER_DEBIT: preserve original debit entry and enqueue reversal job.
        credit_legs = self._build_settlement_credit_legs(db, tx)
        self._ledger.capture_hold_and_post(
            db,
            transaction_id=tx.id,
            journal_type=tx.kind.upper(),
            description=f"{tx.type_label}: {tx.counterparty_name} (failed after debit)",
            credit_legs=credit_legs,
            idempotency_ref=f"settle:{tx.id}",
        )
        tx.internal_status = validate_internal_transition(
            cast(InternalStatus, tx.internal_status), "FAILED"
        )
        tx.reversal_status = validate_reversal_transition(
            cast(ReversalStatus, tx.reversal_status), "IN_PROGRESS"
        )
        tx.money_deducted = True
        tx.failure_reason = (
            result.failure_reason or "Provider failed after debit; reversal in progress."
        )
        self._repo.enqueue_job_if_missing(
            db,
            job_type="REVERSE_TRANSACTION",
            dedupe_key=f"reverse:{tx.id}",
            payload={"transaction_id": str(tx.id)},
            run_after=now,
        )
        self._notifications.create_alert(
            db,
            user_id=tx.user_id,
            transaction_id=tx.id,
            kind="reversal_pending",
            category="transaction",
            severity="warning",
            title=f"Reversal in progress: {tx.counterparty_name}",
            subtitle=f"Reference {tx.reference} failed after debit and is being reversed.",
        )
        resp = _to_status_response(tx)
        self._mark_idempotency_completed(db, tx.id, resp)
        db.commit()
        return resp

    def _build_settlement_credit_legs(
        self, db: Session, tx: Transaction
    ) -> list[JournalLine]:
        settlement_code = str(
            (tx.extra_data or {}).get("settlement_account", "SYS-EXTERNAL-SETTLEMENT")
        )
        settlement_acct = self._accounts.get_by_account_number(db, settlement_code)
        if settlement_acct is None:
            raise AppError(
                code="INTERNAL_SERVER_ERROR",
                title="System account missing",
                detail=f"Settlement account {settlement_code} is missing.",
                status_code=500,
            )
        legs: list[JournalLine] = [
            JournalLine(
                account_id=settlement_acct.id,
                entry_type="CREDIT",
                amount_pesewas=tx.amount_pesewas,
                description=f"Settlement: {tx.counterparty_name}",
            )
        ]
        if tx.fee_pesewas > 0:
            fee_acct = self._accounts.get_by_account_number(db, "SYS-FEE-REVENUE")
            if fee_acct is None:
                raise AppError(
                    code="INTERNAL_SERVER_ERROR",
                    title="System account missing",
                    detail="Fee revenue system account is missing.",
                    status_code=500,
                )
            legs.append(
                JournalLine(
                    account_id=fee_acct.id,
                    entry_type="CREDIT",
                    amount_pesewas=tx.fee_pesewas,
                    description=f"{tx.type_label} fee",
                )
            )
        return legs

    def _mark_idempotency_completed(
        self, db: Session, transaction_id: uuid.UUID, resp: TransactionStatusResponse
    ) -> None:
        idem = self._repo.get_idempotency_key_by_tx_for_update(db, transaction_id)
        if idem is not None:
            idem.state = "COMPLETED"
            idem.response_status = 200
            idem.response_body = resp.model_dump(mode="json")

    # --- 3. Void-on-Missing Idempotency Lookup ---
    def lookup_by_idempotency_key(
        self, db: Session, *, user_id: uuid.UUID, key: str
    ) -> IdempotencyLookupResponse:
        cleaned = key.strip()
        if not cleaned:
            raise AppError(
                code="VALIDATION_ERROR",
                title="Invalid idempotency key",
                detail="Idempotency key cannot be empty.",
                status_code=422,
            )
        idem, _created = self._repo.insert_or_lock_idempotency_key(
            db,
            user_id=user_id,
            scope=IDEMPOTENCY_SCOPE_PAYMENT,
            key=cleaned,
            state="VOID",
            request_hash="VOID",
        )
        if idem.state == "VOID":
            db.commit()
            return IdempotencyLookupResponse(
                found=False,
                voided=True,
                money_deducted=False,
                message="Request was not received; no money has been deducted.",
            )
        if idem.transaction_id is not None:
            tx = self._repo.get_transaction_by_id(db, idem.transaction_id)
            if tx is not None:
                db.commit()
                return IdempotencyLookupResponse(
                    found=True,
                    voided=False,
                    money_deducted=tx.money_deducted,
                    message="Transaction found.",
                    transaction=_to_status_response(tx),
                )
        db.commit()
        return IdempotencyLookupResponse(
            found=True,
            voided=False,
            money_deducted=False,
            message="Request is currently being processed.",
        )

    # --- 4. Get, List, Receipt & Refresh Transaction ---
    def list_transactions(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        query: str | None = None,
        tx_type: str | None = None,
        status_filter: str | None = None,
        limit: int = 20,
        cursor: str | None = None,
    ) -> CursorPage[TransactionStatusResponse]:
        decoded = decode_cursor(cursor) if cursor else None
        rows = self._repo.list_transactions_paginated(
            db,
            user_id=user_id,
            query=query,
            tx_type=tx_type,
            status_filter=status_filter,
            cursor=decoded,
            limit=limit,
        )
        has_more = len(rows) > limit
        page_rows = rows[:limit]
        items = [_to_status_response(tx) for tx in page_rows]
        next_cursor = (
            encode_cursor(page_rows[-1].created_at, page_rows[-1].id)
            if has_more and page_rows
            else None
        )
        return CursorPage(items=items, next_cursor=next_cursor, has_more=has_more)

    def get_transaction_receipt(
        self, db: Session, *, user_id: uuid.UUID, transaction_id: uuid.UUID
    ) -> TransactionReceiptResponse:
        tx = self._repo.get_transaction_for_user(db, transaction_id, user_id)
        if tx is None:
            raise AppError(
                code="NOT_FOUND",
                title="Transaction not found",
                detail="Transaction was not found.",
                status_code=404,
            )
        acct = self._accounts.get_account(db, tx.account_id)
        source_masked = (
            mask_account_number(acct.account_number) if acct is not None else "••••"
        )
        sanitized_extra = {
            str(k): redact_value(str(k), v)
            for k, v in dict(tx.extra_data or {}).items()
            if k not in {"settlement_account", "auto_outcome", "scenario"}
        }
        internal = cast(InternalStatus, tx.internal_status)
        rev = cast(ReversalStatus, tx.reversal_status)
        return TransactionReceiptResponse(
            transaction_id=tx.id,
            reference=tx.reference,
            kind=tx.kind,
            type_label=tx.type_label,
            spending_category=tx.spending_category,
            direction=tx.direction,
            status=to_external_status(internal),
            money_deducted=tx.money_deducted,
            reversal_status=rev,
            source_account_masked=source_masked,
            counterparty_name=tx.counterparty_name,
            counterparty_details=sanitized_extra,
            amount_pesewas=tx.amount_pesewas,
            fee_pesewas=tx.fee_pesewas,
            total_pesewas=tx.total_pesewas,
            currency=tx.currency,
            authorisation_note="Authorised with customer PIN",
            failure_reason=tx.failure_reason,
            created_at=tx.created_at,
            updated_at=tx.updated_at,
        )

    def get_transaction_for_user_snapshot(
        self, db: Session, user_id: uuid.UUID, transaction_id: uuid.UUID
    ) -> TransactionSnapshotDTO | None:
        tx = self._repo.get_transaction_for_user(db, transaction_id, user_id)
        if tx is None:
            return None
        return _to_snapshot_dto(tx)

    def get_transaction_snapshot_by_id(
        self, db: Session, transaction_id: uuid.UUID
    ) -> TransactionSnapshotDTO | None:
        tx = self._repo.get_transaction_by_id(db, transaction_id)
        if tx is None:
            return None
        return _to_snapshot_dto(tx)

    def list_transactions_for_reconciliation(
        self, db: Session
    ) -> list[TransactionSnapshotDTO]:
        return [
            _to_snapshot_dto(tx)
            for tx in self._repo.list_outgoing_for_reconciliation(db)
        ]

    def get_transaction(
        self, db: Session, *, user_id: uuid.UUID, transaction_id: uuid.UUID
    ) -> TransactionStatusResponse:
        tx = self._repo.get_transaction_for_user(db, transaction_id, user_id)
        if tx is None:
            raise AppError(
                code="NOT_FOUND",
                title="Transaction not found",
                detail="Transaction was not found.",
                status_code=404,
            )
        return _to_status_response(tx)

    def refresh_transaction(
        self, db: Session, *, user_id: uuid.UUID, transaction_id: uuid.UUID
    ) -> TransactionStatusResponse:
        tx = self._repo.get_transaction_for_user(db, transaction_id, user_id)
        if tx is None:
            raise AppError(
                code="NOT_FOUND",
                title="Transaction not found",
                detail="Transaction was not found.",
                status_code=404,
            )
        if tx.internal_status != "PROCESSING":
            return _to_status_response(tx)

        tx_id = tx.id
        tx_ref = tx.reference
        db.commit()  # Release read transaction before HTTP call.

        result = self._provider_client.get_payment_status(tx_ref)
        return self.apply_provider_outcome(db, transaction_id=tx_id, result=result)

    # --- 5. Signed Webhook Handler (idempotent + out-of-order safe) ---
    def handle_provider_webhook(
        self,
        db: Session,
        *,
        event_id: str,
        signature: str,
        payload: WebhookPayload,
    ) -> dict[str, object]:
        is_new = self._repo.insert_webhook_receipt_if_new(
            db,
            provider_event_id=event_id,
            signature=signature,
            payload=payload.model_dump(mode="json"),
        )
        if not is_new:
            db.commit()
            return {"status": "duplicate_ignored", "event_id": event_id}

        tx = self._repo.lock_transaction_by_reference(db, payload.reference)
        if tx is None:
            db.commit()
            return {"status": "ignored_unknown_reference", "event_id": event_id}

        if payload.status == "PROCESSING":
            db.commit()
            return {"status": "ignored_non_terminal", "event_id": event_id}

        tx_id = tx.id
        result = ProviderResult(
            status=payload.status,
            provider_ref=payload.provider_ref,
            failure_reason=payload.failure_reason,
        )
        resp = self.apply_provider_outcome(db, transaction_id=tx_id, result=result)
        return {
            "status": "processed",
            "event_id": event_id,
            "transaction_status": resp.status,
            "reversal_status": resp.reversal_status,
        }

    # --- 6. Worker Processors ---
    def process_outbox_batch(self, db: Session, *, limit: int = 20) -> int:
        events = self._repo.claim_unpublished_outbox_events(db, limit=limit)
        now = self._now()
        for event in events:
            if event.event_type == "PAYMENT_INITIATED":
                self._repo.enqueue_job_if_missing(
                    db,
                    job_type="POLL_PROVIDER_STATUS",
                    dedupe_key=f"poll:{event.aggregate_id}",
                    payload=dict(event.payload or {}),
                    run_after=now,
                )
            event.published_at = now
        db.commit()
        return len(events)

    def process_jobs_batch(self, db: Session, *, limit: int = 20) -> int:
        now = self._now()
        jobs = self._repo.claim_due_jobs(db, now=now, limit=limit)
        job_snapshots = [
            (j.id, j.job_type, dict(j.payload or {}), j.attempts, j.max_attempts)
            for j in jobs
        ]
        db.commit()  # Release job locks before any provider HTTP call.

        processed = 0
        for job_id, job_type, payload, attempts, max_attempts in job_snapshots:
            try:
                if job_type == "POLL_PROVIDER_STATUS":
                    self._execute_poll_job(db, job_id, payload, attempts, max_attempts)
                elif job_type == "REVERSE_TRANSACTION":
                    self._execute_reversal_job(db, job_id, payload)
                else:
                    self._finish_job(db, job_id, status="COMPLETED")
                processed += 1
            except Exception as exc:
                db.rollback()
                self._retry_or_fail_job(db, job_id, attempts, max_attempts, str(exc))
        return processed

    def _execute_poll_job(
        self,
        db: Session,
        job_id: uuid.UUID,
        payload: dict[str, Any],
        attempts: int,
        max_attempts: int,
    ) -> None:
        tx_id = uuid.UUID(str(payload["transaction_id"]))
        tx = self._repo.get_transaction_by_id(db, tx_id)
        if tx is None or tx.internal_status != "PROCESSING":
            self._finish_job(db, job_id, status="COMPLETED")
            return

        extra = dict(tx.extra_data or {})
        tx_ref = tx.reference
        tx_kind = tx.kind
        tx_amount = tx.amount_pesewas
        tx_fee = tx.fee_pesewas
        tx_currency = tx.currency
        tx_counterparty = tx.counterparty_name
        tx_provider_ref = tx.provider_ref
        db.commit()

        # Check existing status first; if API crashed before submitting, submit idempotently.
        result = self._provider_client.get_payment_status(tx_ref)
        if result.status == "PENDING" and tx_provider_ref is None:
            result = self._provider_client.submit_payment(
                reference=tx_ref,
                kind=tx_kind,
                amount_pesewas=tx_amount,
                fee_pesewas=tx_fee,
                currency=tx_currency,
                counterparty=tx_counterparty,
                scenario=str(extra.get("scenario", "auto")),
                auto_outcome=str(extra.get("auto_outcome", "success")),
            )

        updated = self.apply_provider_outcome(db, transaction_id=tx_id, result=result)
        if updated.status != "PENDING":
            self._finish_job(db, job_id, status="COMPLETED")
        else:
            # Keep polling with bounded backoff; do not fail pending transactions.
            self._reschedule_job(
                db, job_id, delay_seconds=min(30, 2 * max(1, attempts))
            )

    def _execute_reversal_job(
        self,
        db: Session,
        job_id: uuid.UUID,
        payload: dict[str, Any],
    ) -> None:
        tx_id = uuid.UUID(str(payload["transaction_id"]))
        tx = self._repo.lock_transaction_by_id(db, tx_id)
        if tx is None or tx.reversal_status == "COMPLETED":
            self._finish_job(db, job_id, status="COMPLETED")
            return
        if tx.reversal_status != "IN_PROGRESS":
            self._finish_job(db, job_id, status="COMPLETED")
            return

        orig_journal_id = self._ledger.get_journal_id_by_idempotency_ref(
            db, f"settle:{tx.id}"
        )
        if orig_journal_id is None:
            raise AppError(
                code="JOURNAL_NOT_FOUND",
                title="Settlement journal missing",
                detail=f"Cannot reverse transaction {tx.reference}; settlement journal missing.",
                status_code=500,
            )

        self._ledger.post_reversal_journal(
            db,
            original_journal_id=orig_journal_id,
            description=f"Reversal for {tx.reference}",
            transaction_id=tx.id,
            idempotency_ref=f"reversal:{tx.id}",
        )
        self._limits.release_daily_limit(
            db, account_id=tx.account_id, amount_pesewas=tx.amount_pesewas
        )
        tx.reversal_status = validate_reversal_transition(
            cast(ReversalStatus, tx.reversal_status), "COMPLETED"
        )
        tx.money_deducted = False
        tx.failure_reason = "Transaction failed after debit and has been reversed."
        self._notifications.resolve_alerts_for_transaction(
            db, user_id=tx.user_id, transaction_id=tx.id
        )
        self._notifications.create_alert(
            db,
            user_id=tx.user_id,
            transaction_id=tx.id,
            kind="reversal_completed",
            category="transaction",
            severity="info",
            title=f"Funds returned: {tx.counterparty_name}",
            subtitle=f"Reversal completed for {tx.reference}.",
        )
        resp = _to_status_response(tx)
        self._mark_idempotency_completed(db, tx.id, resp)
        self._finish_job(db, job_id, status="COMPLETED")

    def _finish_job(
        self, db: Session, job_id: uuid.UUID, *, status: str
    ) -> None:
        from app.modules.payments.models import Job

        job = db.get(Job, job_id)
        if job is not None:
            job.status = status
            job.locked_at = None
        db.commit()

    def _reschedule_job(
        self, db: Session, job_id: uuid.UUID, *, delay_seconds: int
    ) -> None:
        from app.modules.payments.models import Job

        job = db.get(Job, job_id)
        if job is not None:
            job.status = "PENDING"
            job.locked_at = None
            job.run_after = self._now() + timedelta(seconds=delay_seconds)
        db.commit()

    def _retry_or_fail_job(
        self,
        db: Session,
        job_id: uuid.UUID,
        attempts: int,
        max_attempts: int,
        error_msg: str,
    ) -> None:
        from app.modules.payments.models import Job

        job = db.get(Job, job_id)
        if job is not None:
            job.last_error = error_msg[:500]
            job.locked_at = None
            if attempts >= max_attempts:
                job.status = "FAILED"
            else:
                job.status = "PENDING"
                job.run_after = self._now() + timedelta(seconds=min(30, 2**attempts))
        db.commit()

    def escalate_stuck_pending_transactions(self, db: Session) -> int:
        from app.modules.backoffice.service import BackofficeService

        backoffice = BackofficeService(settings=self._settings)
        cutoff = self._now() - timedelta(
            seconds=self._settings.pending_escalation_age_seconds
        )
        stuck = self._repo.list_stuck_pending_transactions(db, older_than=cutoff)
        escalated = 0
        for tx in stuck:
            created = backoffice.create_escalation_if_missing(
                db,
                transaction_id=tx.id,
                reason=(
                    f"Transaction {tx.reference} stuck in PROCESSING beyond "
                    f"{self._settings.pending_escalation_age_seconds}s"
                ),
            )
            if created:
                escalated += 1
        db.commit()
        return escalated
