"""Hypothesis property-based tests for ledger invariants against live PostgreSQL."""

from __future__ import annotations

import uuid
from datetime import UTC, datetime

from hypothesis import given, settings
from hypothesis import strategies as st

from app.core.database import SessionLocal
from app.core.errors import AppError
from app.modules.accounts.service import AccountService
from app.modules.customers.models import User
from app.modules.ledger.schemas import JournalLine
from app.modules.ledger.service import LedgerService
from app.modules.payments.models import Transaction

OP_STRATEGY = st.lists(
    st.tuples(
        st.sampled_from(
            ["credit", "debit", "place_hold", "capture_hold", "release_hold", "reverse"]
        ),
        st.integers(min_value=0, max_value=1),
        st.integers(min_value=100, max_value=25_000),
    ),
    min_size=5,
    max_size=20,
)


@given(ops=OP_STRATEGY)
@settings(max_examples=20, deadline=None)
def test_random_ledger_sequences_preserve_zero_sum_and_non_negative_customers(
    ops: list[tuple[str, int, int]],
) -> None:
    ledger = LedgerService()
    accounts = AccountService()

    with SessionLocal() as db:
        sys_acct = accounts.create_account(
            db,
            user_id=None,
            account_number=f"HYP-SYS-{uuid.uuid4().hex[:12]}",
            account_name="Hypothesis System",
            account_type="SYSTEM",
        )
        cust_ids: list[uuid.UUID] = []
        user_ids: list[uuid.UUID] = []
        for idx in range(2):
            u = User(
                full_name=f"Hyp User {idx}",
                mobile_number=f"05{uuid.uuid4().int % 100_000_000:08d}",
                email=f"hyp-{uuid.uuid4().hex[:8]}@emberbank.demo",
                region="Greater Accra",
                consent_accepted=True,
                consent_accepted_at=datetime.now(UTC),
            )
            db.add(u)
            db.flush()
            a = accounts.create_account(
                db,
                user_id=u.id,
                account_number=f"HYP-C-{uuid.uuid4().hex[:12]}",
                account_name=f"Hyp Everyday {idx}",
                account_type="EVERYDAY",
            )
            cust_ids.append(a.id)
            user_ids.append(u.id)
        db.commit()

        active_holds: list[tuple[uuid.UUID, int]] = []
        reversible_debits: list[uuid.UUID] = []

        for op, idx, amount in ops:
            cid = cust_ids[idx]
            uid = user_ids[idx]
            if op == "credit":
                ledger.post_journal(
                    db,
                    journal_type="DEPOSIT",
                    description="Hypothesis credit",
                    lines=[
                        JournalLine(sys_acct.id, "DEBIT", amount, "Funding out"),
                        JournalLine(cid, "CREDIT", amount, "Deposit in"),
                    ],
                )
                db.commit()
            elif op == "debit":
                try:
                    j = ledger.post_journal(
                        db,
                        journal_type="TRANSFER",
                        description="Hypothesis debit",
                        lines=[
                            JournalLine(cid, "DEBIT", amount, "Debit out"),
                            JournalLine(sys_acct.id, "CREDIT", amount, "Clearing in"),
                        ],
                    )
                    db.commit()
                    reversible_debits.append(j.id)
                except AppError:
                    db.rollback()
            elif op == "place_hold":
                tx = Transaction(
                    reference=f"NB-P-{uuid.uuid4().hex[:12]}",
                    user_id=uid,
                    account_id=cid,
                    kind="payment",
                    type_label="Bill",
                    direction="out",
                    counterparty_name="Hyp Biller",
                    internal_status="PROCESSING",
                    reversal_status="NONE",
                    money_deducted=False,
                    amount_pesewas=amount,
                    fee_pesewas=0,
                    total_pesewas=amount,
                    currency="GHS",
                )
                db.add(tx)
                db.flush()
                try:
                    ledger.place_hold(
                        db, account_id=cid, transaction_id=tx.id, amount_pesewas=amount
                    )
                    db.commit()
                    active_holds.append((tx.id, amount))
                except AppError:
                    db.rollback()
            elif op == "capture_hold" and active_holds:
                tx_id, held_amt = active_holds.pop(0)
                ledger.capture_hold_and_post(
                    db,
                    transaction_id=tx_id,
                    journal_type="PAYMENT",
                    description="Hypothesis capture",
                    credit_legs=[JournalLine(sys_acct.id, "CREDIT", held_amt, "Capture")],
                )
                db.commit()
            elif op == "release_hold" and active_holds:
                tx_id, _ = active_holds.pop(0)
                ledger.release_hold(db, transaction_id=tx_id)
                db.commit()
            elif op == "reverse" and reversible_debits:
                orig_id = reversible_debits.pop(0)
                ledger.post_reversal_journal(
                    db, original_journal_id=orig_id, description="Hypothesis reversal"
                )
                db.commit()

        # Core invariants after the entire randomized sequence
        assert ledger.get_global_net_sum(db) == 0
        for cid in cust_ids:
            bal = ledger.get_balance(db, cid)
            snap = accounts.get_account(db, cid)
            assert snap is not None
            assert bal.posted_balance_pesewas >= 0
            assert bal.active_holds_pesewas >= 0
            assert bal.available_balance_pesewas == (
                bal.posted_balance_pesewas - bal.active_holds_pesewas
            )
            assert bal.available_balance_pesewas >= 0
            assert snap.cached_posted_pesewas == bal.posted_balance_pesewas
            assert snap.cached_available_pesewas == bal.available_balance_pesewas
