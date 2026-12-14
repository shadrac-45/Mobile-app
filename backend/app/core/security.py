import hashlib
import secrets

from argon2 import PasswordHasher, Type
from argon2.exceptions import VerifyMismatchError

# Explicit Argon2id parameters per OWASP recommendation (balanced for dev/CI & security)
_pin_hasher = PasswordHasher(
    time_cost=2,
    memory_cost=19456,
    parallelism=1,
    hash_len=32,
    salt_len=16,
    type=Type.ID,
)


def hash_secret(value: str) -> str:
    """Hash a 4-digit PIN or OTP code using Argon2id."""
    return str(_pin_hasher.hash(value))


def verify_secret(plain: str, hashed: str) -> bool:
    """Constant-time verification of a PIN or OTP against an Argon2id hash."""
    try:
        return bool(_pin_hasher.verify(hashed, plain))
    except VerifyMismatchError:
        return False


def generate_opaque_token(nbytes: int = 32) -> str:
    """Generate a CSPRNG opaque token (e.g., refresh token)."""
    return secrets.token_urlsafe(nbytes)


def generate_otp_code(length: int = 6) -> str:
    """Generate a CSPRNG numeric OTP code."""
    return "".join(str(secrets.randbelow(10)) for _ in range(length))


def sha256_hex(value: str) -> str:
    """Deterministic SHA-256 hex digest for indexing/storing high-entropy refresh tokens."""
    return hashlib.sha256(value.encode("utf-8")).hexdigest()
