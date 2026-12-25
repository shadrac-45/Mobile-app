"""Tests for Phase 1–5 backend troubleshooting fixes & future-feature foundations (DEC-010)."""

from __future__ import annotations

import secrets
import uuid
from collections.abc import Generator
from datetime import UTC, datetime, timedelta

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import select, text
from sqlalchemy.exc import IntegrityError

from app.core.config import Settings, get_settings
from app.core.database import SessionLocal
from app.main import create_app
from app.modules.accounts.models import Account, VirtualCard
from app.modules.audit.models import AuditLog
from app.modules.identity.models import RateLimitEvent
from app.modules.identity.service import IdentityService
from app.modules.ledger.schemas import JournalLine
from app.modules.ledger.service import LedgerService
from app.modules.recipients.models import Bank


def _random_mobile() -> str:
    return "05" + f"{secrets.randbelow(100_000_000):08d}"


def _clear_rate_limits() -> None:
    with SessionLocal() as db:
        db.execute(text("DELETE FROM rate_limit_events"))
        db.commit()


def _dev_settings() -> Settings:
    return get_settings().model_copy(
        update={"dev_tools_enabled": True, "scenario_switch_enabled": True}
    )


@pytest.fixture
def found_client() -> Generator[TestClient, None, None]:
    _clear_rate_limits()
    app = create_app(_dev_settings())
    with TestClient(app) as client:
        client.post("/v1/dev/scenario", json={"scenario": "auto"})
        yield client
        client.post("/v1/dev/scenario", json={"scenario": "auto"})
    _clear_rate_limits()


def _auth(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def _register_user(
    client: TestClient, *, pin: str = "7391", fp: str | None = None
) -> tuple[str, str, str, str]:
    mobile = _random_mobile()
    device_fp = fp or f"fp-{uuid.uuid4().hex[:10]}"
    reg = client.post(
        "/v1/auth/register",
        json={
            "full_name": "Foundation Tester",
            "mobile_number": mobile,
            "region": "Greater Accra",
            "consent_accepted": True,
            "pin": pin,
            "device_fingerprint": device_fp,
            "device_name": "Primary Phone",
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
    user_id = str(ver.json()["user"]["id"])
    acct_id = str(client.get("/v1/accounts", headers=_auth(token)).json()[0]["id"])
    return mobile, pin, token, acct_id if user_id else acct_id


def test_exact_device_bind_with_prior_revoked_device_and_biometric_flag(
    found_client: TestClient,
) -> None:
    mobile, pin, token1, _ = _register_user(found_client, fp="fp-dev-1")

    # Enable biometric flag on device 1
    bio_on = found_client.patch(
        "/v1/auth/devices/current/biometric",
        headers=_auth(token1),
        json={"enabled": True},
    )
    assert bio_on.status_code == 200, bio_on.text
    assert bio_on.json()["biometric_enabled"] is True
    assert bio_on.json()["biometric_enrolled_at"] is not None
    dev1_id = bio_on.json()["id"]

    # Sign in from device 2 -> triggers DEVICE_BIND challenge
    s2 = found_client.post(
        "/v1/auth/sign-in",
        json={
            "mobile_number": mobile,
            "pin": pin,
            "device_fingerprint": "fp-dev-2",
            "device_name": "Second Phone",
        },
    )
    assert s2.status_code == 202
    ch2 = s2.json()["challenge_id"]
    otp2 = next(
        i["otp_code"]
        for i in found_client.get("/v1/dev/otp-inbox").json()
        if i["challenge_id"] == ch2
    )
    v2 = found_client.post(
        "/v1/auth/verify-code", json={"challenge_id": ch2, "otp_code": otp2}
    )
    assert v2.status_code == 200
    token2 = v2.json()["access_token"]

    # Revoke device 1 from device 2
    rev = found_client.delete(f"/v1/auth/devices/{dev1_id}", headers=_auth(token2))
    assert rev.status_code == 204

    # Now sign in from a brand-new device 3 while device 1 is revoked!
    # DEVICE_BIND must trust device 3 (NOT accidentally un-revoke device 1).
    s3 = found_client.post(
        "/v1/auth/sign-in",
        json={
            "mobile_number": mobile,
            "pin": pin,
            "device_fingerprint": "fp-dev-3",
            "device_name": "Third Phone",
        },
    )
    assert s3.status_code == 202
    ch3 = s3.json()["challenge_id"]
    otp3 = next(
        i["otp_code"]
        for i in found_client.get("/v1/dev/otp-inbox").json()
        if i["challenge_id"] == ch3
    )
    v3 = found_client.post(
        "/v1/auth/verify-code", json={"challenge_id": ch3, "otp_code": otp3}
    )
    assert v3.status_code == 200
    token3 = v3.json()["access_token"]

    # Subsequent sign-in from device 3 must succeed immediately (200, no OTP loop!)
    s3_again = found_client.post(
        "/v1/auth/sign-in",
        json={
            "mobile_number": mobile,
            "pin": pin,
            "device_fingerprint": "fp-dev-3",
            "device_name": "Third Phone",
        },
    )
    assert s3_again.status_code == 200, s3_again.text

    devices = found_client.get("/v1/auth/devices", headers=_auth(token3)).json()
    by_name = {d["device_name"]: d for d in devices}
    assert by_name["Primary Phone"]["is_trusted"] is False
    assert by_name["Primary Phone"]["biometric_enabled"] is False
    assert by_name["Third Phone"]["is_trusted"] is True

    # Verify login notification alert was emitted
    alerts = found_client.get("/v1/alerts", headers=_auth(token3)).json()["items"]
    assert any(a["category"] == "login" and a["kind"] == "new_device" for a in alerts)


def test_onboarding_profile_act843_minimisation_and_persistence(
    found_client: TestClient,
) -> None:
    _, _, token, _ = _register_user(found_client)

    default_ob = found_client.get("/v1/me/onboarding", headers=_auth(token))
    assert default_ob.status_code == 200
    assert default_ob.json()["onboarding_status"] == "BASIC"

    # Attempt to smuggle prohibited PII (Ghana Card number / security answers) must fail 422
    bad = found_client.put(
        "/v1/me/onboarding",
        headers=_auth(token),
        json={
            "onboarding_status": "COMPLETED",
            "id_number": "GHA-123456789-0",
        },
    )
    assert bad.status_code == 422
    assert bad.json()["code"] == "VALIDATION_ERROR"

    good = found_client.put(
        "/v1/me/onboarding",
        headers=_auth(token),
        json={
            "onboarding_status": "COMPLETED",
            "email_verified_simulated": True,
            "phone_verified_simulated": True,
            "kyc_status_simulated": "VERIFIED",
            "id_document_type_simulated": "Ghana Card",
            "employment_status": "Employed (Full-time)",
            "monthly_income_band": "GH₵ 3,001 – GH₵ 7,000",
            "source_of_funds": "Salary / Wages",
            "account_purpose": "Everyday banking & bills",
            "preferred_account_label": "Savings account (Simulated)",
            "communication_channel": "in_app_and_sms",
            "security_questions_configured": True,
            "terms_version": "v1.1",
        },
    )
    assert good.status_code == 200, good.text
    assert good.json()["kyc_status_simulated"] == "VERIFIED"
    assert good.json()["preferred_account_label"] == "Savings account (Simulated)"


def test_virtual_cards_foundation_constraints_and_spending_category(
    found_client: TestClient,
) -> None:
    _, pin, token, acct_id = _register_user(found_client)

    with SessionLocal() as db:
        acct = db.get(Account, uuid.UUID(acct_id))
        assert acct is not None
        assert acct.user_id is not None

        # Valid virtual card foundation row succeeds under least-privilege app role
        card = VirtualCard(
            user_id=acct.user_id,
            account_id=acct.id,
            card_last4="4821",
            cardholder_name="Foundation Tester",
            per_tx_limit_pesewas=100_000,
            monthly_limit_pesewas=500_000,
        )
        db.add(card)
        db.commit()

        # Invalid limit (monthly < per_tx) rejected by DB check constraint
        bad_card = VirtualCard(
            user_id=acct.user_id,
            account_id=acct.id,
            card_last4="9999",
            cardholder_name="Bad Limits",
            per_tx_limit_pesewas=500_000,
            monthly_limit_pesewas=100_000,
        )
        db.add(bad_card)
        with pytest.raises(IntegrityError):
            db.commit()
        db.rollback()

        # Fund account via LedgerService to verify spending_category on transfer
        funding = db.execute(
            select(Account).where(Account.account_number == "SYS-FUNDING")
        ).scalar_one()
        gcb = db.execute(select(Bank).where(Bank.code == "GCB")).scalar_one()
        gcb_id = str(gcb.id)
        LedgerService().post_journal(
            db,
            journal_type="OPENING_BALANCE",
            description="Test funding",
            idempotency_ref=f"found-fund:{acct_id}",
            lines=[
                JournalLine(funding.id, "DEBIT", 50_000, "Fund"),
                JournalLine(acct.id, "CREDIT", 50_000, "Fund"),
            ],
        )
        db.commit()

    q = found_client.post(
        "/v1/payments/quotes",
        headers=_auth(token),
        json={
            "kind": "transfer",
            "account_id": acct_id,
            "bank_id": gcb_id,
            "account_number": "1000200030",
            "amount_pesewas": 5_000,
        },
    )
    assert q.status_code == 201, q.text
    c = found_client.post(
        "/v1/payments/confirm",
        headers={**_auth(token), "Idempotency-Key": f"idem-{uuid.uuid4().hex}"},
        json={"quote_id": q.json()["quote_id"], "pin": pin},
    )
    assert c.status_code == 200, c.text
    assert c.json()["spending_category"] == "transfers"


def test_staff_failed_signin_audited_and_rate_limit_pruning(
    found_client: TestClient,
) -> None:
    res = found_client.post(
        "/v1/backoffice/auth/sign-in",
        json={"email": "support@emberbank.demo", "password": "WrongPassword!123"},
    )
    assert res.status_code == 401

    with SessionLocal() as db:
        failed_audit = db.execute(
            select(AuditLog)
            .where(AuditLog.action == "STAFF_SIGN_IN_FAILED")
            .order_by(AuditLog.created_at.desc())
            .limit(1)
        ).scalar_one_or_none()
        assert failed_audit is not None

        old_event = RateLimitEvent(
            bucket_key="stale:test",
            created_at=datetime.now(UTC) - timedelta(days=3),
        )
        db.add(old_event)
        db.commit()

        pruned = IdentityService().prune_expired_rate_limits(db, older_than_seconds=86_400)
        assert pruned >= 1
