"""Concurrency & deadlock-freedom tests against live PostgreSQL."""

from __future__ import annotations

import uuid
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, date, datetime

from app.core.database import SessionLocal
from app.core.errors import AppError
from app.modules.accounts.service import AccountService
from app.modules.customers.models import User
from app.modules.ledger.schemas import JournalLine
from app.modules.ledger.service import LedgerService
from app.modules.limits.service import LimitsService
from app.modules.payments.models import Transaction


def _create_acct_in_own_session(
    account_type: str = "EVERYDAY",
) -> tuple[uuid.UUID, uuid.UUID | None]:
    with SessionLocal() as db:
        user_id: uuid.UUID | None = None
        if account_type == "EVERYDAY":
            user = User(
                full_name="Concurrent User",
                mobile_number=f"05{uuid.uuid4().int % 100_000_000:08d}",
                email=f"conc-{uuid.uuid4().hex[:8]}@emberbank.demo",
                region="Ashanti",
                consent_accepted=True,
                consent_accepted_at=datetime.now(UTC),
            )
            db.add(user)
            db.flush()
            user_id = user.id
        acct = AccountService().create_account(
            db,
            user_id=user_id,
            account_number=f"CONC-{uuid.uuid4().hex[:14]}",
            account_name="Concurrency Test",
            account_type=account_type,  # type: ignore[arg-type]
        )
        db.commit()
        return acct.id, user_id


def _fund(sys_id: uuid.UUID, acct_id: uuid.UUID, amount: int) -> None:
    with SessionLocal() as db:
        LedgerService().post_journal(
            db,
            journal_type="FUNDING",
            description="Concurrency seed",
            lines=[
                JournalLine(sys_id, "DEBIT", amount, "Funding out"),
                JournalLine(acct_id, "CREDIT", amount, "Funding in"),
            ],
        )
        db.commit()


def test_concurrent_debits_cannot_overspend() -> None:
    sys_id, _ = _create_acct_in_own_session("SYSTEM")
    cust_id, _ = _create_acct_in_own_session("EVERYDAY")
    _fund(sys_id, cust_id, 10_000)

    def attempt_debit() -> str:
        with SessionLocal() as db:
            try:
                LedgerService().post_journal(
                    db,
                    journal_type="TRANSFER",
                    description="Race debit",
                    lines=[
                        JournalLine(cust_id, "DEBIT", 2_000, "Debit leg"),
                        JournalLine(sys_id, "CREDIT", 2_000, "Credit leg"),
                    ],
                )
                db.commit()
                return "OK"
            except AppError as exc:
                db.rollback()
                return exc.code

    with ThreadPoolExecutor(max_workers=20) as pool:
        results = list(pool.map(lambda _: attempt_debit(), range(20)))

    assert results.count("OK") == 5
    assert results.count("INSUFFICIENT_FUNDS") == 15

    with SessionLocal() as db:
        bal = LedgerService().get_balance(db, cust_id)
        assert bal.posted_balance_pesewas == 0
        assert bal.available_balance_pesewas == 0
        assert LedgerService().get_global_net_sum(db) == 0


def test_concurrent_holds_cannot_overspend() -> None:
    sys_id, _ = _create_acct_in_own_session("SYSTEM")
    cust_id, user_id = _create_acct_in_own_session("EVERYDAY")
    assert user_id is not None
    _fund(sys_id, cust_id, 10_000)

    tx_ids: list[uuid.UUID] = []
    with SessionLocal() as db:
        for _ in range(20):
            tx = Transaction(
                reference=f"NB-H-{uuid.uuid4().hex[:12]}",
                user_id=user_id,
                account_id=cust_id,
                kind="payment",
                type_label="Bill",
                direction="out",
                counterparty_name="City Water",
                internal_status="PROCESSING",
                reversal_status="NONE",
                money_deducted=False,
                amount_pesewas=2_000,
                fee_pesewas=0,
                total_pesewas=2_000,
                currency="GHS",
            )
            db.add(tx)
            db.flush()
            tx_ids.append(tx.id)
        db.commit()

    def attempt_hold(tx_id: uuid.UUID) -> str:
        with SessionLocal() as db:
            try:
                LedgerService().place_hold(
                    db, account_id=cust_id, transaction_id=tx_id, amount_pesewas=2_000
                )
                db.commit()
                return "OK"
            except AppError as exc:
                db.rollback()
                return exc.code

    with ThreadPoolExecutor(max_workers=20) as pool:
        results = list(pool.map(attempt_hold, tx_ids))

    assert results.count("OK") == 5
    assert results.count("INSUFFICIENT_FUNDS") == 15

    with SessionLocal() as db:
        bal = LedgerService().get_balance(db, cust_id)
        assert bal.posted_balance_pesewas == 10_000
        assert bal.active_holds_pesewas == 10_000
        assert bal.available_balance_pesewas == 0


def test_bidirectional_concurrent_transfers_do_not_deadlock() -> None:
    sys_id, _ = _create_acct_in_own_session("SYSTEM")
    acct_a, _ = _create_acct_in_own_session("EVERYDAY")
    acct_b, _ = _create_acct_in_own_session("EVERYDAY")
    _fund(sys_id, acct_a, 50_000)
    _fund(sys_id, acct_b, 50_000)

    def xfer(src: uuid.UUID, dst: uuid.UUID) -> str:
        with SessionLocal() as db:
            LedgerService().post_journal(
                db,
                journal_type="TRANSFER",
                description="Bidirectional stress",
                lines=[
                    JournalLine(src, "DEBIT", 500, "Out"),
                    JournalLine(dst, "CREDIT", 500, "In"),
                ],
            )
            db.commit()
            return "OK"

    pairs = [(acct_a, acct_b) if i % 2 == 0 else (acct_b, acct_a) for i in range(16)]
    with ThreadPoolExecutor(max_workers=16) as pool:
        results = list(pool.map(lambda p: xfer(p[0], p[1]), pairs))

    assert results == ["OK"] * 16
    with SessionLocal() as db:
        bal_a = LedgerService().get_balance(db, acct_a)
        bal_b = LedgerService().get_balance(db, acct_b)
        assert bal_a.posted_balance_pesewas + bal_b.posted_balance_pesewas == 100_000
        assert LedgerService().get_global_net_sum(db) == 0


def test_concurrent_daily_limit_reservations_are_serialized() -> None:
    with SessionLocal() as db:
        LimitsService().ensure_default_config(db)
        db.commit()

    acct_id, _ = _create_acct_in_own_session("EVERYDAY")
    day = date(2026, 12, 20)

    def attempt_reserve() -> str:
        with SessionLocal() as db:
            try:
                LimitsService().reserve_daily_limit(
                    db, account_id=acct_id, amount_pesewas=300_000, usage_date=day
                )
                db.commit()
                return "OK"
            except AppError as exc:
                db.rollback()
                return exc.code

    with ThreadPoolExecutor(max_workers=10) as pool:
        results = list(pool.map(lambda _: attempt_reserve(), range(10)))

    assert results.count("OK") == 3
    assert results.count("DAILY_LIMIT_EXCEEDED") == 7
