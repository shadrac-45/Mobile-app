from __future__ import annotations

import secrets
import uuid
from collections.abc import Generator
from typing import Any

import httpx
import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select, text

from app.core.config import get_settings
from app.core.database import SessionLocal
from app.main import create_app
from app.modules.accounts.models import Account
from app.modules.billing.models import Network
from app.modules.ledger.schemas import JournalLine
from app.modules.ledger.service import LedgerService
from app.modules.notifications.models import Alert
from app.modules.payments.models import Transaction
from app.modules.recipients.models import Bank

STAFF_PASSWORD = "StaffDemo!2026"


def _random_mobile() -> str:
    return "05" + f"{secrets.randbelow(100_000_000):08d}"


def _clear_rate_limits() -> None:
    with SessionLocal() as db:
        db.execute(text("DELETE FROM rate_limit_events"))
        db.commit()


@pytest.fixture
def client() -> Generator[TestClient, None, None]:
    _clear_rate_limits()
    cfg = get_settings().model_copy(
        update={"dev_tools_enabled": True, "scenario_switch_enabled": True}
    )
    app = create_app(cfg)
    with TestClient(app) as c:
        c.post("/v1/dev/scenario", json={"scenario": "auto"})
        yield c
        c.post("/v1/dev/scenario", json={"scenario": "auto"})
    _clear_rate_limits()


def _auth(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def _register_user(client: TestClient, *, pin: str = "7391") -> tuple[str, str, str]:
    mobile = _random_mobile()
    fp = f"fp-{uuid.uuid4().hex[:10]}"
    reg = client.post(
        "/v1/auth/register",
        json={
            "full_name": "History Tester",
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
    return token, acct_id, str(ver.json()["user"]["id"])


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


def _staff_sign_in(client: TestClient, email: str) -> dict[str, Any]:
    r = client.post(
        "/v1/backoffice/auth/sign-in",
        json={"email": email, "password": STAFF_PASSWORD},
    )
    assert r.status_code == 200, r.text
    return dict(r.json())


def test_history_pagination_search_filter_and_masked_receipt(client: TestClient) -> None:
    token, acct_id, _ = _register_user(client)
    with SessionLocal() as db:
        atb = db.execute(select(Bank).where(Bank.code == "GCB")).scalar_one()
        airtel = db.execute(select(Network).where(Network.code == "MTN")).scalar_one()
        atb_id, airtel_id = str(atb.id), str(airtel.id)

    # Create 1 transfer + 2 airtime purchases.
    q_tr = client.post(
        "/v1/payments/quotes",
        headers=_auth(token),
        json={
            "kind": "transfer",
            "account_id": acct_id,
            "amount_pesewas": 5_000,
            "bank_id": atb_id,
            "account_number": "1000200030",
        },
    ).json()
    tr = client.post(
        "/v1/payments/confirm",
        headers={**_auth(token), "Idempotency-Key": f"h1-{uuid.uuid4().hex}"},
        json={"quote_id": q_tr["quote_id"], "pin": "7391"},
    ).json()

    for idx in range(2):
        q_air = client.post(
            "/v1/payments/quotes",
            headers=_auth(token),
            json={
                "kind": "purchase",
                "account_id": acct_id,
                "amount_pesewas": 1_000 + idx * 100,
                "network_id": airtel_id,
                "phone_number": "0245550101",
            },
        ).json()
        client.post(
            "/v1/payments/confirm",
            headers={**_auth(token), "Idempotency-Key": f"h-air-{idx}-{uuid.uuid4().hex}"},
            json={"quote_id": q_air["quote_id"], "pin": "7391"},
        )

    # Cursor pagination (limit=2 -> has_more=True -> next page has 1 item).
    p1 = client.get("/v1/transactions", headers=_auth(token), params={"limit": 2})
    assert p1.status_code == 200
    assert len(p1.json()["items"]) == 2
    assert p1.json()["has_more"] is True
    p2 = client.get(
        "/v1/transactions",
        headers=_auth(token),
        params={"limit": 2, "cursor": p1.json()["next_cursor"]},
    )
    assert p2.status_code == 200
    assert len(p2.json()["items"]) == 1
    assert p2.json()["has_more"] is False

    # Search & type filter.
    searched = client.get("/v1/transactions", headers=_auth(token), params={"q": "Kofi"})
    assert len(searched.json()["items"]) == 1
    filtered = client.get("/v1/transactions", headers=_auth(token), params={"type": "purchase"})
    assert len(filtered.json()["items"]) == 2

    # Masked receipt & cross-user IDOR protection.
    rec = client.get(f"/v1/transactions/{tr['transaction_id']}/receipt", headers=_auth(token))
    assert rec.status_code == 200
    rec_body = rec.json()
    assert rec_body["source_account_masked"].startswith("•••• ")
    assert rec_body["fee_pesewas"] == 100
    assert "account_number" not in str(rec_body["counterparty_details"]) or (
        "••••" in str(rec_body["counterparty_details"].get("account_number", ""))
    )

    other_token, _, _ = _register_user(client)
    assert (
        client.get(
            f"/v1/transactions/{tr['transaction_id']}/receipt", headers=_auth(other_token)
        ).status_code
        == 404
    )


def test_alerts_and_disputes_lifecycle_and_idor(client: TestClient) -> None:
    token, acct_id, user_id_str = _register_user(client)
    other_token, _, _ = _register_user(client)
    user_id = uuid.UUID(user_id_str)

    # Create a transaction and two alerts (one unfamiliar, one pending).
    with SessionLocal() as db:
        tx = Transaction(
            reference=f"NB-TXN-AL-{secrets.randbelow(90000) + 10000}",
            user_id=user_id,
            account_id=uuid.UUID(acct_id),
            kind="payment",
            type_label="Online payment",
            direction="out",
            counterparty_name="QuickMart Test",
            internal_status="SUCCESSFUL",
            reversal_status="NONE",
            money_deducted=True,
            amount_pesewas=5_000,
            fee_pesewas=0,
            total_pesewas=5_000,
            currency="GHS",
        )
        db.add(tx)
        db.flush()
        a1 = Alert(
            user_id=user_id,
            transaction_id=tx.id,
            kind="unfamiliar",
            title="Unfamiliar debit",
            subtitle="QuickMart Test",
            unread=True,
            resolved=False,
        )
        a2 = Alert(
            user_id=user_id,
            transaction_id=None,
            kind="pending",
            title="Pending check",
            subtitle="Tracking",
            unread=True,
            resolved=False,
        )
        db.add_all([a1, a2])
        db.commit()
        tx_id, a1_id, a2_id = str(tx.id), str(a1.id), str(a2.id)

    listed = client.get("/v1/alerts", headers=_auth(token))
    assert listed.status_code == 200
    assert len(listed.json()["items"]) == 2

    marked = client.post("/v1/alerts/mark-read", headers=_auth(token))
    assert marked.status_code == 200
    assert marked.json()["updated_count"] == 2

    # Recognise alert a2 -> resolved; cross-user returns 404.
    assert (
        client.post(f"/v1/alerts/{a2_id}/recognise", headers=_auth(other_token)).status_code == 404
    )
    recog = client.post(f"/v1/alerts/{a2_id}/recognise", headers=_auth(token))
    assert recog.status_code == 200
    assert recog.json()["resolved"] is True

    # Creating a dispute on tx_id creates RECEIVED + UNDER_REVIEW events and resolves a1.
    disp = client.post(
        "/v1/disputes",
        headers=_auth(token),
        json={"transaction_id": tx_id, "reason": "I do not recognise this payment"},
    )
    assert disp.status_code == 201
    d_body = disp.json()
    assert d_body["reference"].startswith("NB-RPT-")
    assert d_body["status"] == "UNDER_REVIEW"
    assert [e["stage"] for e in d_body["events"]] == ["RECEIVED", "UNDER_REVIEW"]

    # Linked alert a1 is now resolved, so active alerts list is empty.
    assert len(client.get("/v1/alerts", headers=_auth(token)).json()["items"]) == 0
    all_alerts = client.get(
        "/v1/alerts", headers=_auth(token), params={"include_resolved": True}
    ).json()["items"]
    assert any(a["id"] == a1_id and a["resolved"] is True for a in all_alerts)

    # Cross-user dispute access returns 404.
    assert client.get(f"/v1/disputes/{d_body['id']}", headers=_auth(other_token)).status_code == 404
    assert len(client.get("/v1/disputes", headers=_auth(token)).json()["items"]) == 1


def test_backoffice_auth_rbac_freeze_disputes_and_audit(client: TestClient) -> None:
    cust_token, acct_id, _ = _register_user(client)
    sup_auth = _staff_sign_in(client, "support@emberbank.demo")
    ops_auth = _staff_sign_in(client, "ops@emberbank.demo")
    mgr_auth = _staff_sign_in(client, "supervisor@emberbank.demo")

    sup_tok = sup_auth["access_token"]
    ops_tok = ops_auth["access_token"]
    mgr_tok = mgr_auth["access_token"]

    # Customer token MUST NOT work on back office endpoints.
    assert client.get("/v1/backoffice/customers", headers=_auth(cust_token)).status_code == 401
    # Staff token MUST NOT work on customer endpoints.
    assert client.get("/v1/me", headers=_auth(mgr_tok)).status_code == 401

    # Staff refresh rotation & sign-out.
    ref = client.post(
        "/v1/backoffice/auth/refresh", json={"refresh_token": sup_auth["refresh_token"]}
    )
    assert ref.status_code == 200
    sup_tok = ref.json()["access_token"]

    # RBAC matrix: customers search (support OK), freeze (ops OK, support 403),
    # unfreeze (supervisor OK, ops 403), audit-log (supervisor ONLY).
    assert client.get("/v1/backoffice/customers", headers=_auth(sup_tok)).status_code == 200
    assert (
        client.post(
            f"/v1/backoffice/accounts/{acct_id}/freeze",
            headers=_auth(sup_tok),
            json={"reason": "Suspected fraud investigation"},
        ).status_code
        == 403
    )
    frz = client.post(
        f"/v1/backoffice/accounts/{acct_id}/freeze",
        headers=_auth(ops_tok),
        json={"reason": "Suspected fraud investigation"},
    )
    assert frz.status_code == 200
    assert frz.json()["status"] == "FROZEN"

    # Frozen account blocks outgoing quotes.
    with SessionLocal() as db:
        airtel = db.execute(select(Network).where(Network.code == "MTN")).scalar_one()
        airtel_id = str(airtel.id)
    assert (
        client.post(
            "/v1/payments/quotes",
            headers=_auth(cust_token),
            json={
                "kind": "purchase",
                "account_id": acct_id,
                "amount_pesewas": 500,
                "network_id": airtel_id,
                "phone_number": "0245550101",
            },
        ).status_code
        == 403
    )

    assert (
        client.post(
            f"/v1/backoffice/accounts/{acct_id}/unfreeze",
            headers=_auth(ops_tok),
            json={"reason": "Investigation cleared"},
        ).status_code
        == 403
    )
    unfrz = client.post(
        f"/v1/backoffice/accounts/{acct_id}/unfreeze",
        headers=_auth(mgr_tok),
        json={"reason": "Investigation cleared"},
    )
    assert unfrz.status_code == 200
    assert unfrz.json()["status"] == "ACTIVE"

    # Audit log restricted strictly to supervisor.
    assert client.get("/v1/backoffice/audit-log", headers=_auth(sup_tok)).status_code == 403
    assert client.get("/v1/backoffice/audit-log", headers=_auth(ops_tok)).status_code == 403
    audit_resp = client.get(
        "/v1/backoffice/audit-log",
        headers=_auth(mgr_tok),
        params={"action": "ACCOUNT_FROZEN_BY_STAFF"},
    )
    assert audit_resp.status_code == 200
    assert len(audit_resp.json()["items"]) >= 1

    # Support creates dispute -> updates stage to RESOLVED.
    disp = client.post(
        "/v1/disputes",
        headers=_auth(cust_token),
        json={"reason": "Review needed"},
    ).json()
    assert len(client.get("/v1/backoffice/disputes", headers=_auth(sup_tok)).json()["items"]) >= 1
    upd = client.patch(
        f"/v1/backoffice/disputes/{disp['id']}",
        headers=_auth(sup_tok),
        json={"status": "RESOLVED", "note": "Verified and closed by support."},
    )
    assert upd.status_code == 200
    assert upd.json()["status"] == "RESOLVED"
    assert upd.json()["events"][-1]["stage"] == "RESOLVED"

    # Escalations endpoint RBAC.
    assert client.get("/v1/backoffice/escalations", headers=_auth(sup_tok)).status_code == 403
    assert client.get("/v1/backoffice/escalations", headers=_auth(ops_tok)).status_code == 200

    # Sign out revokes staff token.
    assert client.post("/v1/backoffice/auth/sign-out", headers=_auth(sup_tok)).status_code == 204
    assert client.get("/v1/backoffice/customers", headers=_auth(sup_tok)).status_code == 401


def test_maker_checker_dual_control_and_reconciliation(client: TestClient) -> None:
    cust_token, acct_id, _ = _register_user(client)
    ops_tok = _staff_sign_in(client, "ops@emberbank.demo")["access_token"]
    mgr_tok = _staff_sign_in(client, "supervisor@emberbank.demo")["access_token"]

    # 1. Maker-checker self-approval forbidden (403); checker approves -> executes balanced journal.
    mc = client.post(
        "/v1/backoffice/maker-checker",
        headers=_auth(ops_tok),
        json={
            "request_type": "CREDIT_ADJUSTMENT",
            "target_account_id": acct_id,
            "amount_pesewas": 5_000,
            "reason": "Goodwill fee refund",
        },
    )
    assert mc.status_code == 201
    mc_id = mc.json()["id"]

    self_approve = client.post(
        f"/v1/backoffice/maker-checker/{mc_id}/approve",
        headers=_auth(ops_tok),
        json={"note": "Trying to self-approve"},
    )
    assert self_approve.status_code == 403
    assert self_approve.json()["code"] == "MAKER_CHECKER_SELF_APPROVAL_FORBIDDEN"

    approved = client.post(
        f"/v1/backoffice/maker-checker/{mc_id}/approve",
        headers=_auth(mgr_tok),
        json={"note": "Verified goodwill adjustment"},
    )
    assert approved.status_code == 200
    assert approved.json()["status"] == "EXECUTED"

    acct_after = client.get(f"/v1/accounts/{acct_id}", headers=_auth(cust_token)).json()
    assert acct_after["available_balance_pesewas"] == 105_000

    with SessionLocal() as db:
        assert LedgerService().get_global_net_sum(db) == 0

    # Reject flow.
    mc2 = client.post(
        "/v1/backoffice/maker-checker",
        headers=_auth(ops_tok),
        json={
            "request_type": "DEBIT_ADJUSTMENT",
            "target_account_id": acct_id,
            "amount_pesewas": 1_000,
            "reason": "Mistaken request",
        },
    ).json()
    rej = client.post(
        f"/v1/backoffice/maker-checker/{mc2['id']}/reject",
        headers=_auth(mgr_tok),
        json={"note": "Not justified"},
    )
    assert rej.status_code == 200
    assert rej.json()["status"] == "REJECTED"

    # 2. Reconciliation detects MISSING_IN_LEDGER record injected directly into simulator.
    sim_url = get_settings().simulator_base_url.rstrip("/")
    phantom_ref = f"NB-PHANTOM-{secrets.randbelow(90000) + 10000}"
    httpx.post(
        f"{sim_url}/provider/payments",
        json={
            "reference": phantom_ref,
            "kind": "transfer",
            "amount_pesewas": 7_500,
            "fee_pesewas": 100,
            "currency": "GHS",
            "counterparty": "Phantom",
            "scenario": "success",
        },
        timeout=5.0,
    )

    recon = client.post("/v1/backoffice/reconciliation/run", headers=_auth(ops_tok))
    assert recon.status_code == 200
    r_body = recon.json()
    assert r_body["status"] == "COMPLETED"
    assert any(
        m["reference"] == phantom_ref and m["mismatch_type"] == "MISSING_IN_LEDGER"
        for m in r_body["mismatches"]
    )

    runs = client.get("/v1/backoffice/reconciliation/runs", headers=_auth(ops_tok))
    assert runs.status_code == 200
    assert any(r["id"] == r_body["id"] for r in runs.json())

    detail = client.get(
        f"/v1/backoffice/reconciliation/runs/{r_body['id']}", headers=_auth(ops_tok)
    )
    assert detail.status_code == 200
    assert detail.json()["mismatch_count"] == r_body["mismatch_count"]
