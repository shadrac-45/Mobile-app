from fastapi.testclient import TestClient
from sqlalchemy import func, inspect, select
from sqlalchemy.orm import Session

from app.core.security import verify_secret
from app.db.models import (
    Account,
    Alert,
    Bank,
    BillCustomer,
    Biller,
    Credential,
    Hold,
    LedgerEntry,
    Network,
    Recipient,
    Transaction,
    User,
)
from scripts.seed import (
    ALEX_ACCOUNT_NUMBER,
    ALEX_MOBILE,
    ALEX_PENDING_HOLD_PESEWAS,
    ALEX_TARGET_AVAILABLE_PESEWAS,
    DEMO_PIN,
    seed_database,
)

REQUIRED_TABLES = {
    "users",
    "credentials",
    "devices",
    "sessions",
    "otp_challenges",
    "accounts",
    "quotes",
    "ledger_entries",
    "transactions",
    "holds",
    "idempotency_keys",
    "recipients",
    "banks",
    "billers",
    "bill_customers",
    "networks",
    "alerts",
    "dispute_reports",
    "dispute_events",
    "audit_log",
    "jobs",
    "dev_state",
}


def test_health_endpoint_connects_to_db(client: TestClient) -> None:
    response = client.get("/health")
    assert response.status_code == 200
    body = response.json()
    assert body["status"] == "ok"
    assert body["database"] == "connected"
    assert "X-Request-ID" in response.headers


def test_all_required_tables_exist(seeded_db: Session) -> None:
    inspector = inspect(seeded_db.bind)
    existing_tables = set(inspector.get_table_names())
    missing = REQUIRED_TABLES - existing_tables
    assert not missing, f"Missing schema tables: {sorted(missing)}"


def test_seed_creates_alex_mensah_with_balanced_double_entry_ledger(seeded_db: Session) -> None:
    alex = seeded_db.execute(select(User).where(User.mobile_number == ALEX_MOBILE)).scalar_one()
    assert alex.full_name == "Alex Mensah"
    assert alex.region == "Greater Accra"

    cred = seeded_db.get(Credential, alex.id)
    assert cred is not None
    assert cred.pin_hash != DEMO_PIN
    assert cred.pin_hash.startswith("$argon2id$")
    assert verify_secret(DEMO_PIN, cred.pin_hash)
    assert not verify_secret("9999", cred.pin_hash)

    acct = seeded_db.execute(
        select(Account).where(Account.account_number == ALEX_ACCOUNT_NUMBER)
    ).scalar_one()
    assert acct.account_name == "Everyday Account"
    assert acct.cached_available_pesewas == ALEX_TARGET_AVAILABLE_PESEWAS
    assert acct.cached_posted_pesewas == ALEX_TARGET_AVAILABLE_PESEWAS + ALEX_PENDING_HOLD_PESEWAS

    # Global double-entry invariant: SUM(DEBIT) == SUM(CREDIT)
    total_debits = seeded_db.execute(
        select(func.coalesce(func.sum(LedgerEntry.amount_pesewas), 0)).where(
            LedgerEntry.entry_type == "DEBIT"
        )
    ).scalar_one()
    total_credits = seeded_db.execute(
        select(func.coalesce(func.sum(LedgerEntry.amount_pesewas), 0)).where(
            LedgerEntry.entry_type == "CREDIT"
        )
    ).scalar_one()
    assert total_debits > 0
    assert total_debits == total_credits

    # Active hold matches pending Volta Power transaction
    active_holds = seeded_db.execute(
        select(Hold).where(Hold.account_id == acct.id, Hold.status == "ACTIVE")
    ).scalars().all()
    assert len(active_holds) == 1
    assert active_holds[0].amount_pesewas == ALEX_PENDING_HOLD_PESEWAS

    # Directory & seeded records
    assert seeded_db.execute(select(func.count(Bank.id))).scalar_one() == 3
    assert seeded_db.execute(select(func.count(Biller.id))).scalar_one() == 9
    assert seeded_db.execute(select(func.count(BillCustomer.id))).scalar_one() == 3
    assert seeded_db.execute(select(func.count(Network.id))).scalar_one() == 2
    assert seeded_db.execute(select(func.count(Recipient.id))).scalar_one() == 2
    assert seeded_db.execute(select(func.count(Transaction.id))).scalar_one() == 4
    assert seeded_db.execute(select(func.count(Alert.id))).scalar_one() == 2


def test_seed_is_idempotent(seeded_db: Session) -> None:
    tx_count_before = seeded_db.execute(select(func.count(Transaction.id))).scalar_one()
    ledger_count_before = seeded_db.execute(select(func.count(LedgerEntry.id))).scalar_one()

    summary = seed_database(seeded_db)
    assert summary["created_alex"] is False

    assert seeded_db.execute(select(func.count(Transaction.id))).scalar_one() == tx_count_before
    assert seeded_db.execute(select(func.count(LedgerEntry.id))).scalar_one() == ledger_count_before
