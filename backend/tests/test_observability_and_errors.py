import json
import logging

from fastapi.testclient import TestClient
from sqlalchemy.exc import OperationalError

from app.core.config import get_settings
from app.core.errors import PROBLEM_MEDIA_TYPE, AppError
from app.core.logging import RedactingJsonFormatter, request_id_var
from app.main import create_app


def test_health_ready_and_metrics(client: TestClient) -> None:
    h = client.get("/health", headers={"X-Request-ID": "req-health-1"})
    assert h.status_code == 200
    assert h.headers["X-Request-ID"] == "req-health-1"
    assert h.headers["X-Content-Type-Options"] == "nosniff"
    assert h.json()["status"] == "ok"

    r = client.get("/ready")
    assert r.status_code == 200
    body = r.json()
    assert body["status"] == "ready"
    assert body["checks"]["database"] == "connected"
    assert body["checks"]["simulator"] == "connected"
    assert body["checks"]["migrations"] == "20261225_0003"
    assert "X-Request-ID" in r.headers

    m = client.get("/metrics")
    assert m.status_code == 200
    assert "emberbank_http_requests_total" in m.text
    assert "emberbank_http_request_duration_seconds" in m.text


def test_ready_returns_503_problem_details_when_simulator_unreachable() -> None:
    cfg = get_settings().model_copy(update={"simulator_base_url": "http://127.0.0.1:59999"})
    app = create_app(cfg)
    with TestClient(app) as tc:
        res = tc.get("/ready")
        assert res.status_code == 503
        assert PROBLEM_MEDIA_TYPE in res.headers["content-type"]
        body = res.json()
        assert body["code"] == "SERVICE_NOT_READY"
        assert body["status"] == 503
        assert body["request_id"] == res.headers["X-Request-ID"]


def test_problem_details_on_404_app_error_and_unhandled_500() -> None:
    app = create_app(get_settings())

    @app.get("/_test/app-error")
    def raise_app_error() -> None:
        raise AppError(
            code="TEST_ERROR",
            title="Test error",
            detail="Controlled failure.",
            status_code=409,
        )

    @app.get("/_test/boom")
    def raise_boom() -> None:
        raise RuntimeError("sensitive internal stack trace detail")

    @app.get("/v1/_test/db-down")
    def raise_db_down() -> None:
        raise OperationalError(
            "SELECT 1",
            {},
            Exception("connection to server at db:5432 failed: secret_password"),
        )

    with TestClient(app, raise_server_exceptions=False) as tc:
        r404 = tc.get("/does-not-exist")
        assert r404.status_code == 404
        assert PROBLEM_MEDIA_TYPE in r404.headers["content-type"]
        assert r404.json()["code"] == "NOT_FOUND"
        assert r404.json()["instance"] == "/does-not-exist"
        assert r404.json()["request_id"]

        r409 = tc.get("/_test/app-error")
        assert r409.status_code == 409
        assert PROBLEM_MEDIA_TYPE in r409.headers["content-type"]
        assert r409.json()["code"] == "TEST_ERROR"

        r500 = tc.get("/_test/boom")
        assert r500.status_code == 500
        assert PROBLEM_MEDIA_TYPE in r500.headers["content-type"]
        assert r500.json()["code"] == "INTERNAL_SERVER_ERROR"
        assert "sensitive internal stack trace" not in r500.text

        r503 = tc.get("/v1/_test/db-down")
        assert r503.status_code == 503
        assert r503.headers.get("Cache-Control") == "no-store"
        assert PROBLEM_MEDIA_TYPE in r503.headers["content-type"]
        assert r503.json()["code"] == "SERVICE_UNAVAILABLE"
        assert "secret_password" not in r503.text


def test_structured_log_redacts_secrets_and_masks_account_numbers() -> None:
    formatter = RedactingJsonFormatter()
    token = request_id_var.set("req-log-test")
    try:
        record = logging.LogRecord(
            name="emberbank.test",
            level=logging.INFO,
            pathname=__file__,
            lineno=1,
            msg="auth failed Bearer super.jwt.token pin=1234 otp=482913 account_number=1029384756",
            args=(),
            exc_info=None,
        )
        record.pin = "1234"
        record.otp_code = "482913"
        record.access_token = "eyJhbGciOiJIUzI1NiJ9.payload.sig"
        record.pin_pepper = "my-secret-pepper"
        record.account_number = "1029384756"

        parsed = json.loads(formatter.format(record))
        assert parsed["request_id"] == "req-log-test"
        assert parsed["pin"] == "[REDACTED]"
        assert parsed["otp_code"] == "[REDACTED]"
        assert parsed["access_token"] == "[REDACTED]"
        assert parsed["pin_pepper"] == "[REDACTED]"
        assert parsed["account_number"] == "•••• 4756"
        assert "1234" not in parsed["message"]
        assert "482913" not in parsed["message"]
        assert "super.jwt.token" not in parsed["message"]
        assert "1029384756" not in parsed["message"]
        assert "•••• 4756" in parsed["message"]
    finally:
        request_id_var.reset(token)
