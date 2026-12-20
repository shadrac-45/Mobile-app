"""NB-UI-1.0 Part A tests: TRF-13 (23 banks, 6 mock accounts) and AIR-01 (MTN, Telecel, AT)."""

from __future__ import annotations

import secrets
import uuid
from collections.abc import Generator

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import text

from app.core.config import Settings, get_settings
from app.core.database import SessionLocal
from app.main import create_app

EXPECTED_MOCK_ACCOUNTS: list[tuple[str, str, str]] = [
    ("GCB", "1000200030", "Kofi Boateng"),
    ("ECO", "2000300040", "Ama Serwaa"),
    ("FID", "3000400050", "Kwame Mensah"),
    ("SBG", "4000500060", "Akosua Frimpong"),
    ("ABSA", "5000600070", "Yaw Owusu"),
    ("CAL", "6000700080", "Efua Quansah"),
]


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
def trf_client() -> Generator[TestClient, None, None]:
    _clear_rate_limits()
    app = create_app(_dev_settings())
    with TestClient(app) as client:
        yield client
    _clear_rate_limits()


def _auth(token: str) -> dict[str, str]:
    return {"Authorization": f"Bearer {token}"}


def _register_and_auth(client: TestClient) -> str:
    mobile = "05" + f"{secrets.randbelow(100_000_000):08d}"
    fp = f"fp-{uuid.uuid4().hex[:10]}"
    reg = client.post(
        "/v1/auth/register",
        json={
            "full_name": "Bank Tester",
            "mobile_number": mobile,
            "region": "Greater Accra",
            "consent_accepted": True,
            "pin": "7391",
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
    return str(ver.json()["access_token"])


def test_TRF_13_all_six_mock_accounts_found_with_own_bank(trf_client: TestClient) -> None:
    token = _register_and_auth(trf_client)
    banks = trf_client.get("/v1/banks", headers=_auth(token)).json()
    bank_ids_by_code = {b["code"]: b["id"] for b in banks}

    for bank_code, acct_num, expected_name in EXPECTED_MOCK_ACCOUNTS:
        res = trf_client.post(
            "/v1/recipients/lookup",
            headers=_auth(token),
            json={"bank_id": bank_ids_by_code[bank_code], "account_number": acct_num},
        )
        assert res.status_code == 200, res.text
        body = res.json()
        assert body["found"] is True, f"Expected {bank_code}/{acct_num} to be found"
        assert body["recipient_name"] == expected_name


def test_TRF_13_each_mock_account_not_found_with_wrong_bank(trf_client: TestClient) -> None:
    token = _register_and_auth(trf_client)
    banks = trf_client.get("/v1/banks", headers=_auth(token)).json()
    bank_ids_by_code = {b["code"]: b["id"] for b in banks}

    wrong_bank_for = {
        "GCB": "ECO",
        "ECO": "GCB",
        "FID": "ABSA",
        "SBG": "CAL",
        "ABSA": "FID",
        "CAL": "SBG",
    }

    for bank_code, acct_num, _expected_name in EXPECTED_MOCK_ACCOUNTS:
        wrong_code = wrong_bank_for[bank_code]
        res = trf_client.post(
            "/v1/recipients/lookup",
            headers=_auth(token),
            json={"bank_id": bank_ids_by_code[wrong_code], "account_number": acct_num},
        )
        assert res.status_code == 200, res.text
        body = res.json()
        assert body["found"] is False, (
            f"Expected {acct_num} with wrong bank {wrong_code} (owner {bank_code}) to be NOT found"
        )
        assert body["recipient_name"] is None


def test_TRF_13_unknown_ten_digit_number_not_found_with_any_bank(trf_client: TestClient) -> None:
    token = _register_and_auth(trf_client)
    banks = trf_client.get("/v1/banks", headers=_auth(token)).json()
    assert len(banks) == 23

    # Check against the first bank and two others, plus rate-limit safety (<=20/min).
    for bank in banks[:5]:
        res = trf_client.post(
            "/v1/recipients/lookup",
            headers=_auth(token),
            json={"bank_id": bank["id"], "account_number": "9999888877"},
        )
        assert res.status_code == 200, res.text
        assert res.json()["found"] is False
        assert res.json()["recipient_name"] is None


def test_TRF_13_banks_list_alphabetical_all_23_and_search(trf_client: TestClient) -> None:
    token = _register_and_auth(trf_client)

    all_res = trf_client.get("/v1/banks", headers=_auth(token))
    assert all_res.status_code == 200
    all_banks = all_res.json()
    assert len(all_banks) == 23
    names = [b["name"] for b in all_banks]
    assert names == sorted(names, key=str.casefold)

    # Empty query returns all 23.
    empty_res = trf_client.get("/v1/banks", params={"q": ""}, headers=_auth(token))
    assert len(empty_res.json()) == 23

    # Display name search.
    gcb_res = trf_client.get("/v1/banks", params={"q": "GCB"}, headers=_auth(token)).json()
    assert any(b["code"] == "GCB" for b in gcb_res)

    # Official name search.
    limited_res = trf_client.get(
        "/v1/banks", params={"q": "Limited"}, headers=_auth(token)
    ).json()
    assert any(b["code"] == "BOA" for b in limited_res)
    assert any(b["code"] == "ZENITH" for b in limited_res)

    # Search words.
    for term, expected_code in [
        ("adb", "ADB"),
        ("stanchart", "SCB"),
        ("gtbank", "GTB"),
        ("socgen", "SG"),
    ]:
        matches = trf_client.get("/v1/banks", params={"q": term}, headers=_auth(token)).json()
        assert any(b["code"] == expected_code for b in matches), (
            f"Search term {term!r} did not return {expected_code}"
        )


def test_AIR_01_networks_exact_order_and_helper_text(trf_client: TestClient) -> None:
    token = _register_and_auth(trf_client)
    res = trf_client.get("/v1/networks", headers=_auth(token))
    assert res.status_code == 200, res.text
    nets = res.json()
    assert [n["name"] for n in nets] == ["MTN", "Telecel", "AT"]
    assert [n["helper_text"] for n in nets] == [None, None, "Formerly AirtelTigo"]
    assert [n["sort_order"] for n in nets] == [1, 2, 3]
