"""One-command demo reset: clears all data tables and re-seeds the demo baseline.

Run with:
    python -m scripts.reset_demo
"""

from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.database import SessionLocal
from scripts.seed import seed_database

TABLES_TO_TRUNCATE = [
    "dev_state",
    "jobs",
    "audit_log",
    "dispute_events",
    "dispute_reports",
    "alerts",
    "idempotency_keys",
    "holds",
    "ledger_entries",
    "transactions",
    "quotes",
    "recipients",
    "bill_customers",
    "billers",
    "networks",
    "banks",
    "accounts",
    "otp_challenges",
    "sessions",
    "devices",
    "credentials",
    "users",
]


def reset_demo_database(db: Session) -> dict[str, object]:
    table_list = ", ".join(TABLES_TO_TRUNCATE)
    db.execute(text(f"TRUNCATE TABLE {table_list} RESTART IDENTITY CASCADE"))
    db.commit()
    return seed_database(db)


def main() -> None:
    db = SessionLocal()
    try:
        summary = reset_demo_database(db)
        print(f"Nova Bank demo reset complete: {summary}")
    finally:
        db.close()


if __name__ == "__main__":
    main()
