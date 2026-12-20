"""Provision 50 synthetic users with demo funding for Locust load testing.

Refuses to run when APP_ENV=production.
Usage:
    python -m loadtests.prepare_loadtest /tmp/loadtest_users.json
"""

from __future__ import annotations

import json
import sys
import uuid
from datetime import UTC, datetime, timedelta
from pathlib import Path

from sqlalchemy import select

import app.db.registry  # noqa: F401
from app.core.config import get_settings
from app.core.database import SessionLocal
from app.modules.accounts.service import AccountService
from app.modules.billing.models import Biller, Network
from app.modules.customers.models import User
from app.modules.identity.crypto import (
    create_access_token,
    generate_refresh_token,
    hash_pin,
    hash_refresh_token,
)
from app.modules.identity.models import Credential, Device, SessionRecord
from app.modules.ledger.schemas import JournalLine
from app.modules.ledger.service import LedgerService
from app.modules.recipients.models import Bank

LOADTEST_PIN = "7391"
LOADTEST_USER_COUNT = 50
LOADTEST_FUNDING_PESEWAS = 5_000_000  # GH₵ 50,000.00 each


def prepare_users(output_path: Path, count: int = LOADTEST_USER_COUNT) -> None:
    cfg = get_settings()
    if cfg.app_env.strip().lower() == "production":
        raise RuntimeError("Load test preparation is forbidden when APP_ENV=production.")

    accounts = AccountService()
    ledger = LedgerService(account_service=accounts)
    now = datetime.now(UTC)
    pin_hash = hash_pin(LOADTEST_PIN, cfg.pin_pepper)
    users_out: list[dict[str, str]] = []

    with SessionLocal() as db:
        funding = accounts.get_by_account_number(db, "SYS-FUNDING")
        if funding is None:
            raise RuntimeError("SYS-FUNDING account missing. Run scripts.seed first.")
        atb = db.execute(select(Bank).where(Bank.code == "ATB")).scalar_one()
        volta = db.execute(select(Biller).where(Biller.code == "volta-power")).scalar_one()
        airtel = db.execute(select(Network).where(Network.code == "airtelnova")).scalar_one()

        for i in range(count):
            mobile = f"059000{i:04d}"
            acct_num = f"190000{i:04d}"
            user = db.execute(select(User).where(User.mobile_number == mobile)).scalar_one_or_none()
            if user is None:
                user = User(
                    full_name=f"Load User {i}",
                    mobile_number=mobile,
                    email=f"load{i}@novabank.demo",
                    region="Greater Accra",
                    consent_accepted=True,
                    consent_accepted_at=now,
                    preferences={"theme": "light"},
                )
                db.add(user)
                db.flush()
                db.add(
                    Credential(
                        user_id=user.id,
                        pin_hash=pin_hash,
                        failed_attempts=0,
                        locked_until=None,
                        pin_updated_at=now,
                    )
                )
                acct = accounts.create_account(
                    db,
                    user_id=user.id,
                    account_number=acct_num,
                    account_name="Everyday Account",
                    account_type="EVERYDAY",
                )
                ledger.post_journal(
                    db,
                    journal_type="OPENING_BALANCE",
                    description=f"Load test funding {i}",
                    idempotency_ref=f"loadtest:funding:{user.id}",
                    lines=[
                        JournalLine(
                            account_id=funding.id,
                            entry_type="DEBIT",
                            amount_pesewas=LOADTEST_FUNDING_PESEWAS,
                            description="Load test funding",
                        ),
                        JournalLine(
                            account_id=acct.id,
                            entry_type="CREDIT",
                            amount_pesewas=LOADTEST_FUNDING_PESEWAS,
                            description="Load test opening balance",
                        ),
                    ],
                )
                device = Device(
                    user_id=user.id,
                    device_fingerprint=f"load-fp-{i}",
                    device_name="Load Test Device",
                    is_trusted=True,
                    last_seen_at=now,
                )
                db.add(device)
                db.flush()
            else:
                acct_opt = accounts.get_by_account_number(db, acct_num)
                if acct_opt is None:
                    raise RuntimeError(f"Load user {i} missing account.")
                acct = acct_opt
                device = db.execute(
                    select(Device).where(Device.user_id == user.id)
                ).scalar_one()

            session = SessionRecord(
                user_id=user.id,
                device_id=device.id,
                refresh_token_hash=hash_refresh_token(generate_refresh_token()),
                token_family_id=uuid.uuid4(),
                expires_at=now + timedelta(hours=2),
                last_activity_at=now,
            )
            db.add(session)
            db.flush()
            token, _ = create_access_token(
                user_id=user.id,
                session_id=session.id,
                device_id=device.id,
                settings=cfg,
            )
            users_out.append(
                {
                    "user_id": str(user.id),
                    "account_id": str(acct.id),
                    "access_token": token,
                    "pin": LOADTEST_PIN,
                }
            )
        db.commit()

        payload = {
            "atb_id": str(atb.id),
            "volta_id": str(volta.id),
            "airtel_id": str(airtel.id),
            "users": users_out,
        }

    output_path.parent.mkdir(parents=True, exist_ok=True)
    output_path.write_text(json.dumps(payload), encoding="utf-8")
    print(f"Prepared {len(users_out)} load test users in {output_path}")


if __name__ == "__main__":
    out = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("/tmp/loadtest_users.json")  # noqa: S108
    prepare_users(out)
