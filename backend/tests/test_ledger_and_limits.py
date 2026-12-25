"""Comprehensive unit & integration tests covering 100% branches of ledger and limits."""

from __future__ import annotations

import uuid
from collections.abc import Generator
from datetime import UTC, date, datetime

import pytest
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import Settings
from app.core.database import SessionLocal
from app.core.errors import AppError
from app.modules.accounts.models import Account
from app.modules.accounts.service import AccountService
from app.modules.customers.models import User
from app.modules.ledger.schemas import JournalLine, require_positive_int_pesewas
from app.modules.ledger.service import LedgerService
from app.modules.limits.models import FeeLimitConfig
from app.modules.limits.service import (
    DEFAULT_AIRTIME_FEE_PESEWAS,
    DEFAULT_BILL_FEE_PESEWAS,
    DEFAULT_DAILY_LIMIT_PESEWAS,
    DEFAULT_PER_TX_LIMIT_PESEWAS,
    DEFAULT_TRANSFER_FEE_TIER1_PESEWAS,
    DEFAULT_TRANSFER_FEE_TIER2_PESEWAS,
    LimitsService,
)
from app.modules.payments.models import Transaction
from scripts.seed import (
    ALEX_ACCOUNT_NUMBER,
    ALEX_PENDING_HOLD_PESEWAS,
    ALEX_TARGET_AVAILABLE_PESEWAS,
    seed_database,
)


@pytest.fixture
def db() -> Generator[Session, None, None]:
    session = SessionLocal()
    try:
        yield session
    finally:
        session.close()


def _make_user(db: Session, tag: str) -> User:
    u = User(
        full_name=f"Test User {tag}",
        mobile_number=f"02{uuid.uuid4().int % 100_000_000:08d}",
        email=f"{tag}-{uuid.uuid4().hex[:6]}@emberbank.demo",
        region="Greater Accra",
        consent_accepted=True,
        consent_accepted_at=datetime.now(UTC),
    )
    db.add(u)
    db.flush()
    return u


def _make_account(
    db: Session,
    *,
    account_type: str = "EVERYDAY",
    status: str = "ACTIVE",
    currency: str = "GHS",
) -> uuid.UUID:
    user_id = _make_user(db, "acct").id if account_type == "EVERYDAY" else None
    svc = AccountService()
    acct = svc.create_account(
        db,
        user_id=user_id,
        account_number=f"ACCT-{uuid.uuid4().hex[:14]}",
        account_name=f"{account_type} Test",
        account_type=account_type,  # type: ignore[arg-type]
        status=status,  # type: ignore[arg-type]
        currency=currency,
    )
    return acct.id


def _make_tx(db: Session, account_id: uuid.UUID, amount: int) -> uuid.UUID:
    acct = db.get(Account, account_id)
    assert acct is not None
    owner_id = acct.user_id or _make_user(db, "tx").id
    tx = Transaction(
        reference=f"NB-T-{uuid.uuid4().hex[:12]}",
        user_id=owner_id,
        account_id=account_id,
        kind="transfer",
        type_label="Transfer",
        direction="out",
        counterparty_name="Counterparty",
        internal_status="PROCESSING",
        reversal_status="NONE",
        money_deducted=False,
        amount_pesewas=amount,
        fee_pesewas=0,
        total_pesewas=amount,
        currency=acct.currency,
    )
    db.add(tx)
    db.flush()
    return tx.id


def _fund_account(
    db: Session, ledger: LedgerService, sys_id: uuid.UUID, acct_id: uuid.UUID, amount: int
) -> None:
    ledger.post_journal(
        db,
        journal_type="FUNDING",
        description="Test funding",
        lines=[
            JournalLine(sys_id, "DEBIT", amount, "Funding out"),
            JournalLine(acct_id, "CREDIT", amount, "Funding in"),
        ],
    )


def test_strict_integer_pesewa_validation() -> None:
    assert require_positive_int_pesewas(1) == 1
    for bad in (0, -100, True, False, 1.5, "100"):
        with pytest.raises(ValueError, match="positive integer"):
            require_positive_int_pesewas(bad)  # type: ignore[arg-type]


def test_post_journal_idempotency_and_error_branches(db: Session) -> None:
    ledger = LedgerService()
    sys_id = _make_account(db, account_type="SYSTEM")
    cust_id = _make_account(db, account_type="EVERYDAY")
    frozen_id = _make_account(db, account_type="EVERYDAY", status="FROZEN")
    usd_id = _make_account(db, account_type="SYSTEM", currency="USD")
    db.commit()

    # Non-existent account balance
    with pytest.raises(AppError) as exc_info:
        ledger.get_balance(db, uuid.uuid4())
    assert exc_info.value.code == "ACCOUNT_NOT_FOUND"

    # Too few lines
    with pytest.raises(AppError) as exc_info:
        ledger.post_journal(
            db,
            journal_type="BAD",
            description="Single line",
            lines=[JournalLine(sys_id, "CREDIT", 100, "only one")],
        )
    assert exc_info.value.code == "UNBALANCED_JOURNAL"

    # Unbalanced sum
    with pytest.raises(AppError) as exc_info:
        ledger.post_journal(
            db,
            journal_type="BAD",
            description="Unbalanced",
            lines=[
                JournalLine(sys_id, "DEBIT", 100, "d"),
                JournalLine(cust_id, "CREDIT", 200, "c"),
            ],
        )
    assert exc_info.value.code == "UNBALANCED_JOURNAL"

    # Missing account inside journal
    with pytest.raises(AppError) as exc_info:
        ledger.post_journal(
            db,
            journal_type="BAD",
            description="Missing acct",
            lines=[
                JournalLine(sys_id, "DEBIT", 100, "d"),
                JournalLine(uuid.uuid4(), "CREDIT", 100, "c"),
            ],
        )
    assert exc_info.value.code == "ACCOUNT_NOT_FOUND"

    # Currency mismatch
    with pytest.raises(AppError) as exc_info:
        ledger.post_journal(
            db,
            journal_type="BAD",
            description="Currency mismatch",
            lines=[
                JournalLine(usd_id, "DEBIT", 100, "d"),
                JournalLine(cust_id, "CREDIT", 100, "c"),
            ],
        )
    assert exc_info.value.code == "CURRENCY_MISMATCH"

    # Frozen account debit rejected (unless ignore_frozen_account=True for reversals)
    with pytest.raises(AppError) as exc_info:
        ledger.post_journal(
            db,
            journal_type="BAD",
            description="Frozen debit",
            lines=[
                JournalLine(frozen_id, "DEBIT", 100, "d"),
                JournalLine(sys_id, "CREDIT", 100, "c"),
            ],
        )
    assert exc_info.value.code == "ACCOUNT_FROZEN"
    assert exc_info.value.status_code == 403

    ledger.post_journal(
        db,
        journal_type="REVERSAL",
        description="Reversal allowed on frozen account",
        allow_negative_customer=True,
        ignore_frozen_account=True,
        lines=[
            JournalLine(frozen_id, "DEBIT", 100, "d"),
            JournalLine(sys_id, "CREDIT", 100, "c"),
        ],
    )
    db.commit()

    # Insufficient funds on customer debit
    with pytest.raises(AppError) as exc_info:
        ledger.post_journal(
            db,
            journal_type="BAD",
            description="Overdraft",
            lines=[
                JournalLine(cust_id, "DEBIT", 500, "d"),
                JournalLine(sys_id, "CREDIT", 500, "c"),
            ],
        )
    assert exc_info.value.code == "INSUFFICIENT_FUNDS"

    # Successful idempotent posting + replay
    idem = f"idem-fund-{uuid.uuid4().hex}"
    j1 = ledger.post_journal(
        db,
        journal_type="FUNDING",
        description="Fund customer",
        idempotency_ref=idem,
        lines=[
            JournalLine(sys_id, "DEBIT", 10_000, "d"),
            JournalLine(cust_id, "CREDIT", 10_000, "c"),
        ],
    )
    db.commit()
    j2 = ledger.post_journal(
        db,
        journal_type="FUNDING",
        description="Fund customer replay",
        idempotency_ref=idem,
        lines=[
            JournalLine(sys_id, "DEBIT", 10_000, "d"),
            JournalLine(cust_id, "CREDIT", 10_000, "c"),
        ],
    )
    assert j1.id == j2.id
    assert ledger.get_balance(db, cust_id).available_balance_pesewas == 10_000

    # Debit within balance succeeds
    debit_j = ledger.post_journal(
        db,
        journal_type="TRANSFER",
        description="Spend",
        lines=[
            JournalLine(cust_id, "DEBIT", 4_000, "d"),
            JournalLine(sys_id, "CREDIT", 4_000, "c"),
        ],
    )
    db.commit()
    assert ledger.get_balance(db, cust_id).posted_balance_pesewas == 6_000

    # Reversal journal + idempotent reversal replay + missing original journal
    with pytest.raises(AppError) as exc_info:
        ledger.post_reversal_journal(
            db, original_journal_id=uuid.uuid4(), description="Missing orig"
        )
    assert exc_info.value.code == "JOURNAL_NOT_FOUND"

    rev_idem = f"idem-rev-{uuid.uuid4().hex}"
    r1 = ledger.post_reversal_journal(
        db, original_journal_id=debit_j.id, description="Reverse spend", idempotency_ref=rev_idem
    )
    db.commit()
    r2 = ledger.post_reversal_journal(
        db, original_journal_id=debit_j.id, description="Reverse replay", idempotency_ref=rev_idem
    )
    assert r1.id == r2.id
    assert r1.reverses_journal_id == debit_j.id
    assert ledger.get_balance(db, cust_id).posted_balance_pesewas == 10_000

    # Reversal without idempotency_ref also works
    r3 = ledger.post_reversal_journal(
        db, original_journal_id=r1.id, description="Re-apply spend"
    )
    db.commit()
    assert r3.reverses_journal_id == r1.id
    assert ledger.get_balance(db, cust_id).posted_balance_pesewas == 6_000


def test_holds_place_capture_release_and_error_branches(db: Session) -> None:
    ledger = LedgerService()
    sys_id = _make_account(db, account_type="SYSTEM")
    fee_id = _make_account(db, account_type="SYSTEM")
    cust_id = _make_account(db, account_type="EVERYDAY")
    frozen_id = _make_account(db, account_type="EVERYDAY", status="FROZEN")
    _fund_account(db, ledger, sys_id, cust_id, 20_000)
    db.commit()

    tx_missing = uuid.uuid4()
    tx_cap = _make_tx(db, cust_id, 5_100)
    tx_rel = _make_tx(db, cust_id, 3_000)
    tx_over = _make_tx(db, cust_id, 50_000)
    tx_frozen = _make_tx(db, frozen_id, 100)
    db.commit()

    # Frozen hold rejected
    with pytest.raises(AppError) as exc_info:
        ledger.place_hold(db, account_id=frozen_id, transaction_id=tx_frozen, amount_pesewas=100)
    assert exc_info.value.code == "ACCOUNT_FROZEN"

    # Insufficient funds hold rejected
    with pytest.raises(AppError) as exc_info:
        ledger.place_hold(db, account_id=cust_id, transaction_id=tx_over, amount_pesewas=50_000)
    assert exc_info.value.code == "INSUFFICIENT_FUNDS"

    # Place hold + idempotent replay + conflicting replay
    h1 = ledger.place_hold(db, account_id=cust_id, transaction_id=tx_cap, amount_pesewas=5_100)
    db.commit()
    h2 = ledger.place_hold(db, account_id=cust_id, transaction_id=tx_cap, amount_pesewas=5_100)
    assert h1.id == h2.id
    with pytest.raises(AppError) as exc_info:
        ledger.place_hold(db, account_id=cust_id, transaction_id=tx_cap, amount_pesewas=5_200)
    assert exc_info.value.code == "INVALID_STATE_TRANSITION"

    bal = ledger.get_balance(db, cust_id)
    assert bal.posted_balance_pesewas == 20_000
    assert bal.active_holds_pesewas == 5_100
    assert bal.available_balance_pesewas == 14_900

    # Capture errors: missing hold, bad leg type, wrong sum
    with pytest.raises(AppError) as exc_info:
        ledger.capture_hold_and_post(
            db,
            transaction_id=tx_missing,
            journal_type="TRANSFER",
            description="missing",
            credit_legs=[JournalLine(sys_id, "CREDIT", 100, "c")],
        )
    assert exc_info.value.code == "HOLD_NOT_FOUND"

    with pytest.raises(AppError) as exc_info:
        ledger.capture_hold_and_post(
            db,
            transaction_id=tx_cap,
            journal_type="TRANSFER",
            description="wrong leg type",
            credit_legs=[JournalLine(sys_id, "DEBIT", 5_100, "bad")],
        )
    assert exc_info.value.code == "UNBALANCED_JOURNAL"

    with pytest.raises(AppError) as exc_info:
        ledger.capture_hold_and_post(
            db,
            transaction_id=tx_cap,
            journal_type="TRANSFER",
            description="wrong sum",
            credit_legs=[JournalLine(sys_id, "CREDIT", 5_000, "short")],
        )
    assert exc_info.value.code == "UNBALANCED_JOURNAL"

    # Successful capture + idempotent replay + double capture rejected
    cap_idem = f"idem-cap-{uuid.uuid4().hex}"
    j_cap = ledger.capture_hold_and_post(
        db,
        transaction_id=tx_cap,
        journal_type="TRANSFER",
        description="Capture transfer + fee",
        idempotency_ref=cap_idem,
        credit_legs=[
            JournalLine(sys_id, "CREDIT", 5_000, "principal"),
            JournalLine(fee_id, "CREDIT", 100, "fee"),
        ],
    )
    db.commit()
    assert ledger.capture_hold_and_post(
        db,
        transaction_id=tx_cap,
        journal_type="TRANSFER",
        description="Capture replay",
        idempotency_ref=cap_idem,
        credit_legs=[
            JournalLine(sys_id, "CREDIT", 5_000, "principal"),
            JournalLine(fee_id, "CREDIT", 100, "fee"),
        ],
    ).id == j_cap.id

    with pytest.raises(AppError) as exc_info:
        ledger.capture_hold_and_post(
            db,
            transaction_id=tx_cap,
            journal_type="TRANSFER",
            description="Capture again",
            credit_legs=[JournalLine(sys_id, "CREDIT", 5_100, "again")],
        )
    assert exc_info.value.code == "INVALID_STATE_TRANSITION"

    bal_after_cap = ledger.get_balance(db, cust_id)
    assert bal_after_cap.posted_balance_pesewas == 14_900
    assert bal_after_cap.active_holds_pesewas == 0
    assert bal_after_cap.available_balance_pesewas == 14_900

    # Release missing hold & already-captured hold
    with pytest.raises(AppError) as exc_info:
        ledger.release_hold(db, transaction_id=tx_missing)
    assert exc_info.value.code == "HOLD_NOT_FOUND"

    with pytest.raises(AppError) as exc_info:
        ledger.release_hold(db, transaction_id=tx_cap)
    assert exc_info.value.code == "INVALID_STATE_TRANSITION"

    # Place and release hold (plus idempotent second release)
    ledger.place_hold(db, account_id=cust_id, transaction_id=tx_rel, amount_pesewas=3_000)
    db.commit()
    assert ledger.get_balance(db, cust_id).available_balance_pesewas == 11_900
    r1 = ledger.release_hold(db, transaction_id=tx_rel)
    db.commit()
    r2 = ledger.release_hold(db, transaction_id=tx_rel)
    assert r1.status == "RELEASED"
    assert r2.status == "RELEASED"
    assert ledger.get_balance(db, cust_id).available_balance_pesewas == 14_900


def test_limits_fees_and_daily_usage_all_branches(db: Session) -> None:
    limits = LimitsService()

    # Temporarily test missing active config + ensure_default_config creation path (rolled back)
    existing_cfgs = list(db.execute(select(FeeLimitConfig)).scalars().all())
    for c in existing_cfgs:
        db.delete(c)
    db.flush()
    with pytest.raises(AppError) as exc_info:
        limits.get_active_config(db)
    assert exc_info.value.code == "LIMIT_CONFIG_MISSING"
    created_cfg = limits.ensure_default_config(db)
    assert created_cfg.version == 1
    db.rollback()

    cfg1 = limits.ensure_default_config(db)
    db.commit()
    cfg2 = limits.ensure_default_config(db)
    assert cfg1.id == cfg2.id
    assert cfg1.version == 1

    # Verify default UTC usage_date path
    acct_utc = _make_account(db, account_type="EVERYDAY")
    db.commit()
    utc_usage = limits.check_limits(db, account_id=acct_utc, amount_pesewas=1_000)
    assert utc_usage.usage_date == datetime.now(UTC).date()

    # Invalid amounts
    for bad in (0, -5, True, 12.34):
        with pytest.raises(AppError) as exc_info:
            limits.calculate_fee_and_total(
                db, kind="transfer", amount_pesewas=bad  # type: ignore[arg-type]
            )
        assert exc_info.value.code == "INVALID_AMOUNT"

    # Fee tiers
    t1 = limits.calculate_fee_and_total(db, kind="transfer", amount_pesewas=50_000)
    assert t1.fee_pesewas == DEFAULT_TRANSFER_FEE_TIER1_PESEWAS
    assert t1.total_pesewas == 50_100

    t2 = limits.calculate_fee_and_total(db, kind="transfer", amount_pesewas=50_001)
    assert t2.fee_pesewas == DEFAULT_TRANSFER_FEE_TIER2_PESEWAS
    assert t2.total_pesewas == 50_251

    bill = limits.calculate_fee_and_total(db, kind="payment", amount_pesewas=10_000)
    assert bill.fee_pesewas == DEFAULT_BILL_FEE_PESEWAS
    assert bill.total_pesewas == 10_200

    air = limits.calculate_fee_and_total(db, kind="purchase", amount_pesewas=2_500)
    assert air.fee_pesewas == DEFAULT_AIRTIME_FEE_PESEWAS
    assert air.total_pesewas == 2_500

    # Per-tx and daily limit checks, reserve & release
    acct_id = _make_account(db, account_type="EVERYDAY")
    day = date(2026, 12, 19)
    db.commit()

    with pytest.raises(AppError) as exc_info:
        limits.check_limits(
            db, account_id=acct_id, amount_pesewas=DEFAULT_PER_TX_LIMIT_PESEWAS + 1, usage_date=day
        )
    assert exc_info.value.code == "PER_TX_LIMIT_EXCEEDED"

    with pytest.raises(AppError) as exc_info:
        limits.reserve_daily_limit(
            db, account_id=acct_id, amount_pesewas=DEFAULT_PER_TX_LIMIT_PESEWAS + 1, usage_date=day
        )
    assert exc_info.value.code == "PER_TX_LIMIT_EXCEEDED"

    ok = limits.check_limits(db, account_id=acct_id, amount_pesewas=400_000, usage_date=day)
    assert ok.remaining_daily_pesewas == DEFAULT_DAILY_LIMIT_PESEWAS

    u1 = limits.reserve_daily_limit(db, account_id=acct_id, amount_pesewas=500_000, usage_date=day)
    assert u1.total_debited_pesewas == 500_000
    u2 = limits.reserve_daily_limit(db, account_id=acct_id, amount_pesewas=400_000, usage_date=day)
    assert u2.total_debited_pesewas == 900_000
    db.commit()

    with pytest.raises(AppError) as exc_info:
        limits.check_limits(db, account_id=acct_id, amount_pesewas=200_000, usage_date=day)
    assert exc_info.value.code == "DAILY_LIMIT_EXCEEDED"

    with pytest.raises(AppError) as exc_info:
        limits.reserve_daily_limit(db, account_id=acct_id, amount_pesewas=200_000, usage_date=day)
    assert exc_info.value.code == "DAILY_LIMIT_EXCEEDED"

    u3 = limits.release_daily_limit(db, account_id=acct_id, amount_pesewas=300_000, usage_date=day)
    assert u3.total_debited_pesewas == 600_000
    u4 = limits.release_daily_limit(db, account_id=acct_id, amount_pesewas=999_999, usage_date=day)
    assert u4.total_debited_pesewas == 0
    db.commit()


def test_seed_through_ledger_service_is_idempotent_and_refuses_production(db: Session) -> None:
    prod_cfg = Settings(app_env="production")
    with pytest.raises(RuntimeError, match="forbidden"):
        seed_database(db, prod_cfg)

    s1 = seed_database(db)
    s2 = seed_database(db)
    assert s2["created_alex"] is False
    assert s1["alex_available_pesewas"] == ALEX_TARGET_AVAILABLE_PESEWAS
    assert s1["alex_posted_pesewas"] == ALEX_TARGET_AVAILABLE_PESEWAS + ALEX_PENDING_HOLD_PESEWAS
    assert s1["global_net_sum"] == 0
    assert s2["alex_available_pesewas"] == ALEX_TARGET_AVAILABLE_PESEWAS

    acct = AccountService().get_by_account_number(db, ALEX_ACCOUNT_NUMBER)
    assert acct is not None
    assert acct.cached_available_pesewas == ALEX_TARGET_AVAILABLE_PESEWAS
