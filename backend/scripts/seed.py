"""Idempotent seed script for Nova Bank demo customer Alex Mensah and directory data.

Run with:
    python -m scripts.seed
"""

from __future__ import annotations

import uuid
from datetime import UTC, datetime, timedelta

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.core.database import SessionLocal
from app.core.security import hash_secret
from app.db.models import (
    Account,
    Alert,
    Bank,
    BillCustomer,
    Biller,
    Credential,
    DevState,
    Hold,
    LedgerEntry,
    Network,
    Recipient,
    Transaction,
    User,
)

DEMO_PIN = "1234"
ALEX_MOBILE = "0245550101"
ALEX_ACCOUNT_NUMBER = "1029384756"
ALEX_TARGET_AVAILABLE_PESEWAS = 482_750  # GH₵ 4,827.50
ALEX_PENDING_HOLD_PESEWAS = 15_200  # Volta Power Co. GH₵ 150.00 + GH₵ 2.00 fee
ALEX_OPENING_CARRYOVER_PESEWAS = 430_050  # Yields posted 497,950 - hold 15,200 = 482,750

SYSTEM_ACCOUNTS = [
    ("SYS-FUNDING", "Nova Bank Demo Funding"),
    ("SYS-CLEARING", "Nova Bank External Clearing"),
    ("SYS-FEE-REVENUE", "Nova Bank Fee Revenue"),
]

BANKS_DATA = [
    ("ATB", "Accra Trust Bank"),
    ("GCCB", "GoldCoast Commercial Bank"),
    ("SRB", "Savannah Rural Bank"),
]

BILLERS_DATA = [
    (
        "volta-power",
        "electricity",
        "Volta Power Co.",
        "Prepaid & postpaid power",
        {"ref_label": "Meter number", "chips": ["Prepaid", "Postpaid"], "auto_outcome": "success"},
    ),
    (
        "metro-grid",
        "electricity",
        "MetroGrid Power",
        "Urban electricity supply",
        {"ref_label": "Meter number", "chips": ["Prepaid", "Postpaid"], "auto_outcome": "success"},
    ),
    (
        "city-water",
        "water",
        "City Water Services",
        "Metro water utility",
        {"ref_label": "Customer reference", "chips": [], "auto_outcome": "pending"},
    ),
    (
        "accra-water",
        "water",
        "Accra Metro Water",
        "Household water billing",
        {"ref_label": "Customer reference", "chips": [], "auto_outcome": "success"},
    ),
    (
        "fibernet",
        "internet",
        "FibreNet Services",
        "High-speed home fibre",
        {
            "ref_label": "Customer reference",
            "chips": ["Home 20 Mbps", "Home 50 Mbps"],
            "auto_outcome": "failed_not_deducted",
        },
    ),
    (
        "coastal-fibre",
        "internet",
        "Coastal Fibre Broadband",
        "Unlimited residential broadband",
        {
            "ref_label": "Customer reference",
            "chips": ["Home 20 Mbps", "Home 50 Mbps"],
            "auto_outcome": "success",
        },
    ),
    (
        "gctu-tuition",
        "other",
        "GCTU Tuition Portal",
        "Semester fees & academic dues",
        {"ref_label": "Customer reference", "chips": [], "auto_outcome": "success"},
    ),
    (
        "accra-council",
        "other",
        "Accra City Council",
        "Property rates & municipal permits",
        {"ref_label": "Customer reference", "chips": [], "auto_outcome": "success"},
    ),
    (
        "novatv",
        "other",
        "NovaTV Cable",
        "Monthly digital television packages",
        {"ref_label": "Customer reference", "chips": [], "auto_outcome": "success"},
    ),
]

BILL_CUSTOMERS_DATA = [
    ("0542871934", "Ama Boateng"),
    ("0245550101", "Alex Mensah"),
    ("0207770202", "Yaw Darko"),
]

NETWORKS_DATA = [
    ("airtelnova", "AirtelNova"),
    ("goldtel", "GoldTel Mobile"),
]


def _post_balanced_journal(
    db: Session,
    *,
    entries: list[tuple[uuid.UUID, str, int, str]],
    transaction_id: uuid.UUID | None,
    created_at: datetime,
) -> None:
    debit_total = sum(amt for _, etype, amt, _ in entries if etype == "DEBIT")
    credit_total = sum(amt for _, etype, amt, _ in entries if etype == "CREDIT")
    if debit_total != credit_total or debit_total <= 0:
        raise ValueError(f"Unbalanced journal: debit={debit_total}, credit={credit_total}")

    journal_id = uuid.uuid4()
    for account_id, entry_type, amount_pesewas, description in entries:
        db.add(
            LedgerEntry(
                journal_id=journal_id,
                transaction_id=transaction_id,
                account_id=account_id,
                entry_type=entry_type,
                amount_pesewas=amount_pesewas,
                description=description,
                created_at=created_at,
            )
        )


def _sync_account_cached_balances(db: Session, account: Account) -> tuple[int, int]:
    credits = db.execute(
        select(func.coalesce(func.sum(LedgerEntry.amount_pesewas), 0)).where(
            LedgerEntry.account_id == account.id, LedgerEntry.entry_type == "CREDIT"
        )
    ).scalar_one()
    debits = db.execute(
        select(func.coalesce(func.sum(LedgerEntry.amount_pesewas), 0)).where(
            LedgerEntry.account_id == account.id, LedgerEntry.entry_type == "DEBIT"
        )
    ).scalar_one()
    active_holds = db.execute(
        select(func.coalesce(func.sum(Hold.amount_pesewas), 0)).where(
            Hold.account_id == account.id, Hold.status == "ACTIVE"
        )
    ).scalar_one()

    posted = int(credits) - int(debits)
    available = posted - int(active_holds)
    account.cached_posted_pesewas = posted
    account.cached_available_pesewas = available
    return posted, available


def seed_database(db: Session) -> dict[str, object]:
    """Seed system accounts, directory tables, and demo user Alex Mensah idempotently."""
    now = datetime.now(UTC)

    # 1. System accounts
    sys_accounts: dict[str, Account] = {}
    for acct_num, acct_name in SYSTEM_ACCOUNTS:
        acct = db.execute(
            select(Account).where(Account.account_number == acct_num)
        ).scalar_one_or_none()
        if acct is None:
            acct = Account(
                user_id=None,
                account_number=acct_num,
                account_name=acct_name,
                account_type="SYSTEM",
                currency="GHS",
            )
            db.add(acct)
            db.flush()
        sys_accounts[acct_num] = acct

    # 2. Banks
    banks_by_code: dict[str, Bank] = {}
    for code, name in BANKS_DATA:
        bank = db.execute(select(Bank).where(Bank.code == code)).scalar_one_or_none()
        if bank is None:
            bank = Bank(code=code, name=name)
            db.add(bank)
            db.flush()
        banks_by_code[code] = bank

    # 3. Billers
    for code, category, name, desc, options in BILLERS_DATA:
        biller = db.execute(select(Biller).where(Biller.code == code)).scalar_one_or_none()
        if biller is None:
            db.add(
                Biller(
                    code=code,
                    category=category,
                    name=name,
                    description=desc,
                    options=options,
                )
            )
    db.flush()

    # 4. Global bill customer lookup records
    for customer_ref, customer_name in BILL_CUSTOMERS_DATA:
        existing_bc = db.execute(
            select(BillCustomer).where(
                BillCustomer.biller_id.is_(None),
                BillCustomer.customer_ref == customer_ref,
            )
        ).scalar_one_or_none()
        if existing_bc is None:
            db.add(
                BillCustomer(
                    biller_id=None,
                    customer_ref=customer_ref,
                    customer_name=customer_name,
                )
            )

    # 5. Telecom networks
    for code, name in NETWORKS_DATA:
        net = db.execute(select(Network).where(Network.code == code)).scalar_one_or_none()
        if net is None:
            db.add(Network(code=code, name=name))

    # 6. Dev simulator default state
    dev_scenario = db.get(DevState, "simulator_scenario")
    if dev_scenario is None:
        db.add(DevState(key="simulator_scenario", value="auto"))

    # 7. Demo user Alex Mensah (idempotent by mobile_number)
    alex = db.execute(select(User).where(User.mobile_number == ALEX_MOBILE)).scalar_one_or_none()
    created_alex = False
    if alex is None:
        created_alex = True
        alex = User(
            full_name="Alex Mensah",
            mobile_number=ALEX_MOBILE,
            email="alex.mensah@novabank.demo",
            region="Greater Accra",
            consent_accepted=True,
            preferences={
                "theme": "light",
                "text_scale": "1",
                "reduce_transparency": False,
                "reduce_motion": False,
                "hide_balance_on_signin": False,
                "alerts_enabled": True,
            },
            created_at=now - timedelta(days=30),
        )
        db.add(alex)
        db.flush()

        db.add(
            Credential(
                user_id=alex.id,
                pin_hash=hash_secret(DEMO_PIN),
                failed_attempts=0,
                locked_until=None,
                pin_updated_at=now - timedelta(days=30),
            )
        )

        everyday = Account(
            user_id=alex.id,
            account_number=ALEX_ACCOUNT_NUMBER,
            account_name="Everyday Account",
            account_type="EVERYDAY",
            currency="GHS",
            created_at=now - timedelta(days=30),
        )
        db.add(everyday)
        db.flush()

        # Saved recipients
        db.add_all(
            [
                Recipient(
                    user_id=alex.id,
                    bank_id=banks_by_code["ATB"].id,
                    account_number="1000200030",
                    recipient_name="Kofi Boateng",
                ),
                Recipient(
                    user_id=alex.id,
                    bank_id=banks_by_code["GCCB"].id,
                    account_number="2000300040",
                    recipient_name="Ama Serwaa",
                ),
            ]
        )

        # Opening carry-over balance journal (Available Balance = GH₵ 4,827.50)
        _post_balanced_journal(
            db,
            entries=[
                (
                    sys_accounts["SYS-FUNDING"].id,
                    "DEBIT",
                    ALEX_OPENING_CARRYOVER_PESEWAS,
                    "Demo opening balance funding",
                ),
                (
                    everyday.id,
                    "CREDIT",
                    ALEX_OPENING_CARRYOVER_PESEWAS,
                    "Opening carried-forward balance",
                ),
            ],
            transaction_id=None,
            created_at=now - timedelta(days=10),
        )

        # Seeded Transaction 4 (oldest): Kofi Boateng transfer out — GH₵ 200.00 + GH₵ 1.00 fee
        tx_kofi = Transaction(
            reference="NB-TXN-87905",
            user_id=alex.id,
            account_id=everyday.id,
            kind="transfer",
            type_label="Transfer",
            direction="out",
            counterparty_name="Kofi Boateng",
            status="SUCCESSFUL",
            money_deducted=True,
            reversal_status="NONE",
            amount_pesewas=20_000,
            fee_pesewas=100,
            total_pesewas=20_100,
            extra_data={
                "bank": "Accra Trust Bank",
                "account_number": "1000200030",
                "account_masked": "•••• 0030",
                "note": "Shared groceries",
            },
            created_at=now - timedelta(days=4),
            updated_at=now - timedelta(days=4),
        )
        db.add(tx_kofi)
        db.flush()
        _post_balanced_journal(
            db,
            entries=[
                (everyday.id, "DEBIT", 20_100, "Transfer to Kofi Boateng (incl. fee)"),
                (sys_accounts["SYS-CLEARING"].id, "CREDIT", 20_000, "Clearing: Kofi Boateng"),
                (sys_accounts["SYS-FEE-REVENUE"].id, "CREDIT", 100, "Transfer fee"),
            ],
            transaction_id=tx_kofi.id,
            created_at=tx_kofi.created_at,
        )

        # Seeded Transaction 3: Volta Power Co. electricity bill (PENDING + HOLD)
        tx_volta = Transaction(
            reference="NB-TXN-88241",
            user_id=alex.id,
            account_id=everyday.id,
            kind="payment",
            type_label="Electricity bill",
            direction="out",
            counterparty_name="Volta Power Co.",
            status="PENDING",
            money_deducted=False,
            reversal_status="NONE",
            amount_pesewas=15_000,
            fee_pesewas=200,
            total_pesewas=ALEX_PENDING_HOLD_PESEWAS,
            extra_data={
                "category_name": "Electricity",
                "account_type_or_plan": "Prepaid",
                "customer_ref_label": "Meter number",
                "customer_ref_masked": "•••• 1934",
                "customer_name": "Ama Boateng",
            },
            created_at=now - timedelta(days=1, hours=2),
            updated_at=now - timedelta(days=1, hours=2),
        )
        db.add(tx_volta)
        db.flush()
        db.add(
            Hold(
                account_id=everyday.id,
                transaction_id=tx_volta.id,
                amount_pesewas=ALEX_PENDING_HOLD_PESEWAS,
                status="ACTIVE",
                created_at=tx_volta.created_at,
            )
        )

        # Seeded Transaction 2: Meridian Payroll received — GH₵ 1,200.00
        tx_payroll = Transaction(
            reference="NB-TXN-88390",
            user_id=alex.id,
            account_id=everyday.id,
            kind="received",
            type_label="Received",
            direction="in",
            counterparty_name="Meridian Payroll",
            status="SUCCESSFUL",
            money_deducted=False,
            reversal_status="NONE",
            amount_pesewas=120_000,
            fee_pesewas=0,
            total_pesewas=120_000,
            extra_data={},
            created_at=now - timedelta(hours=3),
            updated_at=now - timedelta(hours=3),
        )
        db.add(tx_payroll)
        db.flush()
        _post_balanced_journal(
            db,
            entries=[
                (sys_accounts["SYS-FUNDING"].id, "DEBIT", 120_000, "Payroll funding"),
                (everyday.id, "CREDIT", 120_000, "Meridian Payroll deposit"),
            ],
            transaction_id=tx_payroll.id,
            created_at=tx_payroll.created_at,
        )

        # Seeded Transaction 1 (newest): QuickMart Online unfamiliar debit — GH₵ 320.00
        tx_quickmart = Transaction(
            reference="NB-TXN-88412",
            user_id=alex.id,
            account_id=everyday.id,
            kind="payment",
            type_label="Online payment",
            direction="out",
            counterparty_name="QuickMart Online",
            status="SUCCESSFUL",
            money_deducted=True,
            reversal_status="NONE",
            amount_pesewas=32_000,
            fee_pesewas=0,
            total_pesewas=32_000,
            extra_data={"is_unfamiliar": True},
            created_at=now - timedelta(hours=1),
            updated_at=now - timedelta(hours=1),
        )
        db.add(tx_quickmart)
        db.flush()
        _post_balanced_journal(
            db,
            entries=[
                (everyday.id, "DEBIT", 32_000, "QuickMart Online debit"),
                (sys_accounts["SYS-CLEARING"].id, "CREDIT", 32_000, "Clearing: QuickMart Online"),
            ],
            transaction_id=tx_quickmart.id,
            created_at=tx_quickmart.created_at,
        )

        # Sync cached balances from ledger + active holds
        db.flush()
        posted, available = _sync_account_cached_balances(db, everyday)
        if available != ALEX_TARGET_AVAILABLE_PESEWAS:
            raise RuntimeError(
                f"Expected Alex available={ALEX_TARGET_AVAILABLE_PESEWAS}, got {available}"
            )
        for sys_acct in sys_accounts.values():
            _sync_account_cached_balances(db, sys_acct)

        # Seeded Alerts
        db.add_all(
            [
                Alert(
                    user_id=alex.id,
                    transaction_id=tx_quickmart.id,
                    kind="unfamiliar",
                    title="Unfamiliar debit of GH₵ 320.00",
                    subtitle="QuickMart Online · Today, 09:15",
                    unread=True,
                    resolved=False,
                    created_at=tx_quickmart.created_at,
                ),
                Alert(
                    user_id=alex.id,
                    transaction_id=tx_volta.id,
                    kind="pending",
                    title="Volta Power Co. is pending",
                    subtitle="Do not repeat it. Tap to track.",
                    unread=True,
                    resolved=False,
                    created_at=tx_volta.created_at,
                ),
            ]
        )
    else:
        everyday = db.execute(
            select(Account).where(Account.account_number == ALEX_ACCOUNT_NUMBER)
        ).scalar_one()
        posted, available = everyday.cached_posted_pesewas, everyday.cached_available_pesewas

    db.commit()
    return {
        "created_alex": created_alex,
        "alex_posted_pesewas": posted,
        "alex_available_pesewas": available,
    }


def main() -> None:
    db = SessionLocal()
    try:
        summary = seed_database(db)
        print(f"Nova Bank seed complete: {summary}")
    finally:
        db.close()


if __name__ == "__main__":
    main()
