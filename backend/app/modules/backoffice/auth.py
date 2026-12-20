import hashlib
import secrets
import uuid
from datetime import UTC, datetime, timedelta
from typing import Any, Literal, cast

import jwt
from argon2 import PasswordHasher, Type
from argon2.exceptions import InvalidHashError, VerifyMismatchError

from app.core.config import Settings
from app.core.errors import AppError

StaffRole = Literal["support", "operations", "supervisor"]

_hasher = PasswordHasher(
    time_cost=2,
    memory_cost=19456,
    parallelism=1,
    hash_len=32,
    salt_len=16,
    type=Type.ID,
)

_DUMMY_PASSWORD_HASH: str | None = None


def _get_dummy_hash(pepper: str) -> str:
    global _DUMMY_PASSWORD_HASH
    if _DUMMY_PASSWORD_HASH is None:
        _DUMMY_PASSWORD_HASH = str(_hasher.hash(f"dummy-staff-password{pepper}"))
    return _DUMMY_PASSWORD_HASH


def verify_staff_password(password: str, password_hash: str, pepper: str) -> bool:
    try:
        return bool(_hasher.verify(password_hash, f"{password}{pepper}"))
    except (VerifyMismatchError, InvalidHashError):
        return False


def dummy_verify_staff_password(password: str, pepper: str) -> None:
    verify_staff_password(password, _get_dummy_hash(pepper), pepper)


def generate_staff_refresh_token() -> str:
    return secrets.token_urlsafe(48)


def hash_staff_refresh_token(raw_token: str) -> str:
    return hashlib.sha256(raw_token.encode("utf-8")).hexdigest()


def create_staff_access_token(
    *,
    staff_user_id: uuid.UUID,
    session_id: uuid.UUID,
    role: StaffRole,
    settings: Settings,
) -> tuple[str, int]:
    now = datetime.now(UTC)
    expires_in = settings.access_token_expire_minutes * 60
    payload: dict[str, Any] = {
        "sub": str(staff_user_id),
        "sid": str(session_id),
        "role": role,
        "typ": "staff_access",
        "jti": str(uuid.uuid4()),
        "iat": int(now.timestamp()),
        "exp": int((now + timedelta(seconds=expires_in)).timestamp()),
    }
    token = jwt.encode(payload, settings.jwt_secret_key, algorithm=settings.jwt_algorithm)
    return str(token), expires_in


def decode_staff_access_token(
    token: str, settings: Settings
) -> tuple[uuid.UUID, uuid.UUID, StaffRole]:
    try:
        payload = jwt.decode(
            token,
            settings.jwt_secret_key,
            algorithms=[settings.jwt_algorithm],
            options={"require": ["sub", "sid", "role", "typ", "exp"]},
        )
    except jwt.ExpiredSignatureError as exc:
        raise AppError(
            code="SESSION_EXPIRED",
            title="Session expired",
            detail="Your staff session has expired. Please sign in again.",
            status_code=401,
        ) from exc
    except jwt.PyJWTError as exc:
        raise AppError(
            code="UNAUTHORIZED",
            title="Invalid token",
            detail="Staff authentication credentials are invalid.",
            status_code=401,
        ) from exc

    if payload.get("typ") != "staff_access":
        raise AppError(
            code="UNAUTHORIZED",
            title="Invalid token",
            detail="Staff authentication credentials are invalid.",
            status_code=401,
        )
    role = str(payload.get("role", ""))
    if role not in ("support", "operations", "supervisor"):
        raise AppError(
            code="UNAUTHORIZED",
            title="Invalid role",
            detail="Staff authentication credentials are invalid.",
            status_code=401,
        )
    try:
        return (
            uuid.UUID(str(payload["sub"])),
            uuid.UUID(str(payload["sid"])),
            cast(StaffRole, role),
        )
    except (KeyError, ValueError) as exc:
        raise AppError(
            code="UNAUTHORIZED",
            title="Invalid token",
            detail="Staff authentication credentials are invalid.",
            status_code=401,
        ) from exc
