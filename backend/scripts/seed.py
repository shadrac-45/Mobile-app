"""Idempotent demo seed script routed strictly through LedgerService.

Run with:
    python -m scripts.seed
"""

from __future__ import annotations

from datetime import UTC, datetime, timedelta

from argon2 import PasswordHasher, Type
from sqlalchemy import select
from sqlalchemy.orm import Session

import app.db.registry  # noqa: F401 — ensure SQLAlchemy metadata is registered
from app.core.config import Settings, get_settings
from app.core.database import SessionLocal
from app.modules.accounts.service import AccountService
from app.modules.backoffice.models import StaffUser
from app.modules.billing.models import BillCustomer, Biller, Network
from app.modules.customers.models import User
from app.modules.identity.models import Credential
from app.modules.ledger.schemas import JournalLine
from app.modules.ledger.service import LedgerService
from app.modules.limits.service import LimitsService
from app.modules.notifications.models import Alert
from app.modules.payments.models import Transaction
from app.modules.providers.models import DevState
from app.modules.recipients.models import Bank, ExternalDirectoryAccount, Recipient

DEMO_PIN = "1234"
DEMO_STAFF_PASSWORD = "StaffDemo!2026"  # noqa: S105
STAFF_USERS_DATA = [
    ("support@emberbank.demo", "Ama Support", "support"),
    ("ops@emberbank.demo", "Kojo Operations", "operations"),
    ("supervisor@emberbank.demo", "Esi Supervisor", "supervisor"),
]
ALEX_MOBILE = "0245550101"
ALEX_ACCOUNT_NUMBER = "1029384756"
ALEX_TARGET_AVAILABLE_PESEWAS = 482_750  # GH₵ 4,827.50
ALEX_PENDING_HOLD_PESEWAS = 15_200  # Volta Power Co. GH₵ 150.00 + GH₵ 2.00 fee
ALEX_OPENING_CARRYOVER_PESEWAS = 430_050  # Posted 497,950 - hold 15,200 = 482,750

SYSTEM_ACCOUNTS = [
    ("SYS-FUNDING", "Ember Bank Demo Funding"),
    ("SYS-EXTERNAL-SETTLEMENT", "Ember Bank External Settlement"),
    ("SYS-BILLER-SETTLEMENT", "Ember Bank Biller Settlement"),
    ("SYS-TELECOM-SETTLEMENT", "Ember Bank Telecom Settlement"),
    ("SYS-FEE-REVENUE", "Ember Bank Fee Revenue"),
    ("SYS-SUSPENSE", "Ember Bank Suspense"),
]

# NB-UI-1.0 §2.2: 23 Bank of Ghana licensed banks, alphabetical by display name.
# Tuple format: (code, display_name, official_name, search_terms)
BANKS_DATA: list[tuple[str, str, str, str]] = [
    ("ABSA", "Absa Bank Ghana", "Absa Bank Ghana LTD", "absa"),
    ("ACCESS", "Access Bank Ghana", "Access Bank (Ghana) Plc", "access"),
    ("ADB", "Agricultural Development Bank", "Agricultural Development Bank Plc", "adb, agric"),
    ("BOA", "Bank of Africa Ghana", "Bank of Africa Ghana Limited", "boa"),
    ("CAL", "CalBank", "CalBank PLC", "cal"),
    ("CBG", "Consolidated Bank Ghana", "Consolidated Bank Ghana Limited", "cbg"),
    ("ECO", "Ecobank Ghana", "Ecobank Ghana Plc", "eco"),
    ("FID", "Fidelity Bank Ghana", "Fidelity Bank (Ghana) LTD", "fidelity"),
    ("FAB", "First Atlantic Bank", "First Atlantic Bank PLC", "fab"),
    ("FBN", "First Bank Ghana", "First Bank (Ghana) LTD", "fbn, firstbank"),
    ("FNB", "First National Bank Ghana", "First National Bank (Ghana) Limited", "fnb"),
    ("GCB", "GCB Bank", "GCB Bank Plc", "gcb"),
    ("GTB", "Guaranty Trust Bank Ghana", "Guaranty Trust Bank (Ghana) LTD", "gtb, gtbank"),
    ("NIB", "National Investment Bank", "National Investment Bank PLC", "nib"),
    ("OMNI", "OmniBSIC Bank Ghana", "OmniBSIC Bank Ghana LTD", "omni, bsic"),
    ("PRU", "Prudential Bank", "Prudential Bank Limited", "pru"),
    ("REP", "Republic Bank Ghana", "Republic Bank (Ghana) PLC", "republic"),
    ("SG", "Societe Generale Ghana", "Societe General Ghana Plc", "sg, socgen"),
    ("SBG", "Stanbic Bank Ghana", "Stanbic Bank Ghana Limited", "stanbic"),
    ("SCB", "Standard Chartered Bank Ghana", "Standard Chartered Bank Ghana Plc", "scb, stanchart"),
    ("UBA", "United Bank for Africa", "United Bank for Africa (Ghana) Limited", "uba"),
    ("UMB", "Universal Merchant Bank", "Universal Merchant Bank Ghana LTD", "umb"),
    ("ZENITH", "Zenith Bank Ghana", "Zenith Bank (Ghana) Limited", "zenith"),
]

# NB-UI-1.0 §2.3: Six mock recipient accounts (found only when bank + number match).
EXTERNAL_DIRECTORY_DATA: list[tuple[str, str, str]] = [
    ("GCB", "1000200030", "Kofi Boateng"),
    ("ECO", "2000300040", "Ama Serwaa"),
    ("FID", "3000400050", "Kwame Mensah"),
    ("SBG", "4000500060", "Akosua Frimpong"),
    ("ABSA", "5000600070", "Yaw Owusu"),
    ("CAL", "6000700080", "Efua Quansah"),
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
        "embertv",
        "other",
        "EmberTV Cable",
        "Monthly digital television packages",
        {"ref_label": "Customer reference", "chips": [], "auto_outcome": "success"},
    ),
]

BILL_CUSTOMERS_DATA = [
    ("0542871934", "Ama Boateng"),
    ("0245550101", "Alex Mensah"),
    ("0207770202", "Yaw Darko"),
]

# NB-UI-1.0 §3: Three airtime networks in exact order (text only, single source of truth).
# Tuple format: (code, name, helper_text, sort_order)
NETWORKS_DATA: list[tuple[str, str, str | None, int]] = [
    ("MTN", "MTN", None, 1),
    ("TELECEL", "Telecel", None, 2),
    ("AT", "AT", "Formerly AirtelTigo", 3),
]

_pin_hasher = PasswordHasher(
    time_cost=2,
    memory_cost=19456,
    parallelism=1,
    hash_len=32,
    salt_len=16,
    type=Type.ID,
)


def _hash_pin_with_pepper(pin: str, pepper: str) -> str:
    return str(_pin_hasher.hash(f"{pin}{pepper}"))


def seed_database(db: Session, settings: Settings | None = None) -> dict[str, object]:
    """Seed reference data and Alex Mensah idempotently via LedgerService."""
    cfg = settings or get_settings()
    if cfg.app_env.strip().lower() == "production":
        raise RuntimeError("Demo seeding is forbidden when APP_ENV=production.")

    accounts = AccountService()
    ledger = LedgerService(account_service=accounts)
    limits = LimitsService()
    now = datetime.now(UTC)

    # 1. Default fee & limit configuration v1
    limits.ensure_default_config(db)

    # 2. System accounts (fees, billers, external settlement, telecom, funding, suspense)
    sys_accounts = {}
    for acct_num, acct_name in SYSTEM_ACCOUNTS:
        existing_acct = accounts.get_by_account_number(db, acct_num)
        if existing_acct is None:
            existing_acct = accounts.create_account(
                db,
                user_id=None,
                account_number=acct_num,
                account_name=acct_name,
                account_type="SYSTEM",
            )
        sys_accounts[acct_num] = existing_acct

    # 3. Banks & external account directory (idempotent upsert)
    banks_by_code: dict[str, Bank] = {}
    for code, name, official_name, search_terms in BANKS_DATA:
        bank = db.execute(select(Bank).where(Bank.code == code)).scalar_one_or_none()
        if bank is None:
            bank = Bank(
                code=code,
                name=name,
                official_name=official_name,
                search_terms=search_terms,
            )
            db.add(bank)
            db.flush()
        else:
            bank.name = name
            bank.official_name = official_name
            bank.search_terms = search_terms
        banks_by_code[code] = bank

    for bank_code, acct_num, acct_name in EXTERNAL_DIRECTORY_DATA:
        bank_id = banks_by_code[bank_code].id
        existing_dir = db.execute(
            select(ExternalDirectoryAccount).where(
                ExternalDirectoryAccount.bank_id == bank_id,
                ExternalDirectoryAccount.account_number == acct_num,
            )
        ).scalar_one_or_none()
        if existing_dir is None:
            db.add(
                ExternalDirectoryAccount(
                    bank_id=bank_id,
                    account_number=acct_num,
                    account_name=acct_name,
                )
            )

    # 4. Billers, bill customers, telecom networks, simulator scenario state
    for code, category, name, desc, options in BILLERS_DATA:
        biller = db.execute(select(Biller).where(Biller.code == code)).scalar_one_or_none()
        if biller is None:
            db.add(
                Biller(code=code, category=category, name=name, description=desc, options=options)
            )
    db.flush()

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
                    biller_id=None, customer_ref=customer_ref, customer_name=customer_name
                )
            )

    for code, name, helper_text, sort_order in NETWORKS_DATA:
        net = db.execute(select(Network).where(Network.code == code)).scalar_one_or_none()
        if net is None:
            db.add(
                Network(
                    code=code,
                    name=name,
                    helper_text=helper_text,
                    sort_order=sort_order,
                )
            )
        else:
            net.name = name
            net.helper_text = helper_text
            net.sort_order = sort_order

    if db.get(DevState, "simulator_scenario") is None:
        db.add(DevState(key="simulator_scenario", value="auto"))

    # 4b. Demo staff users for back office RBAC (support, operations, supervisor)
    for email, full_name, role in STAFF_USERS_DATA:
        existing_staff = db.execute(
            select(StaffUser).where(StaffUser.email == email)
        ).scalar_one_or_none()
        if existing_staff is None:
            db.add(
                StaffUser(
                    email=email,
                    full_name=full_name,
                    role=role,
                    password_hash=_hash_pin_with_pepper(DEMO_STAFF_PASSWORD, cfg.pin_pepper),
                    is_active=True,
                )
            )

    # 5. Demo customer Alex Mensah (seeded strictly via LedgerService)
    alex = db.execute(select(User).where(User.mobile_number == ALEX_MOBILE)).scalar_one_or_none()
    created_alex = False
    if alex is None:
        created_alex = True
        alex = User(
            full_name="Alex Mensah",
            mobile_number=ALEX_MOBILE,
            email="alex.mensah@emberbank.demo",
            region="Greater Accra",
            consent_accepted=True,
            consent_accepted_at=now - timedelta(days=30),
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
                pin_hash=_hash_pin_with_pepper(DEMO_PIN, cfg.pin_pepper),
                failed_attempts=0,
                locked_until=None,
                pin_updated_at=now - timedelta(days=30),
            )
        )

        everyday = accounts.create_account(
            db,
            user_id=alex.id,
            account_number=ALEX_ACCOUNT_NUMBER,
            account_name="Everyday Account",
            account_type="EVERYDAY",
        )

        db.add_all(
            [
                Recipient(
                    user_id=alex.id,
                    bank_id=banks_by_code["GCB"].id,
                    account_number="1000200030",
                    recipient_name="Kofi Boateng",
                ),
                Recipient(
                    user_id=alex.id,
                    bank_id=banks_by_code["ECO"].id,
                    account_number="2000300040",
                    recipient_name="Ama Serwaa",
                ),
            ]
        )

        # Opening carry-over balance journal via LedgerService
        ledger.post_journal(
            db,
            journal_type="OPENING_BALANCE",
            description="Demo opening balance funding",
            idempotency_ref="seed:alex:opening-balance",
            lines=[
                JournalLine(
                    account_id=sys_accounts["SYS-FUNDING"].id,
                    entry_type="DEBIT",
                    amount_pesewas=ALEX_OPENING_CARRYOVER_PESEWAS,
                    description="Demo opening balance funding",
                ),
                JournalLine(
                    account_id=everyday.id,
                    entry_type="CREDIT",
                    amount_pesewas=ALEX_OPENING_CARRYOVER_PESEWAS,
                    description="Opening carried-forward balance",
                ),
            ],
        )

        # Seeded Transaction 4: Kofi Boateng transfer out (GH₵ 200.00 + GH₵ 1.00 fee)
        tx_kofi = Transaction(
            reference="NB-TXN-87905",
            user_id=alex.id,
            account_id=everyday.id,
            kind="transfer",
            type_label="Transfer",
            direction="out",
            counterparty_name="Kofi Boateng",
            internal_status="SUCCESSFUL",
            money_deducted=True,
            reversal_status="NONE",
            amount_pesewas=20_000,
            fee_pesewas=100,
            total_pesewas=20_100,
            extra_data={
                "bank": "GCB Bank",
                "account_number": "1000200030",
                "account_masked": "•••• 0030",
                "note": "Shared groceries",
            },
            created_at=now - timedelta(days=4),
            updated_at=now - timedelta(days=4),
        )
        db.add(tx_kofi)
        db.flush()
        ledger.post_journal(
            db,
            journal_type="TRANSFER",
            description="Transfer to Kofi Boateng",
            transaction_id=tx_kofi.id,
            idempotency_ref="seed:alex:tx:NB-TXN-87905",
            lines=[
                JournalLine(
                    account_id=everyday.id,
                    entry_type="DEBIT",
                    amount_pesewas=20_100,
                    description="Transfer to Kofi Boateng (incl. fee)",
                ),
                JournalLine(
                    account_id=sys_accounts["SYS-EXTERNAL-SETTLEMENT"].id,
                    entry_type="CREDIT",
                    amount_pesewas=20_000,
                    description="External settlement: Kofi Boateng",
                ),
                JournalLine(
                    account_id=sys_accounts["SYS-FEE-REVENUE"].id,
                    entry_type="CREDIT",
                    amount_pesewas=100,
                    description="Transfer fee",
                ),
            ],
        )

        # Seeded Transaction 3: Volta Power Co. (PENDING + active HOLD via LedgerService)
        tx_volta = Transaction(
            reference="NB-TXN-88241",
            user_id=alex.id,
            account_id=everyday.id,
            kind="payment",
            type_label="Electricity bill",
            direction="out",
            counterparty_name="Volta Power Co.",
            internal_status="PROCESSING",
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
        ledger.place_hold(
            db,
            account_id=everyday.id,
            transaction_id=tx_volta.id,
            amount_pesewas=ALEX_PENDING_HOLD_PESEWAS,
        )

        # Seeded Transaction 2: Meridian Payroll deposit (GH₵ 1,200.00)
        tx_payroll = Transaction(
            reference="NB-TXN-88390",
            user_id=alex.id,
            account_id=everyday.id,
            kind="received",
            type_label="Received",
            direction="in",
            counterparty_name="Meridian Payroll",
            internal_status="SUCCESSFUL",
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
        ledger.post_journal(
            db,
            journal_type="DEPOSIT",
            description="Meridian Payroll deposit",
            transaction_id=tx_payroll.id,
            idempotency_ref="seed:alex:tx:NB-TXN-88390",
            lines=[
                JournalLine(
                    account_id=sys_accounts["SYS-FUNDING"].id,
                    entry_type="DEBIT",
                    amount_pesewas=120_000,
                    description="Payroll funding",
                ),
                JournalLine(
                    account_id=everyday.id,
                    entry_type="CREDIT",
                    amount_pesewas=120_000,
                    description="Meridian Payroll deposit",
                ),
            ],
        )

        # Seeded Transaction 1: QuickMart Online unfamiliar debit (GH₵ 320.00)
        tx_quickmart = Transaction(
            reference="NB-TXN-88412",
            user_id=alex.id,
            account_id=everyday.id,
            kind="payment",
            type_label="Online payment",
            direction="out",
            counterparty_name="QuickMart Online",
            internal_status="SUCCESSFUL",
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
        ledger.post_journal(
            db,
            journal_type="PAYMENT",
            description="QuickMart Online debit",
            transaction_id=tx_quickmart.id,
            idempotency_ref="seed:alex:tx:NB-TXN-88412",
            lines=[
                JournalLine(
                    account_id=everyday.id,
                    entry_type="DEBIT",
                    amount_pesewas=32_000,
                    description="QuickMart Online debit",
                ),
                JournalLine(
                    account_id=sys_accounts["SYS-BILLER-SETTLEMENT"].id,
                    entry_type="CREDIT",
                    amount_pesewas=32_000,
                    description="Biller settlement: QuickMart Online",
                ),
            ],
        )

        # Alerts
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

        bal = ledger.get_balance(db, everyday.id)
        if bal.available_balance_pesewas != ALEX_TARGET_AVAILABLE_PESEWAS:
            raise RuntimeError(
                f"Expected Alex available={ALEX_TARGET_AVAILABLE_PESEWAS}, "
                f"got {bal.available_balance_pesewas}"
            )
        if ledger.get_global_net_sum(db) != 0:
            raise RuntimeError("Global ledger net sum is non-zero after seeding.")
        posted, available = bal.posted_balance_pesewas, bal.available_balance_pesewas
    else:
        acct_snap = accounts.get_by_account_number(db, ALEX_ACCOUNT_NUMBER)
        if acct_snap is None:
            raise RuntimeError("Alex user exists without Everyday Account.")
        bal = ledger.get_balance(db, acct_snap.id)
        posted, available = bal.posted_balance_pesewas, bal.available_balance_pesewas

    db.commit()
    return {
        "created_alex": created_alex,
        "alex_posted_pesewas": posted,
        "alex_available_pesewas": available,
        "global_net_sum": ledger.get_global_net_sum(db),
    }


def main() -> None:
    db = SessionLocal()
    try:
        summary = seed_database(db)
        print(f"Ember Bank seed complete: {summary}")
    finally:
        db.close()


if __name__ == "__main__":
    main()
