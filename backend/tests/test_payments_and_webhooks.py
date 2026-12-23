from __future__ import annotations

import json
import secrets
import time
import uuid
from collections.abc import Generator
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import func, select, text

from app.core.config import Settings, get_settings
from app.core.database import SessionLocal
from app.main import create_app
from app.modules.accounts.models import Account
from app.modules.backoffice.models import OpsEscalation
from app.modules.billing.models import Biller, Network
from app.modules.ledger.models import LedgerJournal
from app.modules.ledger.schemas import JournalLine
from app.modules.ledger.service import LedgerService
from app.modules.payments.models import Job, OutboxEvent, Quote, Transaction
from app.modules.payments.service import PaymentService
from app.modules.providers.webhook import compute_webhook_signature
from app.modules.recipients.models import Bank


def _random_mobile() -> str:
    return "05" + f"{secrets.randbelow(100_000_000):08d}"


def _clear_rate_limits() -> None:
    with SessionLocal() as db:
        db.execute(text("DELETE FROM rate_limit_events"))
        db.commit()


def _dev_settings() -> Settings:
    return get_settings().model_copy(
        update={
            "dev_tools_enabled": True,
            "scenario_switch_enabled": True,
        }
    )


@pytest.fixture
def pay_client() -> Generator[TestClient, None, None]:
    _clear_rate_limits()
    cfg = _dev_settings()
    app = create_app(cfg)
    with TestClient(app) as client:
        client.post("/v1/dev/scenario", json={"scenario": "auto"})
        yield client
        client.post("/v1/dev/scenario", json={"scenario": "auto"})
    _clear_rate_limits()


def _auth(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def _register_user(client: TestClient, *, pin: str = "7391") -> tuple[str, str, str]:
    mobile = _random_mobile()
    fp = f"fp-{uuid.uuid4().hex[:10]}"
    reg = client.post(
        "/v1/auth/register",
        json={
            "full_name": "Pay Tester",
            "mobile_number": mobile,
            "region": "Greater Accra",
            "consent_accepted": True,
            "pin": pin,
            "device_fingerprint": fp,
        },
    )
    assert reg.status_code == 202, reg.text
    ch_id = reg.json()["registration_challenge_id"]
    inbox = client.get("/v1/dev/otp-inbox").json()
    otp = next(i["otp_code"] for i in inbox if i["challenge_id"] == ch_id)
    ver = client.post(
        "/v1/auth/register/verify", json={"challenge_id": ch_id, "otp_code": otp}
    )
    assert ver.status_code == 201, ver.text
    token = str(ver.json()["access_token"])
    acct_id = str(client.get("/v1/accounts", headers=_auth(token)).json()[0]["id"])
    _fund_test_account(acct_id)
    return token, acct_id, pin


TEST_FUNDING_PESEWAS = 100_000


def _fund_test_account(acct_id: str, amount: int = TEST_FUNDING_PESEWAS) -> None:
    """New accounts open at GH₵ 0.00 (DEC-009); fund test users via LedgerService."""
    with SessionLocal() as db:
        funding = db.execute(
            select(Account).where(Account.account_number == "SYS-FUNDING")
        ).scalar_one()
        LedgerService().post_journal(
            db,
            journal_type="OPENING_BALANCE",
            description="Test funding",
            idempotency_ref=f"test-funding:{acct_id}",
            lines=[
                JournalLine(funding.id, "DEBIT", amount, "Test funding"),
                JournalLine(uuid.UUID(acct_id), "CREDIT", amount, "Test funding"),
            ],
        )
        db.commit()


def _get_seeded_ids() -> dict[str, str]:
    with SessionLocal() as db:
        atb = db.execute(select(Bank).where(Bank.code == "GCB")).scalar_one()
        volta = db.execute(select(Biller).where(Biller.code == "volta-power")).scalar_one()
        water = db.execute(select(Biller).where(Biller.code == "city-water")).scalar_one()
        fibre = db.execute(select(Biller).where(Biller.code == "fibernet")).scalar_one()
        airtel = db.execute(select(Network).where(Network.code == "MTN")).scalar_one()
        return {
            "atb_id": str(atb.id),
            "volta_id": str(volta.id),
            "water_id": str(water.id),
            "fibre_id": str(fibre.id),
            "airtel_id": str(airtel.id),
        }


def _balance(client: TestClient, token: str, acct_id: str) -> tuple[int, int, int]:
    acct = client.get(f"/v1/accounts/{acct_id}", headers=_auth(token)).json()
    return (
        int(acct["posted_balance_pesewas"]),
        int(acct["active_holds_pesewas"]),
        int(acct["available_balance_pesewas"]),
    )


def _signed_webhook_headers(
    secret: str, raw_body: bytes, event_id: str, ts: int | None = None
) -> dict[str, str]:
    stamp = str(int(time.time()) if ts is None else ts)
    return {
        "Content-Type": "application/json",
        "X-Provider-Timestamp": stamp,
        "X-Provider-Event-Id": event_id,
        "X-Provider-Signature": compute_webhook_signature(secret, stamp, raw_body),
    }


def _set_scenario(client: TestClient, scenario: str) -> None:
    r = client.post("/v1/dev/scenario", json={"scenario": scenario})
    assert r.status_code == 200, r.text


def test_directory_recipients_billers_and_networks(pay_client: TestClient) -> None:
    token, _, _ = _register_user(pay_client)
    ids = _get_seeded_ids()

    banks = pay_client.get("/v1/banks", headers=_auth(token))
    assert banks.status_code == 200
    assert len(banks.json()) == 23

    lookup_ok = pay_client.post(
        "/v1/recipients/lookup",
        headers=_auth(token),
        json={"bank_id": ids["atb_id"], "account_number": "1000200030"},
    )
    assert lookup_ok.status_code == 200
    assert lookup_ok.json()["found"] is True
    assert lookup_ok.json()["recipient_name"] == "Kofi Boateng"
    assert lookup_ok.json()["account_masked"] == "•••• 0030"

    lookup_miss = pay_client.post(
        "/v1/recipients/lookup",
        headers=_auth(token),
        json={"bank_id": ids["atb_id"], "account_number": "9999999999"},
    )
    assert lookup_miss.status_code == 200
    assert lookup_miss.json()["found"] is False

    # Save, duplicate check, list with cursor pagination, search, delete.
    saved = pay_client.post(
        "/v1/recipients",
        headers=_auth(token),
        json={
            "bank_id": ids["atb_id"],
            "account_number": "1000200030",
            "recipient_name": "Kofi Boateng",
        },
    )
    assert saved.status_code == 201
    rec_id = saved.json()["id"]

    dup = pay_client.post(
        "/v1/recipients",
        headers=_auth(token),
        json={
            "bank_id": ids["atb_id"],
            "account_number": "1000200030",
            "recipient_name": "Kofi Boateng",
        },
    )
    assert dup.status_code == 409

    listed = pay_client.get("/v1/recipients", headers=_auth(token), params={"q": "Kofi"})
    assert listed.status_code == 200
    assert len(listed.json()["items"]) == 1

    # Cross-user delete returns 404.
    other_token, _, _ = _register_user(pay_client)
    assert (
        pay_client.delete(f"/v1/recipients/{rec_id}", headers=_auth(other_token)).status_code == 404
    )
    assert pay_client.delete(f"/v1/recipients/{rec_id}", headers=_auth(token)).status_code == 204

    # Billers & networks.
    billers = pay_client.get("/v1/billers", headers=_auth(token), params={"category": "water"})
    assert billers.status_code == 200
    assert any(b["code"] == "city-water" for b in billers.json())

    bill_lookup = pay_client.post(
        f"/v1/billers/{ids['volta_id']}/lookup",
        headers=_auth(token),
        json={"customer_ref": "0542871934"},
    )
    assert bill_lookup.status_code == 200
    assert bill_lookup.json()["found"] is True
    assert bill_lookup.json()["customer_name"] == "Ama Boateng"
    assert bill_lookup.json()["ref_masked"] == "•••• 1934"

    networks = pay_client.get("/v1/networks", headers=_auth(token))
    assert networks.status_code == 200
    assert len(networks.json()) == 3


def test_quotes_fees_limits_expiry_frozen_and_reuse(pay_client: TestClient) -> None:
    token, acct_id, pin = _register_user(pay_client)
    ids = _get_seeded_ids()

    # Transfer <= 50,000 -> fee 100 pesewas
    q1 = pay_client.post(
        "/v1/payments/quotes",
        headers=_auth(token),
        json={
            "kind": "transfer",
            "account_id": acct_id,
            "amount_pesewas": 20_000,
            "bank_id": ids["atb_id"],
            "account_number": "1000200030",
        },
    )
    assert q1.status_code == 201
    assert q1.json()["fee_pesewas"] == 100
    assert q1.json()["total_pesewas"] == 20_100

    # Transfer > 50,000 -> fee 250 pesewas
    q2 = pay_client.post(
        "/v1/payments/quotes",
        headers=_auth(token),
        json={
            "kind": "transfer",
            "account_id": acct_id,
            "amount_pesewas": 60_000,
            "bank_id": ids["atb_id"],
            "account_number": "1000200030",
        },
    )
    assert q2.status_code == 201
    assert q2.json()["fee_pesewas"] == 250
    assert q2.json()["total_pesewas"] == 60_250

    # Bill payment -> fee 200 pesewas
    q_bill = pay_client.post(
        "/v1/payments/quotes",
        headers=_auth(token),
        json={
            "kind": "payment",
            "account_id": acct_id,
            "amount_pesewas": 5_000,
            "biller_id": ids["volta_id"],
            "customer_ref": "0542871934",
        },
    )
    assert q_bill.status_code == 201
    assert q_bill.json()["fee_pesewas"] == 200

    # Airtime -> free (0 pesewas)
    q_air = pay_client.post(
        "/v1/payments/quotes",
        headers=_auth(token),
        json={
            "kind": "purchase",
            "account_id": acct_id,
            "amount_pesewas": 1_000,
            "network_id": ids["airtel_id"],
            "phone_number": "0245550101",
        },
    )
    assert q_air.status_code == 201
    assert q_air.json()["fee_pesewas"] == 0

    # Per-tx limit exceeded (> 500,000 pesewas)
    q_over = pay_client.post(
        "/v1/payments/quotes",
        headers=_auth(token),
        json={
            "kind": "transfer",
            "account_id": acct_id,
            "amount_pesewas": 600_000,
            "bank_id": ids["atb_id"],
            "account_number": "1000200030",
        },
    )
    assert q_over.status_code == 422
    assert q_over.json()["code"] == "PER_TX_LIMIT_EXCEEDED"

    # Insufficient funds (> 100,000 welcome balance)
    q_funds = pay_client.post(
        "/v1/payments/quotes",
        headers=_auth(token),
        json={
            "kind": "transfer",
            "account_id": acct_id,
            "amount_pesewas": 100_000,
            "bank_id": ids["atb_id"],
            "account_number": "1000200030",
        },
    )
    assert q_funds.status_code == 422
    assert q_funds.json()["code"] == "INSUFFICIENT_FUNDS"

    # Missing Idempotency-Key -> 400
    no_key = pay_client.post(
        "/v1/payments/confirm",
        headers=_auth(token),
        json={"quote_id": q1.json()["quote_id"], "pin": pin},
    )
    assert no_key.status_code == 400
    assert no_key.json()["code"] == "IDEMPOTENCY_KEY_REQUIRED"

    # Expired quote -> 410
    with SessionLocal() as db:
        row = db.get(Quote, uuid.UUID(q_air.json()["quote_id"]))
        assert row is not None
        row.expires_at = datetime.now(UTC) - timedelta(seconds=5)
        db.commit()
    exp = pay_client.post(
        "/v1/payments/confirm",
        headers={**_auth(token), "Idempotency-Key": f"exp-{uuid.uuid4().hex}"},
        json={"quote_id": q_air.json()["quote_id"], "pin": pin},
    )
    assert exp.status_code == 410
    assert exp.json()["code"] == "QUOTE_EXPIRED"

    # Confirm q1 then reuse quote with new key -> 409 QUOTE_ALREADY_USED
    ok = pay_client.post(
        "/v1/payments/confirm",
        headers={**_auth(token), "Idempotency-Key": f"ok-{uuid.uuid4().hex}"},
        json={"quote_id": q1.json()["quote_id"], "pin": pin},
    )
    assert ok.status_code == 200
    reuse = pay_client.post(
        "/v1/payments/confirm",
        headers={**_auth(token), "Idempotency-Key": f"reuse-{uuid.uuid4().hex}"},
        json={"quote_id": q1.json()["quote_id"], "pin": pin},
    )
    assert reuse.status_code == 409
    assert reuse.json()["code"] == "QUOTE_ALREADY_USED"

    # Frozen account cannot quote.
    with SessionLocal() as db:
        acct = db.get(Account, uuid.UUID(acct_id))
        assert acct is not None
        acct.status = "FROZEN"
        db.commit()
    frozen_q = pay_client.post(
        "/v1/payments/quotes",
        headers=_auth(token),
        json={
            "kind": "purchase",
            "account_id": acct_id,
            "amount_pesewas": 500,
            "network_id": ids["airtel_id"],
            "phone_number": "0245550101",
        },
    )
    assert frozen_q.status_code == 403
    assert frozen_q.json()["code"] == "ACCOUNT_FROZEN"


def test_idempotency_replay_conflict_void_and_concurrent_confirm(
    pay_client: TestClient,
) -> None:
    token, acct_id, pin = _register_user(pay_client)
    ids = _get_seeded_ids()

    # Void-on-missing idempotency lookup prevents delayed confirm.
    void_key = f"void-{uuid.uuid4().hex}"
    miss = pay_client.get(f"/v1/transactions/by-idempotency/{void_key}", headers=_auth(token))
    assert miss.status_code == 200
    assert miss.json()["found"] is False
    assert miss.json()["voided"] is True
    assert miss.json()["money_deducted"] is False

    q_void = pay_client.post(
        "/v1/payments/quotes",
        headers=_auth(token),
        json={
            "kind": "purchase",
            "account_id": acct_id,
            "amount_pesewas": 1_000,
            "network_id": ids["airtel_id"],
            "phone_number": "0245550101",
        },
    ).json()
    delayed = pay_client.post(
        "/v1/payments/confirm",
        headers={**_auth(token), "Idempotency-Key": void_key},
        json={"quote_id": q_void["quote_id"], "pin": pin},
    )
    assert delayed.status_code == 409
    assert delayed.json()["code"] == "IDEMPOTENCY_KEY_VOIDED"

    # 5-thread concurrent confirm with same idempotency key -> exactly 1 debit.
    q_conc = pay_client.post(
        "/v1/payments/quotes",
        headers=_auth(token),
        json={
            "kind": "transfer",
            "account_id": acct_id,
            "amount_pesewas": 10_000,
            "bank_id": ids["atb_id"],
            "account_number": "1000200030",
        },
    ).json()
    shared_key = f"conc-{uuid.uuid4().hex}"

    def _confirm(_: int) -> tuple[int, dict[str, Any]]:
        r = pay_client.post(
            "/v1/payments/confirm",
            headers={**_auth(token), "Idempotency-Key": shared_key},
            json={"quote_id": q_conc["quote_id"], "pin": pin},
        )
        return int(r.status_code), r.json()

    with ThreadPoolExecutor(max_workers=5) as pool:
        results = list(pool.map(_confirm, range(5)))

    assert all(code == 200 for code, _ in results)
    tx_ids = {body["transaction_id"] for _, body in results}
    assert len(tx_ids) == 1

    # Balance debited only once: 100,000 - 10,100 = 89,900.
    posted, holds, available = _balance(pay_client, token, acct_id)
    assert posted == 89_900
    assert holds == 0
    assert available == 89_900

    # Same key + different quote -> 409 IDEMPOTENCY_KEY_CONFLICT.
    conflict = pay_client.post(
        "/v1/payments/confirm",
        headers={**_auth(token), "Idempotency-Key": shared_key},
        json={"quote_id": q_void["quote_id"], "pin": pin},
    )
    assert conflict.status_code == 409
    assert conflict.json()["code"] == "IDEMPOTENCY_KEY_CONFLICT"

    # Lookup on existing key returns canonical transaction.
    found = pay_client.get(f"/v1/transactions/by-idempotency/{shared_key}", headers=_auth(token))
    assert found.status_code == 200
    assert found.json()["found"] is True
    assert found.json()["voided"] is False
    assert found.json()["transaction"]["transaction_id"] == next(iter(tx_ids))


def test_auto_outcomes_city_water_pending_and_fibernet_failed(
    pay_client: TestClient,
) -> None:
    token, acct_id, pin = _register_user(pay_client)
    ids = _get_seeded_ids()

    # City Water Services -> PENDING in auto mode, hold retained.
    q_water = pay_client.post(
        "/v1/payments/quotes",
        headers=_auth(token),
        json={
            "kind": "payment",
            "account_id": acct_id,
            "amount_pesewas": 5_000,
            "biller_id": ids["water_id"],
            "customer_ref": "0542871934",
        },
    ).json()
    water_resp = pay_client.post(
        "/v1/payments/confirm",
        headers={**_auth(token), "Idempotency-Key": f"w-{uuid.uuid4().hex}"},
        json={"quote_id": q_water["quote_id"], "pin": pin},
    )
    assert water_resp.status_code == 200
    w_body = water_resp.json()
    assert w_body["status"] == "PENDING"
    assert w_body["money_deducted"] is False
    posted, holds, available = _balance(pay_client, token, acct_id)
    assert posted == 100_000
    assert holds == 5_200
    assert available == 94_800

    # Resolve City Water at simulator -> refresh endpoint settles it.
    sim_url = get_settings().simulator_base_url.rstrip("/")
    res_sim = httpx.post(
        f"{sim_url}/provider/payments/{w_body['reference']}/resolve",
        json={"status": "SUCCESSFUL"},
        timeout=5.0,
    )
    assert res_sim.status_code == 200
    refreshed = pay_client.post(
        f"/v1/transactions/{w_body['transaction_id']}/refresh",
        headers=_auth(token),
    )
    assert refreshed.status_code == 200
    assert refreshed.json()["status"] == "SUCCESSFUL"
    assert refreshed.json()["money_deducted"] is True

    # FibreNet Services -> FAILED (not deducted) in auto mode, hold released.
    q_fibre = pay_client.post(
        "/v1/payments/quotes",
        headers=_auth(token),
        json={
            "kind": "payment",
            "account_id": acct_id,
            "amount_pesewas": 4_000,
            "biller_id": ids["fibre_id"],
            "customer_ref": "0542871934",
        },
    ).json()
    fibre_resp = pay_client.post(
        "/v1/payments/confirm",
        headers={**_auth(token), "Idempotency-Key": f"f-{uuid.uuid4().hex}"},
        json={"quote_id": q_fibre["quote_id"], "pin": pin},
    )
    assert fibre_resp.status_code == 200
    f_body = fibre_resp.json()
    assert f_body["status"] == "FAILED"
    assert f_body["money_deducted"] is False
    assert f_body["reversal_status"] == "NONE"

    posted, holds, available = _balance(pay_client, token, acct_id)
    assert posted == 94_800
    assert holds == 0
    assert available == 94_800


def test_timeout_stays_pending_and_failed_after_debit_reverses_via_worker(
    pay_client: TestClient,
) -> None:
    token, acct_id, pin = _register_user(pay_client)
    ids = _get_seeded_ids()
    sim_url = get_settings().simulator_base_url.rstrip("/")

    # 1. Timeout scenario -> 504 from simulator MUST remain PENDING with hold retained.
    _set_scenario(pay_client, "timeout")
    q_to = pay_client.post(
        "/v1/payments/quotes",
        headers=_auth(token),
        json={
            "kind": "transfer",
            "account_id": acct_id,
            "amount_pesewas": 10_000,
            "bank_id": ids["atb_id"],
            "account_number": "1000200030",
        },
    ).json()
    to_resp = pay_client.post(
        "/v1/payments/confirm",
        headers={**_auth(token), "Idempotency-Key": f"to-{uuid.uuid4().hex}"},
        json={"quote_id": q_to["quote_id"], "pin": pin},
    )
    assert to_resp.status_code == 200
    to_body = to_resp.json()
    assert to_body["status"] == "PENDING"
    assert to_body["money_deducted"] is False

    # Backdate created_at to verify stuck pending escalation.
    with SessionLocal() as db:
        tx_row = db.get(Transaction, uuid.UUID(to_body["transaction_id"]))
        assert tx_row is not None
        tx_row.created_at = datetime.now(UTC) - timedelta(seconds=600)
        db.commit()
    with SessionLocal() as db:
        PaymentService(settings=_dev_settings()).escalate_stuck_pending_transactions(db)
    with SessionLocal() as db:
        esc = db.execute(
            select(OpsEscalation).where(
                OpsEscalation.transaction_id == uuid.UUID(to_body["transaction_id"])
            )
        ).scalar_one_or_none()
        assert esc is not None

    # Resolve timeout at simulator -> worker/refresh settles cleanly.
    httpx.post(
        f"{sim_url}/provider/payments/{to_body['reference']}/resolve",
        json={"status": "SUCCESSFUL"},
        timeout=5.0,
    )
    done_to = pay_client.post(
        f"/v1/transactions/{to_body['transaction_id']}/refresh",
        headers=_auth(token),
    )
    assert done_to.json()["status"] == "SUCCESSFUL"

    # 2. Failed-after-debit -> original debit preserved + worker posts reversing journal.
    _set_scenario(pay_client, "reversal")
    q_rev = pay_client.post(
        "/v1/payments/quotes",
        headers=_auth(token),
        json={
            "kind": "transfer",
            "account_id": acct_id,
            "amount_pesewas": 20_000,
            "bank_id": ids["atb_id"],
            "account_number": "1000200030",
        },
    ).json()
    rev_resp = pay_client.post(
        "/v1/payments/confirm",
        headers={**_auth(token), "Idempotency-Key": f"rev-{uuid.uuid4().hex}"},
        json={"quote_id": q_rev["quote_id"], "pin": pin},
    )
    assert rev_resp.status_code == 200
    r_body = rev_resp.json()
    assert r_body["status"] == "FAILED"
    assert r_body["reversal_status"] in {"IN_PROGRESS", "COMPLETED"}

    # Ensure reversal job executes (either via this call or background worker).
    with SessionLocal() as db:
        PaymentService(settings=_dev_settings()).process_jobs_batch(db)
    tx_id = uuid.UUID(r_body["transaction_id"])
    for _ in range(10):
        cur = pay_client.get(f"/v1/transactions/{tx_id}", headers=_auth(token)).json()
        if cur["reversal_status"] == "COMPLETED":
            break
        time.sleep(0.3)

    assert cur["status"] == "FAILED"
    assert cur["reversal_status"] == "COMPLETED"
    assert cur["money_deducted"] is False

    # Balance restored to 89,900 (100,000 - 10,100 from timeout transfer that succeeded).
    posted, holds, available = _balance(pay_client, token, acct_id)
    assert posted == 89_900
    assert holds == 0
    assert available == 89_900

    # Both original settlement debit AND reversing journal exist, and global sum is 0.
    with SessionLocal() as db:
        j_count = db.execute(
            select(func.count(LedgerJournal.id)).where(
                LedgerJournal.transaction_id == tx_id
            )
        ).scalar_one()
        assert j_count == 2
        assert LedgerService().get_global_net_sum(db) == 0


def test_signed_webhooks_duplicate_stale_and_out_of_order(
    pay_client: TestClient,
) -> None:
    token, acct_id, pin = _register_user(pay_client)
    ids = _get_seeded_ids()
    secret = get_settings().webhook_secret

    # Create a pending City Water payment.
    q_water = pay_client.post(
        "/v1/payments/quotes",
        headers=_auth(token),
        json={
            "kind": "payment",
            "account_id": acct_id,
            "amount_pesewas": 5_000,
            "biller_id": ids["water_id"],
            "customer_ref": "0542871934",
        },
    ).json()
    w = pay_client.post(
        "/v1/payments/confirm",
        headers={**_auth(token), "Idempotency-Key": f"wh-{uuid.uuid4().hex}"},
        json={"quote_id": q_water["quote_id"], "pin": pin},
    ).json()
    assert w["status"] == "PENDING"

    payload_bytes = json.dumps(
        {
            "reference": w["reference"],
            "provider_ref": "SIM-WEBHOOK-TEST",
            "status": "SUCCESSFUL",
            "amount_pesewas": 5_000,
            "fee_pesewas": 200,
            "currency": "GHS",
        },
        separators=(",", ":"),
    ).encode("utf-8")

    # Invalid signature -> 401
    bad_sig = pay_client.post(
        "/v1/webhooks/provider",
        content=payload_bytes,
        headers={
            "Content-Type": "application/json",
            "X-Provider-Timestamp": str(int(time.time())),
            "X-Provider-Event-Id": f"evt-bad-{uuid.uuid4().hex}",
            "X-Provider-Signature": "sha256=deadbeef",
        },
    )
    assert bad_sig.status_code == 401
    assert bad_sig.json()["code"] == "WEBHOOK_SIGNATURE_INVALID"

    # Stale timestamp -> 401
    stale_ts = pay_client.post(
        "/v1/webhooks/provider",
        content=payload_bytes,
        headers=_signed_webhook_headers(
            secret, payload_bytes, f"evt-stale-{uuid.uuid4().hex}", ts=int(time.time()) - 900
        ),
    )
    assert stale_ts.status_code == 401
    assert stale_ts.json()["code"] == "WEBHOOK_SIGNATURE_INVALID"

    # Valid signed webhook -> settles transaction.
    good_event_id = f"evt-good-{uuid.uuid4().hex}"
    good_headers = _signed_webhook_headers(secret, payload_bytes, good_event_id)
    ok = pay_client.post("/v1/webhooks/provider", content=payload_bytes, headers=good_headers)
    assert ok.status_code == 200
    assert ok.json()["status"] == "processed"
    assert ok.json()["transaction_status"] == "SUCCESSFUL"

    # Duplicate event ID -> ignored idempotently.
    dup = pay_client.post("/v1/webhooks/provider", content=payload_bytes, headers=good_headers)
    assert dup.status_code == 200
    assert dup.json()["status"] == "duplicate_ignored"

    # Out-of-order stale PROCESSING event -> ignored, state remains SUCCESSFUL.
    ooo_bytes = json.dumps(
        {
            "reference": w["reference"],
            "provider_ref": "SIM-WEBHOOK-TEST",
            "status": "PROCESSING",
            "amount_pesewas": 5_000,
            "fee_pesewas": 200,
            "currency": "GHS",
        },
        separators=(",", ":"),
    ).encode("utf-8")
    ooo = pay_client.post(
        "/v1/webhooks/provider",
        content=ooo_bytes,
        headers=_signed_webhook_headers(secret, ooo_bytes, f"evt-ooo-{uuid.uuid4().hex}"),
    )
    assert ooo.status_code == 200
    assert ooo.json()["status"] == "ignored_non_terminal"
    assert (
        pay_client.get(f"/v1/transactions/{w['transaction_id']}", headers=_auth(token)).json()[
            "status"
        ]
        == "SUCCESSFUL"
    )


def test_crash_recovery_via_outbox_and_worker(pay_client: TestClient) -> None:
    """Simulate API dying after Phase A commit (PROCESSING + hold + OutboxEvent, no HTTP call)."""
    token, acct_id, _ = _register_user(pay_client)

    with SessionLocal() as db:
        acct = db.get(Account, uuid.UUID(acct_id))
        assert acct is not None
        assert acct.user_id is not None
        user_id = acct.user_id
        tx_id = uuid.uuid4()
        tx_ref = f"NB-TXN-CR-{secrets.randbelow(90000) + 10000}"
        tx = Transaction(
            id=tx_id,
            reference=tx_ref,
            user_id=user_id,
            account_id=acct.id,
            kind="purchase",
            type_label="Airtime purchase",
            direction="out",
            counterparty_name="MTN",
            internal_status="PROCESSING",
            reversal_status="NONE",
            money_deducted=False,
            amount_pesewas=1_500,
            fee_pesewas=0,
            total_pesewas=1_500,
            currency="GHS",
            provider_ref=None,
            extra_data={
                "settlement_account": "SYS-TELECOM-SETTLEMENT",
                "auto_outcome": "success",
                "scenario": "auto",
            },
        )
        db.add(tx)
        db.flush()
        LedgerService().place_hold(
            db, account_id=acct.id, transaction_id=tx.id, amount_pesewas=1_500
        )
        db.add(
            OutboxEvent(
                aggregate_type="transaction",
                aggregate_id=tx.id,
                event_type="PAYMENT_INITIATED",
                payload={"transaction_id": str(tx.id), "reference": tx_ref},
            )
        )
        db.commit()

    # Worker processes outbox -> enqueues poll job -> submits idempotently -> settles!
    with SessionLocal() as db:
        svc = PaymentService(settings=_dev_settings())
        svc.process_outbox_batch(db)
        svc.process_jobs_batch(db)

    for _ in range(10):
        cur = pay_client.get(f"/v1/transactions/{tx_id}", headers=_auth(token)).json()
        if cur["status"] == "SUCCESSFUL":
            break
        time.sleep(0.3)

    assert cur["status"] == "SUCCESSFUL"
    assert cur["money_deducted"] is True
    posted, holds, available = _balance(pay_client, token, acct_id)
    assert posted == 98_500
    assert holds == 0
    assert available == 98_500

    # No stuck pending job or cross-user leakage.
    other_token, _, _ = _register_user(pay_client)
    assert (
        pay_client.get(f"/v1/transactions/{tx_id}", headers=_auth(other_token)).status_code == 404
    )
    assert (
        pay_client.post(
            f"/v1/transactions/{tx_id}/refresh", headers=_auth(other_token)
        ).status_code
        == 404
    )
    with SessionLocal() as db:
        job = db.execute(select(Job).where(Job.dedupe_key == f"poll:{tx_id}")).scalar_one_or_none()
        assert job is not None
        assert job.status == "COMPLETED"


def test_dev_scenario_endpoint_disabled_returns_404() -> None:
    cfg = get_settings().model_copy(
        update={"dev_tools_enabled": False, "scenario_switch_enabled": False}
    )
    app = create_app(cfg)
    with TestClient(app) as client:
        assert client.post("/v1/dev/scenario", json={"scenario": "timeout"}).status_code == 404
        assert client.post("/v1/dev/reset").status_code == 404
