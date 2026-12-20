from __future__ import annotations

import secrets
import uuid
from collections.abc import Generator
from concurrent.futures import ThreadPoolExecutor
from datetime import UTC, datetime, timedelta
from typing import Any

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import func, select, text

from app.core.config import get_settings
from app.core.database import SessionLocal
from app.main import create_app
from app.modules.accounts.models import Account
from app.modules.audit.models import AuditLog
from app.modules.customers.models import User
from app.modules.identity.models import (
    Credential,
    OtpChallenge,
    PendingRegistration,
    RateLimitEvent,
    SessionRecord,
)
from app.modules.ledger.models import LedgerJournal


def _random_mobile() -> str:
    return "05" + f"{secrets.randbelow(100_000_000):08d}"


def _clear_rate_limits() -> None:
    with SessionLocal() as db:
        db.execute(text("DELETE FROM rate_limit_events"))
        db.commit()


@pytest.fixture
def dev_client() -> Generator[TestClient, None, None]:
    _clear_rate_limits()
    base = get_settings()
    cfg = base.model_copy(update={"dev_tools_enabled": True})
    app = create_app(cfg)
    with TestClient(app) as client:
        yield client
    _clear_rate_limits()


@pytest.fixture
def prod_like_client() -> Generator[TestClient, None, None]:
    _clear_rate_limits()
    base = get_settings()
    cfg = base.model_copy(update={"dev_tools_enabled": False})
    app = create_app(cfg)
    with TestClient(app) as client:
        yield client
    _clear_rate_limits()


def _fetch_dev_otp(client: TestClient, challenge_id: str) -> str:
    resp = client.get("/v1/dev/otp-inbox")
    assert resp.status_code == 200, resp.text
    items: list[dict[str, Any]] = resp.json()
    match = next((item for item in items if item["challenge_id"] == challenge_id), None)
    assert match is not None, f"OTP for challenge {challenge_id} not found in dev inbox"
    return str(match["otp_code"])


def _register_and_verify(
    client: TestClient,
    *,
    full_name: str = "Kofi Test",
    mobile_number: str | None = None,
    region: str = "Greater Accra",
    pin: str = "7391",
    device_fingerprint: str | None = None,
    device_name: str = "Pixel 9",
) -> tuple[str, str, dict[str, Any]]:
    mobile = mobile_number or _random_mobile()
    fp = device_fingerprint or f"fp-{uuid.uuid4().hex[:12]}"
    reg_resp = client.post(
        "/v1/auth/register",
        json={
            "full_name": full_name,
            "mobile_number": mobile,
            "region": region,
            "consent_accepted": True,
            "pin": pin,
            "device_fingerprint": fp,
            "device_name": device_name,
        },
    )
    assert reg_resp.status_code == 202, reg_resp.text
    challenge_id = reg_resp.json()["registration_challenge_id"]
    otp_code = _fetch_dev_otp(client, challenge_id)
    ver_resp = client.post(
        "/v1/auth/register/verify",
        json={"challenge_id": challenge_id, "otp_code": otp_code},
    )
    assert ver_resp.status_code == 201, ver_resp.text
    return mobile, fp, ver_resp.json()


def _auth_header(access_token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {access_token}"}


def test_registration_creates_account_welcome_credit_and_never_stores_plaintext_pin(
    dev_client: TestClient,
) -> None:
    mobile = _random_mobile()
    pin = "7482"
    reg_resp = dev_client.post(
        "/v1/auth/register",
        json={
            "full_name": "Ama Consent",
            "mobile_number": f"+233 {mobile[1:]}",
            "region": "Ashanti",
            "consent_accepted": True,
            "pin": pin,
            "device_fingerprint": f"fp-{uuid.uuid4().hex[:8]}",
            "device_name": "iPhone 15",
        },
    )
    assert reg_resp.status_code == 202
    body = reg_resp.json()
    assert body["otp_required"] is True
    challenge_id = uuid.UUID(body["registration_challenge_id"])

    # Verify DB stores only peppered Argon2id hash and UTC consent timestamp.
    with SessionLocal() as db:
        pending = db.execute(
            select(PendingRegistration).where(
                PendingRegistration.otp_challenge_id == challenge_id
            )
        ).scalar_one()
        assert pending.pin_hash.startswith("$argon2id$")
        assert pin not in pending.pin_hash
        assert pending.mobile_number == mobile
        assert pending.consent_accepted is True
        assert pending.consent_accepted_at.tzinfo is not None

    otp_code = _fetch_dev_otp(dev_client, str(challenge_id))
    ver_resp = dev_client.post(
        "/v1/auth/register/verify",
        json={"challenge_id": str(challenge_id), "otp_code": otp_code},
    )
    assert ver_resp.status_code == 201
    auth_data = ver_resp.json()
    user_id = uuid.UUID(auth_data["user"]["id"])
    assert auth_data["user"]["mobile_number"] == mobile
    assert auth_data["user"]["consent_accepted_at"] is not None

    # Welcome credit of GH₵ 1,000.00 (100,000 pesewas) routed via LedgerService.
    acct_resp = dev_client.get(
        "/v1/accounts", headers=_auth_header(auth_data["access_token"])
    )
    assert acct_resp.status_code == 200
    accts = acct_resp.json()
    assert len(accts) == 1
    assert accts[0]["posted_balance_pesewas"] == 100_000
    assert accts[0]["available_balance_pesewas"] == 100_000
    assert accts[0]["account_number_masked"].startswith("•••• ")

    with SessionLocal() as db:
        cred = db.get(Credential, user_id)
        assert cred is not None
        assert cred.pin_hash.startswith("$argon2id$")
        assert pin not in cred.pin_hash


@pytest.mark.parametrize(
    "weak_pin",
    ["0000", "1111", "9999", "1234", "4321", "8901", "1212", "1999", "2024", "2580", "12ab"],
)
def test_weak_pins_rejected_on_registration(
    dev_client: TestClient, weak_pin: str
) -> None:
    resp = dev_client.post(
        "/v1/auth/register",
        json={
            "full_name": "Weak Pin User",
            "mobile_number": _random_mobile(),
            "region": "Central",
            "consent_accepted": True,
            "pin": weak_pin,
            "device_fingerprint": f"fp-{uuid.uuid4().hex[:8]}",
        },
    )
    assert resp.status_code == 422
    data = resp.json()
    assert data["code"] in {"WEAK_PIN_REJECTED", "VALIDATION_ERROR"}
    if weak_pin.isdigit():
        assert data["code"] == "WEAK_PIN_REJECTED"


def test_registration_requires_consent(dev_client: TestClient) -> None:
    resp = dev_client.post(
        "/v1/auth/register",
        json={
            "full_name": "No Consent",
            "mobile_number": _random_mobile(),
            "region": "Volta",
            "consent_accepted": False,
            "pin": "7391",
            "device_fingerprint": f"fp-{uuid.uuid4().hex[:8]}",
        },
    )
    assert resp.status_code == 422
    assert resp.json()["code"] == "VALIDATION_ERROR"


def test_duplicate_mobile_anti_enumeration_and_no_second_account(
    dev_client: TestClient,
) -> None:
    mobile, _, _ = _register_and_verify(dev_client, pin="7391")

    dup_resp = dev_client.post(
        "/v1/auth/register",
        json={
            "full_name": "Duplicate Attempt",
            "mobile_number": mobile,
            "region": "Western",
            "consent_accepted": True,
            "pin": "8492",
            "device_fingerprint": f"fp-{uuid.uuid4().hex[:8]}",
        },
    )
    assert dup_resp.status_code == 202
    dup_body = dup_resp.json()
    assert set(dup_body.keys()) == {
        "registration_challenge_id",
        "otp_required",
        "expires_in_seconds",
    }
    assert dup_body["otp_required"] is True

    # Shadow OTP must NOT appear in dev inbox.
    inbox = dev_client.get("/v1/dev/otp-inbox").json()
    assert all(
        item["challenge_id"] != dup_body["registration_challenge_id"] for item in inbox
    )

    with SessionLocal() as db:
        user_count = db.execute(
            select(func.count(User.id)).where(User.mobile_number == mobile)
        ).scalar_one()
        assert user_count == 1
        pending = db.execute(
            select(PendingRegistration).where(
                PendingRegistration.otp_challenge_id
                == uuid.UUID(dup_body["registration_challenge_id"])
            )
        ).scalar_one()
        assert pending.is_existing_user_shadow is True


def test_retry_verify_registration_sequential_and_concurrent_single_credit(
    dev_client: TestClient,
) -> None:
    mobile = _random_mobile()
    reg = dev_client.post(
        "/v1/auth/register",
        json={
            "full_name": "Retry Safe User",
            "mobile_number": mobile,
            "region": "Eastern",
            "consent_accepted": True,
            "pin": "6482",
            "device_fingerprint": f"fp-{uuid.uuid4().hex[:8]}",
        },
    )
    challenge_id = reg.json()["registration_challenge_id"]
    otp_code = _fetch_dev_otp(dev_client, challenge_id)

    def _call_verify(_: int) -> tuple[int, dict[str, Any]]:
        r = dev_client.post(
            "/v1/auth/register/verify",
            json={"challenge_id": challenge_id, "otp_code": otp_code},
        )
        return int(r.status_code), r.json()

    with ThreadPoolExecutor(max_workers=5) as pool:
        results = list(pool.map(_call_verify, range(5)))

    statuses = [code for code, _ in results]
    assert statuses.count(201) == 1
    assert all(code in {200, 201} for code in statuses)

    user_ids = {body["user"]["id"] for _, body in results}
    assert len(user_ids) == 1
    user_id = uuid.UUID(next(iter(user_ids)))

    # Sequential retry returns 200 and same user.
    retry_resp = dev_client.post(
        "/v1/auth/register/verify",
        json={"challenge_id": challenge_id, "otp_code": otp_code},
    )
    assert retry_resp.status_code == 200
    assert retry_resp.json()["user"]["id"] == str(user_id)

    with SessionLocal() as db:
        acct_count = db.execute(
            select(func.count(Account.id)).where(Account.user_id == user_id)
        ).scalar_one()
        assert acct_count == 1
        journal_count = db.execute(
            select(func.count(LedgerJournal.id)).where(
                LedgerJournal.idempotency_ref == f"opening-credit:{user_id}"
            )
        ).scalar_one()
        assert journal_count == 1
        acct = db.execute(
            select(Account).where(Account.user_id == user_id)
        ).scalar_one()
        assert acct.cached_available_pesewas == 100_000


def test_otp_expiry_and_max_attempts(dev_client: TestClient) -> None:
    # 1. Expiry
    reg1 = dev_client.post(
        "/v1/auth/register",
        json={
            "full_name": "Expired OTP User",
            "mobile_number": _random_mobile(),
            "region": "Northern",
            "consent_accepted": True,
            "pin": "5927",
            "device_fingerprint": f"fp-{uuid.uuid4().hex[:8]}",
        },
    )
    ch1 = reg1.json()["registration_challenge_id"]
    otp1 = _fetch_dev_otp(dev_client, ch1)
    with SessionLocal() as db:
        row = db.get(OtpChallenge, uuid.UUID(ch1))
        assert row is not None
        row.expires_at = datetime.now(UTC) - timedelta(seconds=10)
        db.commit()
    exp_resp = dev_client.post(
        "/v1/auth/register/verify", json={"challenge_id": ch1, "otp_code": otp1}
    )
    assert exp_resp.status_code == 410
    assert exp_resp.json()["code"] == "OTP_EXPIRED"

    # 2. Max attempts (5 wrong guesses -> 429 OTP_ATTEMPTS_EXCEEDED)
    _clear_rate_limits()
    reg2 = dev_client.post(
        "/v1/auth/register",
        json={
            "full_name": "Max Attempts User",
            "mobile_number": _random_mobile(),
            "region": "Upper East",
            "consent_accepted": True,
            "pin": "5927",
            "device_fingerprint": f"fp-{uuid.uuid4().hex[:8]}",
        },
    )
    ch2 = reg2.json()["registration_challenge_id"]
    otp2 = _fetch_dev_otp(dev_client, ch2)
    wrong = "000000" if otp2 != "000000" else "999999"
    for i in range(4):
        r = dev_client.post(
            "/v1/auth/register/verify", json={"challenge_id": ch2, "otp_code": wrong}
        )
        assert r.status_code == 401, f"attempt {i+1}: {r.text}"
        assert r.json()["code"] == "OTP_INVALID"

    fifth = dev_client.post(
        "/v1/auth/register/verify", json={"challenge_id": ch2, "otp_code": wrong}
    )
    assert fifth.status_code == 429
    assert fifth.json()["code"] == "OTP_ATTEMPTS_EXCEEDED"

    # Even the right code is rejected once max_attempts is hit.
    after = dev_client.post(
        "/v1/auth/register/verify", json={"challenge_id": ch2, "otp_code": otp2}
    )
    assert after.status_code == 429
    assert after.json()["code"] == "OTP_ATTEMPTS_EXCEEDED"


def test_sequential_three_try_pin_lockout(dev_client: TestClient) -> None:
    mobile, fp, _ = _register_and_verify(dev_client, pin="7391")

    for _ in range(2):
        r = dev_client.post(
            "/v1/auth/sign-in",
            json={"mobile_number": mobile, "pin": "8529", "device_fingerprint": fp},
        )
        assert r.status_code == 401
        assert r.json()["code"] == "INVALID_CREDENTIALS"

    third = dev_client.post(
        "/v1/auth/sign-in",
        json={"mobile_number": mobile, "pin": "8529", "device_fingerprint": fp},
    )
    assert third.status_code == 423
    assert third.json()["code"] == "ACCOUNT_LOCKED"

    # Even the correct PIN is rejected while locked.
    correct_while_locked = dev_client.post(
        "/v1/auth/sign-in",
        json={"mobile_number": mobile, "pin": "7391", "device_fingerprint": fp},
    )
    assert correct_while_locked.status_code == 423
    assert correct_while_locked.json()["code"] == "ACCOUNT_LOCKED"


def test_parallel_ten_thread_pin_lockout_is_race_safe(dev_client: TestClient) -> None:
    mobile, fp, auth = _register_and_verify(dev_client, pin="7391")
    user_id = uuid.UUID(auth["user"]["id"])

    def _wrong_guess(_: int) -> int:
        r = dev_client.post(
            "/v1/auth/sign-in",
            json={"mobile_number": mobile, "pin": "8529", "device_fingerprint": fp},
        )
        return int(r.status_code)

    with ThreadPoolExecutor(max_workers=10) as pool:
        codes = list(pool.map(_wrong_guess, range(10)))

    assert codes.count(401) == 2
    assert codes.count(423) == 8

    with SessionLocal() as db:
        cred = db.get(Credential, user_id)
        assert cred is not None
        assert cred.failed_attempts == 3
        assert cred.locked_until is not None


def test_new_device_requires_otp_binding(dev_client: TestClient) -> None:
    mobile, fp1, _ = _register_and_verify(dev_client, pin="7391")
    fp2 = f"fp-new-{uuid.uuid4().hex[:10]}"

    # Trusted device signs in directly.
    trusted = dev_client.post(
        "/v1/auth/sign-in",
        json={"mobile_number": mobile, "pin": "7391", "device_fingerprint": fp1},
    )
    assert trusted.status_code == 200
    assert trusted.json()["otp_required"] is False

    # New device requires OTP binding.
    new_dev = dev_client.post(
        "/v1/auth/sign-in",
        json={
            "mobile_number": mobile,
            "pin": "7391",
            "device_fingerprint": fp2,
            "device_name": "Samsung S24",
        },
    )
    assert new_dev.status_code == 202
    ch_id = new_dev.json()["challenge_id"]
    assert new_dev.json()["purpose"] == "DEVICE_BIND"

    otp_code = _fetch_dev_otp(dev_client, ch_id)
    bound = dev_client.post(
        "/v1/auth/verify-code", json={"challenge_id": ch_id, "otp_code": otp_code}
    )
    assert bound.status_code == 200
    assert "access_token" in bound.json()

    # Subsequent sign-in on newly bound device succeeds immediately.
    repeat = dev_client.post(
        "/v1/auth/sign-in",
        json={
            "mobile_number": mobile,
            "pin": "7391",
            "device_fingerprint": fp2,
            "device_name": "Samsung S24",
        },
    )
    assert repeat.status_code == 200


def test_refresh_rotation_and_reuse_revokes_entire_family(
    dev_client: TestClient,
) -> None:
    _, _, auth = _register_and_verify(dev_client, pin="7391")
    user_id = uuid.UUID(auth["user"]["id"])
    old_refresh = auth["refresh_token"]

    rot = dev_client.post("/v1/auth/refresh", json={"refresh_token": old_refresh})
    assert rot.status_code == 200
    new_access = rot.json()["access_token"]
    new_refresh = rot.json()["refresh_token"]
    assert new_refresh != old_refresh

    # New access token works before reuse.
    assert dev_client.get("/v1/me", headers=_auth_header(new_access)).status_code == 200

    # Replaying old refresh token revokes ENTIRE token family.
    replay = dev_client.post("/v1/auth/refresh", json={"refresh_token": old_refresh})
    assert replay.status_code == 401
    assert replay.json()["code"] == "REFRESH_TOKEN_REUSED"

    # Both the newly rotated refresh token and access token are now revoked.
    after_refresh = dev_client.post(
        "/v1/auth/refresh", json={"refresh_token": new_refresh}
    )
    assert after_refresh.status_code == 401
    assert after_refresh.json()["code"] == "REFRESH_TOKEN_REUSED"
    after_me = dev_client.get("/v1/me", headers=_auth_header(new_access))
    assert after_me.status_code == 401

    with SessionLocal() as db:
        audit_rows = list(
            db.execute(
                select(AuditLog).where(
                    AuditLog.actor_id == user_id,
                    AuditLog.action == "REFRESH_TOKEN_REUSE_DETECTED",
                )
            )
            .scalars()
            .all()
        )
        assert len(audit_rows) >= 1


def test_revocation_on_sign_out_pin_change_and_pin_reset(
    dev_client: TestClient,
) -> None:
    mobile, fp1, auth1 = _register_and_verify(dev_client, pin="7391")
    token1 = auth1["access_token"]

    # Create a second session on same trusted device.
    auth2 = dev_client.post(
        "/v1/auth/sign-in",
        json={"mobile_number": mobile, "pin": "7391", "device_fingerprint": fp1},
    ).json()
    token2 = auth2["access_token"]

    # Change PIN using session 1 -> session 1 stays valid, session 2 revoked.
    chg = dev_client.post(
        "/v1/auth/pin/change",
        headers=_auth_header(token1),
        json={"current_pin": "7391", "new_pin": "6824"},
    )
    assert chg.status_code == 200
    assert dev_client.get("/v1/me", headers=_auth_header(token1)).status_code == 200
    assert dev_client.get("/v1/me", headers=_auth_header(token2)).status_code == 401

    # Sign out session 1.
    out = dev_client.post(
        "/v1/auth/sign-out", headers=_auth_header(token1), json={"all_devices": False}
    )
    assert out.status_code == 204
    assert dev_client.get("/v1/me", headers=_auth_header(token1)).status_code == 401

    # Lock account via 3 wrong guesses, then verify PIN reset clears lockout & revokes sessions.
    for _ in range(3):
        dev_client.post(
            "/v1/auth/sign-in",
            json={"mobile_number": mobile, "pin": "9417", "device_fingerprint": fp1},
        )
    locked = dev_client.post(
        "/v1/auth/sign-in",
        json={"mobile_number": mobile, "pin": "6824", "device_fingerprint": fp1},
    )
    assert locked.status_code == 423

    # Anti-enumeration on reset request (same response for registered vs unknown).
    req_known = dev_client.post(
        "/v1/auth/pin/reset/request", json={"mobile_number": mobile}
    )
    req_unknown = dev_client.post(
        "/v1/auth/pin/reset/request", json={"mobile_number": _random_mobile()}
    )
    assert req_known.status_code == 202
    assert req_unknown.status_code == 202
    assert req_known.json() == req_unknown.json()

    inbox = dev_client.get(
        "/v1/dev/otp-inbox", params={"mobile_number": mobile}
    ).json()
    reset_item = next(item for item in inbox if item["purpose"] == "PIN_RESET")
    ver_reset = dev_client.post(
        "/v1/auth/verify-code",
        json={
            "challenge_id": reset_item["challenge_id"],
            "otp_code": reset_item["otp_code"],
        },
    )
    assert ver_reset.status_code == 200
    reset_token = ver_reset.json()["reset_token"]

    confirm = dev_client.post(
        "/v1/auth/pin/reset/confirm",
        json={"reset_token": reset_token, "new_pin": "5397"},
    )
    assert confirm.status_code == 200

    # Reset token is single-use.
    reuse_reset = dev_client.post(
        "/v1/auth/pin/reset/confirm",
        json={"reset_token": reset_token, "new_pin": "4826"},
    )
    assert reuse_reset.status_code == 410

    # Lockout is cleared and new PIN works.
    signed_in = dev_client.post(
        "/v1/auth/sign-in",
        json={"mobile_number": mobile, "pin": "5397", "device_fingerprint": fp1},
    )
    assert signed_in.status_code == 200


def test_session_inactivity_expiry(dev_client: TestClient) -> None:
    _, _, auth = _register_and_verify(dev_client, pin="7391")
    user_id = uuid.UUID(auth["user"]["id"])
    with SessionLocal() as db:
        sess = db.execute(
            select(SessionRecord).where(SessionRecord.user_id == user_id)
        ).scalar_one()
        sess.last_activity_at = datetime.now(UTC) - timedelta(seconds=3600)
        db.commit()

    resp = dev_client.get("/v1/me", headers=_auth_header(auth["access_token"]))
    assert resp.status_code == 401
    assert resp.json()["code"] == "SESSION_EXPIRED"


def test_rate_limiting_and_signin_anti_enumeration(dev_client: TestClient) -> None:
    unknown_mobile = _random_mobile()
    known_mobile, fp, _ = _register_and_verify(dev_client, pin="7391")

    r_unknown = dev_client.post(
        "/v1/auth/sign-in",
        json={"mobile_number": unknown_mobile, "pin": "7391", "device_fingerprint": fp},
    )
    r_wrong = dev_client.post(
        "/v1/auth/sign-in",
        json={"mobile_number": known_mobile, "pin": "9417", "device_fingerprint": fp},
    )
    assert r_unknown.status_code == 401
    assert r_wrong.status_code == 401
    assert r_unknown.json()["code"] == r_wrong.json()["code"] == "INVALID_CREDENTIALS"
    assert r_unknown.json()["detail"] == r_wrong.json()["detail"]

    # Exceed register per-mobile rate limit (5 / 300s).
    _clear_rate_limits()
    rl_mobile = _random_mobile()
    codes = []
    for _ in range(6):
        r = dev_client.post(
            "/v1/auth/register",
            json={
                "full_name": "Rate Limited",
                "mobile_number": rl_mobile,
                "region": "Greater Accra",
                "consent_accepted": True,
                "pin": "7391",
                "device_fingerprint": f"fp-{uuid.uuid4().hex[:8]}",
            },
        )
        codes.append(r.status_code)
    assert codes[:5] == [202, 202, 202, 202, 202]
    assert codes[5] == 429

    with SessionLocal() as db:
        rl_count = db.execute(select(func.count(RateLimitEvent.id))).scalar_one()
        assert rl_count >= 6


def test_masked_account_audited_reveal_and_cross_user_idor(
    dev_client: TestClient,
) -> None:
    _, _, auth_a = _register_and_verify(dev_client, full_name="Alice User", pin="7391")
    _, _, auth_b = _register_and_verify(dev_client, full_name="Bob User", pin="8492")
    token_a = auth_a["access_token"]
    token_b = auth_b["access_token"]
    user_a_id = uuid.UUID(auth_a["user"]["id"])

    # Masked by default.
    accts_a = dev_client.get("/v1/accounts", headers=_auth_header(token_a)).json()
    acct_a_id = accts_a[0]["id"]
    assert "account_number" not in accts_a[0]
    assert accts_a[0]["account_number_masked"].startswith("•••• ")

    # Audited reveal returns full number and writes append-only audit_log row.
    rev = dev_client.post(
        f"/v1/accounts/{acct_a_id}/reveal", headers=_auth_header(token_a)
    )
    assert rev.status_code == 200
    rev_body = rev.json()
    assert len(rev_body["account_number"]) == 10
    assert rev_body["mask_after_seconds"] == 8

    with SessionLocal() as db:
        audit_row = db.execute(
            select(AuditLog).where(
                AuditLog.actor_id == user_a_id,
                AuditLog.action == "ACCOUNT_NUMBER_REVEALED",
                AuditLog.resource_id == acct_a_id,
            )
        ).scalar_one_or_none()
        assert audit_row is not None
        assert rev_body["account_number"] not in str(audit_row.details)

    # Cross-user IDOR protections (User B cannot access/reveal User A's resources).
    assert (
        dev_client.get(
            f"/v1/accounts/{acct_a_id}", headers=_auth_header(token_b)
        ).status_code
        == 404
    )
    assert (
        dev_client.post(
            f"/v1/accounts/{acct_a_id}/reveal", headers=_auth_header(token_b)
        ).status_code
        == 404
    )
    devices_a = dev_client.get(
        "/v1/auth/devices", headers=_auth_header(token_a)
    ).json()
    assert (
        dev_client.delete(
            f"/v1/auth/devices/{devices_a[0]['id']}", headers=_auth_header(token_b)
        ).status_code
        == 404
    )

    # Customer settings update persists and audits.
    upd = dev_client.patch(
        "/v1/me/settings",
        headers=_auth_header(token_a),
        json={"theme": "dark", "hide_balance_on_signin": True},
    )
    assert upd.status_code == 200
    assert upd.json()["preferences"]["theme"] == "dark"
    assert upd.json()["preferences"]["hide_balance_on_signin"] is True


def test_dev_otp_inbox_disabled_returns_404(prod_like_client: TestClient) -> None:
    assert prod_like_client.get("/v1/dev/otp-inbox").status_code == 404
    assert prod_like_client.get("/v1/auth/dev/otp-inbox").status_code == 404
