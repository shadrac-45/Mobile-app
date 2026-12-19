import contextvars
import json
import logging
import re
from datetime import UTC, datetime
from typing import Any

request_id_var: contextvars.ContextVar[str] = contextvars.ContextVar(
    "request_id", default="-"
)

_SENSITIVE_KEYS = {
    "pin",
    "new_pin",
    "current_pin",
    "otp",
    "otp_code",
    "code",
    "password",
    "token",
    "access_token",
    "refresh_token",
    "reset_token",
    "authorization",
    "secret",
    "pepper",
    "pin_pepper",
    "webhook_secret",
    "api_key",
}

_BEARER_RE = re.compile(r"(?i)(bearer\s+)[A-Za-z0-9\-._~+/]+=*")
_PIN_KV_RE = re.compile(r"(?i)(pin['\"]?\s*[:=]\s*['\"]?)\d{4,6}")
_OTP_KV_RE = re.compile(r"(?i)(otp(?:_code)?['\"]?\s*[:=]\s*['\"]?)\d{4,8}")
_ACCT_KV_RE = re.compile(r"(?i)(account(?:_number)?['\"]?\s*[:=]\s*['\"]?)(\d{6})(\d{4})")
_TOKEN_KV_RE = re.compile(
    r"(?i)((?:access_|refresh_|reset_)?token|password|secret|pin_pepper|webhook_secret)"
    r"(['\"]?\s*[:=]\s*['\"]?)[^\s,'\";&]+"
)

_STANDARD_RECORD_ATTRS = frozenset(
    {
        "name",
        "msg",
        "args",
        "levelname",
        "levelno",
        "pathname",
        "filename",
        "module",
        "exc_info",
        "exc_text",
        "stack_info",
        "lineno",
        "funcName",
        "created",
        "msecs",
        "relativeCreated",
        "thread",
        "threadName",
        "processName",
        "process",
        "taskName",
        "message",
    }
)


def mask_account_number(value: str) -> str:
    digits = value.strip()
    if len(digits) < 4:
        return "••••"
    return f"•••• {digits[-4:]}"


def redact_text(text: str) -> str:
    redacted = _BEARER_RE.sub(r"\1[REDACTED]", text)
    redacted = _PIN_KV_RE.sub(r"\1[REDACTED]", redacted)
    redacted = _OTP_KV_RE.sub(r"\1[REDACTED]", redacted)
    redacted = _ACCT_KV_RE.sub(r"\1•••• \3", redacted)
    redacted = _TOKEN_KV_RE.sub(r"\1\2[REDACTED]", redacted)
    return redacted


def redact_value(key: str, value: Any) -> Any:
    lowered = key.lower()
    if lowered in _SENSITIVE_KEYS:
        return "[REDACTED]"
    if lowered == "account_number" and isinstance(value, str):
        return mask_account_number(value)
    if isinstance(value, dict):
        return {str(k): redact_value(str(k), v) for k, v in value.items()}
    if isinstance(value, list):
        return [redact_value(key, item) for item in value]
    if isinstance(value, str):
        return redact_text(value)
    return value


class RedactingJsonFormatter(logging.Formatter):
    """Structured JSON formatter that redacts sensitive fields and tokens."""

    def format(self, record: logging.LogRecord) -> str:
        payload: dict[str, Any] = {
            "timestamp": datetime.now(UTC).isoformat(),
            "level": record.levelname,
            "logger": record.name,
            "request_id": request_id_var.get(),
            "message": redact_text(record.getMessage()),
        }
        for attr, value in record.__dict__.items():
            if attr in _STANDARD_RECORD_ATTRS:
                continue
            payload[attr] = redact_value(attr, value)
        if record.exc_info:
            payload["exception"] = redact_text(self.formatException(record.exc_info))
        return json.dumps(payload, default=str)


def configure_logging(level: int = logging.INFO) -> None:
    handler = logging.StreamHandler()
    handler.setFormatter(RedactingJsonFormatter())
    root = logging.getLogger()
    root.handlers.clear()
    root.addHandler(handler)
    root.setLevel(level)
