from __future__ import annotations

import secrets
from types import SimpleNamespace
from typing import Any, cast

import pytest
from fastapi import Request
from fastapi.testclient import TestClient

from app.core.config import (
    Settings,
    StartupConfigurationError,
    get_settings,
    validate_production_safety,
)
from app.core.network import is_effectively_https, resolve_client_ip
from app.main import create_app


def _fake_request(
    peer_ip: str,
    headers: dict[str, str] | None = None,
    scheme: str = "http",
) -> Request:
    lowered = {k.lower(): v for k, v in (headers or {}).items()}

    class _Headers:
        def get(self, key: str, default: str | None = None) -> str | None:
            return lowered.get(key.lower(), default)

    fake = SimpleNamespace(
        client=SimpleNamespace(host=peer_ip),
        headers=_Headers(),
        url=SimpleNamespace(scheme=scheme),
    )
    return cast(Request, fake)


def test_untrusted_peer_cannot_spoof_forwarded_ip_or_https() -> None:
    cfg = Settings(trusted_proxy_cidrs="127.0.0.1/32,172.16.0.0/12")
    req = _fake_request(
        peer_ip="203.0.113.55",
        headers={
            "CF-Connecting-IP": "198.51.100.1",
            "X-Forwarded-For": "198.51.100.2",
            "X-Forwarded-Proto": "https",
        },
        scheme="http",
    )
    assert resolve_client_ip(req, cfg) == "203.0.113.55"
    assert is_effectively_https(req, cfg) is False


def test_trusted_proxy_extracts_cf_connecting_ip_and_rightmost_untrusted_xff() -> None:
    cfg = Settings(trusted_proxy_cidrs="127.0.0.1/32,172.16.0.0/12")

    req_cf = _fake_request(
        peer_ip="172.21.0.5",
        headers={
            "CF-Connecting-IP": "154.160.12.45",
            "X-Forwarded-For": "1.1.1.1, 154.160.12.45",
            "X-Forwarded-Proto": "https",
        },
    )
    assert resolve_client_ip(req_cf, cfg) == "154.160.12.45"
    assert is_effectively_https(req_cf, cfg) is True

    # Without CF-Connecting-IP, rightmost non-trusted hop wins (spoofed leftmost 1.2.3.4 ignored).
    req_xff = _fake_request(
        peer_ip="172.21.0.5",
        headers={
            "X-Forwarded-For": "1.2.3.4, 41.215.160.99, 172.21.0.2",
        },
    )
    assert resolve_client_ip(req_xff, cfg) == "41.215.160.99"


def test_https_behind_trusted_proxy_emits_hsts_header() -> None:
    cfg = Settings(trusted_proxy_cidrs="127.0.0.1/32")
    app = create_app(cfg)
    with TestClient(app, client=("127.0.0.1", 50000)) as tc:
        res_https = tc.get(
            "/health",
            headers={
                "CF-Connecting-IP": "154.160.12.45",
                "X-Forwarded-Proto": "https",
            },
        )
        assert res_https.status_code == 200
        assert "max-age=31536000" in res_https.headers.get(
            "Strict-Transport-Security", ""
        )

        res_http = tc.get("/health")
        assert "Strict-Transport-Security" not in res_http.headers


def test_production_guard_rejects_wildcard_trusted_proxy_cidr() -> None:
    base: dict[str, Any] = {
        "app_env": "production",
        "dev_tools_enabled": False,
        "scenario_switch_enabled": False,
        "default_scenario": "auto",
        "database_url": "postgresql+psycopg://emberbank_runtime:s3cureR4nd0mPass99!@db.prod:5432/ember",
        "jwt_secret_key": "a" * 40,
        "pin_pepper": "b" * 40,
        "webhook_secret": "c" * 40,
    }
    with pytest.raises(StartupConfigurationError, match="TRUSTED_PROXY_CIDRS"):
        validate_production_safety(
            Settings(**base, trusted_proxy_cidrs="0.0.0.0/0")
        )
    with pytest.raises(StartupConfigurationError, match="TRUSTED_PROXY_CIDRS"):
        validate_production_safety(
            Settings(**base, trusted_proxy_cidrs="127.0.0.1/32, *")
        )


def test_authenticated_session_survives_client_ip_change_across_networks() -> None:
    """Changing from Wi-Fi IP to Mobile Data IP behind the HTTPS tunnel must keep session valid."""
    cfg = get_settings().model_copy(
        update={"dev_tools_enabled": True, "trusted_proxy_cidrs": "127.0.0.1/32"}
    )
    app = create_app(cfg)
    mobile = "05" + f"{secrets.randbelow(100_000_000):08d}"
    fp = f"net-roam-fp-{secrets.token_hex(6)}"

    with TestClient(app, client=("127.0.0.1", 50001)) as tc:
        # Register & verify from Wi-Fi IP (154.160.10.10)
        reg = tc.post(
            "/v1/auth/register",
            json={
                "full_name": "Ama Roaming",
                "mobile_number": mobile,
                "region": "Greater Accra",
                "consent_accepted": True,
                "pin": "5839",
                "device_fingerprint": fp,
                "device_name": "Ember Roaming Phone",
            },
            headers={
                "CF-Connecting-IP": "154.160.10.10",
                "X-Forwarded-Proto": "https",
            },
        )
        assert reg.status_code == 202
        cid = reg.json()["registration_challenge_id"]
        inbox = tc.get(
            "/v1/dev/otp-inbox",
            params={"mobile_number": mobile},
        ).json()
        code = next(i["otp_code"] for i in inbox if i["challenge_id"] == cid)
        verified = tc.post(
            "/v1/auth/register/verify",
            json={"challenge_id": cid, "otp_code": code},
            headers={
                "CF-Connecting-IP": "154.160.10.10",
                "X-Forwarded-Proto": "https",
            },
        )
        assert verified.status_code == 201
        tokens = verified.json()
        access = tokens["access_token"]
        refresh = tokens["refresh_token"]

        # Switch to different Mobile Data IP (41.215.160.88): /v1/me & /v1/auth/refresh succeed!
        me_mobile_data = tc.get(
            "/v1/me",
            headers={
                "Authorization": f"Bearer {access}",
                "CF-Connecting-IP": "41.215.160.88",
                "X-Forwarded-Proto": "https",
            },
        )
        assert me_mobile_data.status_code == 200
        assert me_mobile_data.json()["mobile_number"] == mobile

        refreshed = tc.post(
            "/v1/auth/refresh",
            json={"refresh_token": refresh},
            headers={
                "CF-Connecting-IP": "41.215.160.88",
                "X-Forwarded-Proto": "https",
            },
        )
        assert refreshed.status_code == 200
        new_access = refreshed.json()["access_token"]

        # Switch to a 3rd network IP (102.176.64.12): sign-in & rotated token both work!
        me_second_wifi = tc.get(
            "/v1/me",
            headers={
                "Authorization": f"Bearer {new_access}",
                "CF-Connecting-IP": "102.176.64.12",
                "X-Forwarded-Proto": "https",
            },
        )
        assert me_second_wifi.status_code == 200
