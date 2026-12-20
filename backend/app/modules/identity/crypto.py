import hashlib
import re
import secrets
import uuid
from datetime import UTC, datetime, timedelta
from typing import Any

import jwt
from argon2 import PasswordHasher, Type
from argon2.exceptions import InvalidHashError, VerifyMismatchError

from app.core.config import Settings
from app.core.errors import AppError

_MOBILE_STRIP_RE = re.compile(r"[\s\-()]+")
_FOUR_DIGIT_RE = re.compile(r"^\d{4}$")
_COMMON_WEAK_PINS = frozenset(
    {
        "2580",
        "0852",
        "1357",
        "2468",
        "1004",
        "1122",
        "2211",
        "0070",
        "6969",
        "1221",
        "2112",
        "0110",
        "1010",
        "2020",
        "4321",
        "1234",
    }
)

_hasher = PasswordHasher(
    time_cost=2,
    memory_cost=19456,
    parallelism=1,
    hash_len=32,
    salt_len=16,
    type=Type.ID,
)

# Precomputed valid Argon2id hash shape used to equalize timing for missing accounts.
_DUMMY_PIN_HASH: str | None = None


def _get_dummy_pin_hash(pepper: str) -> str:
    global _DUMMY_PIN_HASH
    if _DUMMY_PIN_HASH is None:
        _DUMMY_PIN_HASH = str(_hasher.hash(f"0000{pepper}"))
    return _DUMMY_PIN_HASH


def normalize_mobile_number(raw: str) -> str:
    cleaned = _MOBILE_STRIP_RE.sub("", raw.strip())
    if cleaned.startswith("+233") and len(cleaned) == 13 and cleaned[4:].isdigit():
        return "0" + cleaned[4:]
    if cleaned.startswith("233") and len(cleaned) == 12 and cleaned[3:].isdigit():
        return "0" + cleaned[3:]
    if cleaned.startswith("0") and len(cleaned) == 10 and cleaned.isdigit():
        return cleaned
    raise AppError(
        code="VALIDATION_ERROR",
        title="Invalid mobile number",
        detail="Enter a valid 10-digit Ghana mobile number (e.g. 0245550101).",
        status_code=422,
    )


def _is_sequential(pin: str) -> bool:
    digits = [int(ch) for ch in pin]
    asc_diffs = [(digits[i + 1] - digits[i]) % 10 for i in range(3)]
    desc_diffs = [(digits[i] - digits[i + 1]) % 10 for i in range(3)]
    return all(d == 1 for d in asc_diffs) or all(d == 1 for d in desc_diffs)


def validate_pin_strength(pin: str) -> None:
    if not _FOUR_DIGIT_RE.match(pin):
        raise AppError(
            code="WEAK_PIN_REJECTED",
            title="Invalid PIN",
            detail="Your PIN must be exactly 4 digits.",
            status_code=422,
        )
    if len(set(pin)) == 1:
        raise AppError(
            code="WEAK_PIN_REJECTED",
            title="Choose a stronger PIN",
            detail="Repeated digits like 0000 or 1111 cannot be used.",
            status_code=422,
        )
    if pin[:2] == pin[2:] or _is_sequential(pin) or pin in _COMMON_WEAK_PINS:
        raise AppError(
            code="WEAK_PIN_REJECTED",
            title="Choose a stronger PIN",
            detail="Please avoid sequential, repeated, or common PIN patterns.",
            status_code=422,
        )
    numeric = int(pin)
    if 1950 <= numeric <= 2035:
        raise AppError(
            code="WEAK_PIN_REJECTED",
            title="Choose a stronger PIN",
            detail="Avoid using a year as your PIN.",
            status_code=422,
        )


def hash_pin(pin: str, pepper: str) -> str:
    return str(_hasher.hash(f"{pin}{pepper}"))


def verify_pin(pin: str, pin_hash: str, pepper: str) -> bool:
    try:
        return bool(_hasher.verify(pin_hash, f"{pin}{pepper}"))
    except (VerifyMismatchError, InvalidHashError):
        return False


def dummy_verify_pin(pin: str, pepper: str) -> None:
    verify_pin(pin, _get_dummy_pin_hash(pepper), pepper)


def generate_otp_code() -> str:
    return f"{secrets.randbelow(1_000_000):06d}"


def hash_otp(challenge_id: uuid.UUID, code: str, pepper: str) -> str:
    return str(_hasher.hash(f"otp:{challenge_id}:{code}{pepper}"))


def verify_otp(challenge_id: uuid.UUID, code: str, code_hash: str, pepper: str) -> bool:
    try:
        return bool(_hasher.verify(code_hash, f"otp:{challenge_id}:{code}{pepper}"))
    except (VerifyMismatchError, InvalidHashError):
        return False


def generate_refresh_token() -> str:
    return secrets.token_urlsafe(48)


def hash_refresh_token(raw_token: str) -> str:
    return hashlib.sha256(raw_token.encode("utf-8")).hexdigest()


def generate_account_number() -> str:
    return "10" + f"{secrets.randbelow(100_000_000):08d}"


def create_access_token(
    *,
    user_id: uuid.UUID,
    session_id: uuid.UUID,
    device_id: uuid.UUID,
    settings: Settings,
) -> tuple[str, int]:
    now = datetime.now(UTC)
    expires_in = settings.access_token_expire_minutes * 60
    payload: dict[str, Any] = {
        "sub": str(user_id),
        "sid": str(session_id),
        "did": str(device_id),
        "typ": "access",
        "jti": str(uuid.uuid4()),
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(seconds=expires_in)).timestamp()),
    }
    token = jwt.encode(payload, settings.jwt_secret_key, algorithm=settings.jwt_algorithm)
    return str(token), expires_in


def decode_access_token(
    token: str, settings: Settings
) -> tuple[uuid.UUID, uuid.UUID, uuid.UUID]:
    try:
        payload = jwt.decode(
            token,
            settings.jwt_secret_key,
            algorithms=[settings.jwt_algorithm],
            options={"require": ["sub", "sid", "did", "typ", "exp"]},
        )
    except jwt.ExpiredSignatureError as exc:
        raise AppError(
            code="SESSION_EXPIRED",
            title="Session expired",
            detail="Your session has expired. Please sign in again.",
            status_code=401,
        ) from exc
    except jwt.PyJWTError as exc:
        raise AppError(
            code="UNAUTHORIZED",
            title="Invalid token",
            detail="Authentication credentials are invalid.",
            status_code=401,
        ) from exc

    if payload.get("typ") != "access":
        raise AppError(
            code="UNAUTHORIZED",
            title="Invalid token",
            detail="Authentication credentials are invalid.",
            status_code=401,
        )
    try:
        return (
            uuid.UUID(str(payload["sub"])),
            uuid.UUID(str(payload["sid"])),
            uuid.UUID(str(payload["did"])),
        )
    except (KeyError, ValueError) as exc:
        raise AppError(
            code="UNAUTHORIZED",
            title="Invalid token",
            detail="Authentication credentials are invalid.",
            status_code=401,
        ) from exc


def create_reset_token(
    *,
    user_id: uuid.UUID,
    challenge_id: uuid.UUID,
    settings: Settings,
    expires_minutes: int = 10,
) -> tuple[str, int]:
    now = datetime.now(UTC)
    expires_in = expires_minutes * 60
    payload: dict[str, Any] = {
        "sub": str(user_id),
        "cid": str(challenge_id),
        "typ": "pin_reset",
        "jti": str(uuid.uuid4()),
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(seconds=expires_in)).timestamp()),
    }
    token = jwt.encode(payload, settings.jwt_secret_key, algorithm=settings.jwt_algorithm)
    return str(token), expires_in


def decode_reset_token(
    token: str, settings: Settings
) -> tuple[uuid.UUID, uuid.UUID]:
    try:
        payload = jwt.decode(
            token,
            settings.jwt_secret_key,
            algorithms=[settings.jwt_algorithm],
            options={"require": ["sub", "cid", "typ", "exp"]},
        )
    except jwt.ExpiredSignatureError as exc:
        raise AppError(
            code="OTP_EXPIRED",
            title="Reset token expired",
            detail="Your PIN reset link has expired. Please request a new code.",
            status_code=410,
        ) from exc
    except jwt.PyJWTError as exc:
        raise AppError(
            code="UNAUTHORIZED",
            title="Invalid reset token",
            detail="PIN reset token is invalid.",
            status_code=401,
        ) from exc

    if payload.get("typ") != "pin_reset":
        raise AppError(
            code="UNAUTHORIZED",
            title="Invalid reset token",
            detail="PIN reset token is invalid.",
            status_code=401,
        )
    try:
        return uuid.UUID(str(payload["sub"])), uuid.UUID(str(payload["cid"]))
    except (KeyError, ValueError) as exc:
        raise AppError(
            code="UNAUTHORIZED",
            title="Invalid reset token",
            detail="PIN reset token is invalid.",
            status_code=401,
        ) from exc
