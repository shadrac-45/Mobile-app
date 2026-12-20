import hashlib
import hmac
import time

from app.core.errors import AppError


def compute_webhook_signature(secret: str, timestamp: str, raw_body: bytes) -> str:
    signed_payload = f"{timestamp}.".encode() + raw_body
    digest = hmac.new(secret.encode("utf-8"), signed_payload, hashlib.sha256).hexdigest()
    return f"sha256={digest}"


def verify_webhook_signature(
    *,
    secret: str,
    timestamp_header: str | None,
    signature_header: str | None,
    raw_body: bytes,
    max_age_seconds: int = 300,
) -> None:
    if not timestamp_header or not signature_header:
        raise AppError(
            code="WEBHOOK_SIGNATURE_INVALID",
            title="Invalid webhook signature",
            detail="Missing required webhook signature or timestamp header.",
            status_code=401,
        )
    try:
        ts = int(timestamp_header.strip())
    except ValueError as exc:
        raise AppError(
            code="WEBHOOK_SIGNATURE_INVALID",
            title="Invalid webhook signature",
            detail="Webhook timestamp header is invalid.",
            status_code=401,
        ) from exc

    now = int(time.time())
    if abs(now - ts) > max_age_seconds:
        raise AppError(
            code="WEBHOOK_SIGNATURE_INVALID",
            title="Webhook timestamp expired",
            detail="Webhook timestamp is outside the permitted replay window.",
            status_code=401,
        )

    expected = compute_webhook_signature(secret, timestamp_header.strip(), raw_body)
    if not hmac.compare_digest(expected, signature_header.strip()):
        raise AppError(
            code="WEBHOOK_SIGNATURE_INVALID",
            title="Invalid webhook signature",
            detail="Webhook signature verification failed.",
            status_code=401,
        )
