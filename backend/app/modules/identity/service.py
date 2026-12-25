import uuid
from collections.abc import Callable
from datetime import UTC, datetime, timedelta

from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.config import Settings, get_settings
from app.core.database import SessionLocal
from app.core.errors import AppError
from app.modules.accounts.service import AccountService
from app.modules.audit.service import AuditService
from app.modules.customers.service import CustomerService
from app.modules.identity.crypto import (
    create_access_token,
    create_reset_token,
    decode_access_token,
    decode_reset_token,
    dummy_verify_pin,
    generate_account_number,
    generate_otp_code,
    generate_refresh_token,
    hash_otp,
    hash_pin,
    hash_refresh_token,
    normalize_mobile_number,
    validate_pin_strength,
    verify_otp,
    verify_pin,
)
from app.modules.identity.models import Device, OtpChallenge, SessionRecord
from app.modules.identity.repository import IdentityRepository
from app.modules.identity.schemas import (
    AuthenticatedPrincipal,
    AuthSuccessResponse,
    DeviceResponse,
    DevOtpInboxItem,
    OtpChallengeResponse,
    OtpPurpose,
    PinChangeRequest,
    PinResetConfirmRequest,
    PinResetRequest,
    PinResetTokenResponse,
    RefreshRequest,
    RegisterChallengeResponse,
    RegisterRequest,
    RegisterVerifyRequest,
    SignInRequest,
    StatusMessageResponse,
    TokenPairResponse,
    UpdateDeviceBiometricRequest,
    VerifyCodeRequest,
)
from app.modules.ledger.service import LedgerService
from app.modules.notifications.service import NotificationsService

OPENING_CREDIT_PESEWAS = 0  # DEC-009: new accounts open with GH₵ 0.00
OTP_TTL_SECONDS = 300
OTP_MAX_ATTEMPTS = 5
MAX_PIN_ATTEMPTS = 3
PIN_LOCKOUT_MINUTES = 15

RATE_LIMIT_REGISTER = (5, 300)
RATE_LIMIT_OTP_VERIFY = (10, 300)
RATE_LIMIT_SIGN_IN = (15, 300)
RATE_LIMIT_PIN_RESET = (5, 300)
RATE_LIMIT_PIN_CHANGE = (10, 300)

_UNIFORM_RESET_MESSAGE = (
    "If that mobile number is registered with Ember Bank, a verification code has been sent."
)


class IdentityService:
    def __init__(
        self,
        *,
        settings: Settings | None = None,
        repo: IdentityRepository | None = None,
        customers: CustomerService | None = None,
        accounts: AccountService | None = None,
        ledger: LedgerService | None = None,
        audit: AuditService | None = None,
        notifications: NotificationsService | None = None,
        session_factory: Callable[[], Session] = SessionLocal,
    ) -> None:
        self._settings = settings or get_settings()
        self._repo = repo or IdentityRepository()
        self._customers = customers or CustomerService()
        self._accounts = accounts or AccountService()
        self._ledger = ledger or LedgerService(account_service=self._accounts)
        self._audit = audit or AuditService()
        self._notifications = notifications or NotificationsService()
        self._session_factory = session_factory

    def _now(self) -> datetime:
        return datetime.now(UTC)

    # --- Rate limiting (committed independently so failed attempts count) ---
    def enforce_rate_limit(
        self, bucket_key: str, max_events: int, window_seconds: int
    ) -> None:
        self._enforce_rate_limit(bucket_key, max_events, window_seconds)

    def prune_expired_rate_limits(
        self, db: Session, *, older_than_seconds: int = 86_400
    ) -> int:
        cutoff = self._now() - timedelta(seconds=older_than_seconds)
        deleted = self._repo.delete_rate_limit_events_older_than(db, cutoff=cutoff)
        if deleted > 0:
            db.commit()
        return deleted

    def _enforce_rate_limit(
        self, bucket_key: str, max_events: int, window_seconds: int
    ) -> None:
        now = self._now()
        since = now - timedelta(seconds=window_seconds)
        with self._session_factory() as rl_db:
            self._repo.record_rate_limit_event(rl_db, bucket_key=bucket_key, now=now)
            rl_db.commit()
            count = self._repo.count_rate_limit_events(
                rl_db, bucket_key=bucket_key, since=since
            )
        if count > max_events:
            raise AppError(
                code="RATE_LIMITED",
                title="Too many requests",
                detail="Too many attempts. Please wait a moment and try again.",
                status_code=429,
                extra={"retry_after_seconds": window_seconds},
            )

    # --- Race-safe atomic 3-try PIN verifier ---
    def verify_pin_with_lockout(
        self,
        *,
        user_id: uuid.UUID,
        pin: str,
        invalid_code: str = "INVALID_CREDENTIALS",
        invalid_detail: str = "The mobile number or PIN is incorrect.",
    ) -> None:
        now = self._now()
        with self._session_factory() as pin_db:
            cred = self._repo.lock_credential_by_user_id(pin_db, user_id)
            if cred is None:
                dummy_verify_pin(pin, self._settings.pin_pepper)
                raise AppError(
                    code=invalid_code,
                    title="Invalid credentials",
                    detail=invalid_detail,
                    status_code=401,
                )

            if cred.locked_until is not None and cred.locked_until > now:
                remaining = int((cred.locked_until - now).total_seconds()) + 1
                raise AppError(
                    code="ACCOUNT_LOCKED",
                    title="Account temporarily locked",
                    detail=(
                        "Your account is locked after 3 incorrect PIN attempts. "
                        "Please reset your PIN or try again later."
                    ),
                    status_code=423,
                    extra={"locked_until": cred.locked_until.isoformat(), "retry_after": remaining},
                )

            # Lockout window elapsed: clear stale counter before evaluating new guess.
            if cred.locked_until is not None and cred.locked_until <= now:
                cred.failed_attempts = 0
                cred.locked_until = None

            if verify_pin(pin, cred.pin_hash, self._settings.pin_pepper):
                cred.failed_attempts = 0
                cred.locked_until = None
                pin_db.commit()
                return

            cred.failed_attempts += 1
            if cred.failed_attempts >= MAX_PIN_ATTEMPTS:
                cred.locked_until = now + timedelta(minutes=PIN_LOCKOUT_MINUTES)
                self._audit.record(
                    pin_db,
                    actor_type="CUSTOMER",
                    actor_id=user_id,
                    action="PIN_LOCKOUT_TRIGGERED",
                    resource_type="credential",
                    resource_id=str(user_id),
                    details={"failed_attempts": cred.failed_attempts},
                )
                locked_until_iso = cred.locked_until.isoformat()
                pin_db.commit()
                raise AppError(
                    code="ACCOUNT_LOCKED",
                    title="Account temporarily locked",
                    detail=(
                        "Your account has been locked after 3 incorrect PIN attempts. "
                        "Please reset your PIN or try again later."
                    ),
                    status_code=423,
                    extra={"locked_until": locked_until_iso},
                )

            attempts_remaining = MAX_PIN_ATTEMPTS - cred.failed_attempts
            self._audit.record(
                pin_db,
                actor_type="CUSTOMER",
                actor_id=user_id,
                action="PIN_VERIFY_FAILED",
                resource_type="credential",
                resource_id=str(user_id),
                details={"failed_attempts": cred.failed_attempts},
            )
            pin_db.commit()
            raise AppError(
                code=invalid_code,
                title="Invalid credentials",
                detail=invalid_detail,
                status_code=401,
                extra={"attempts_remaining": attempts_remaining},
            )

    # --- OTP creation & independent-commit verification ---
    def _issue_otp_challenge(
        self,
        db: Session,
        *,
        user_id: uuid.UUID | None,
        device_id: uuid.UUID | None = None,
        mobile_number: str,
        purpose: OtpPurpose,
        expose_in_dev_inbox: bool = True,
    ) -> tuple[OtpChallenge, int]:
        challenge_id = uuid.uuid4()
        code = generate_otp_code()
        now = self._now()
        expires_at = now + timedelta(seconds=OTP_TTL_SECONDS)
        dev_code = code if (self._settings.dev_tools_enabled and expose_in_dev_inbox) else None
        challenge = self._repo.create_otp_challenge(
            db,
            challenge_id=challenge_id,
            user_id=user_id,
            device_id=device_id,
            mobile_number=mobile_number,
            purpose=purpose,
            code_hash=hash_otp(challenge_id, code, self._settings.pin_pepper),
            dev_code_plaintext=dev_code,
            max_attempts=OTP_MAX_ATTEMPTS,
            expires_at=expires_at,
        )
        return challenge, OTP_TTL_SECONDS

    def _verify_and_consume_otp(
        self,
        *,
        challenge_id: uuid.UUID,
        otp_code: str,
        allowed_purposes: set[OtpPurpose],
        allow_already_consumed_for_register: bool = False,
    ) -> tuple[OtpPurpose, uuid.UUID | None, str, uuid.UUID | None]:
        now = self._now()
        with self._session_factory() as otp_db:
            challenge = self._repo.get_otp_challenge_for_update(otp_db, challenge_id)
            if challenge is None or challenge.purpose not in allowed_purposes:
                raise AppError(
                    code="OTP_INVALID",
                    title="Invalid verification code",
                    detail="The verification code is invalid.",
                    status_code=401,
                )

            if challenge.expires_at <= now:
                raise AppError(
                    code="OTP_EXPIRED",
                    title="Verification code expired",
                    detail="That code has expired. Please request a new one.",
                    status_code=410,
                )

            if challenge.consumed_at is not None:
                if (
                    allow_already_consumed_for_register
                    and challenge.purpose == "REGISTER"
                    and verify_otp(
                        challenge.id, otp_code, challenge.code_hash, self._settings.pin_pepper
                    )
                ):
                    purpose_typed: OtpPurpose = "REGISTER"
                    return (
                        purpose_typed,
                        challenge.user_id,
                        challenge.mobile_number,
                        challenge.device_id,
                    )
                raise AppError(
                    code="OTP_EXPIRED",
                    title="Verification code already used",
                    detail="That code has already been used. Please request a new one.",
                    status_code=410,
                )

            if challenge.attempts >= challenge.max_attempts:
                raise AppError(
                    code="OTP_ATTEMPTS_EXCEEDED",
                    title="Too many incorrect codes",
                    detail="Too many wrong codes entered. Please request a new code.",
                    status_code=429,
                )

            if not verify_otp(
                challenge.id, otp_code, challenge.code_hash, self._settings.pin_pepper
            ):
                challenge.attempts += 1
                exceeded = challenge.attempts >= challenge.max_attempts
                otp_db.commit()
                if exceeded:
                    raise AppError(
                        code="OTP_ATTEMPTS_EXCEEDED",
                        title="Too many incorrect codes",
                        detail="Too many wrong codes entered. Please request a new code.",
                        status_code=429,
                    )
                raise AppError(
                    code="OTP_INVALID",
                    title="Invalid verification code",
                    detail="The verification code is incorrect.",
                    status_code=401,
                    extra={"attempts_remaining": challenge.max_attempts - challenge.attempts},
                )

            challenge.consumed_at = now
            purpose_out = challenge.purpose
            user_id_out = challenge.user_id
            mobile_out = challenge.mobile_number
            device_id_out = challenge.device_id
            otp_db.commit()

        if purpose_out == "REGISTER":
            return "REGISTER", user_id_out, mobile_out, device_id_out
        if purpose_out == "DEVICE_BIND":
            return "DEVICE_BIND", user_id_out, mobile_out, device_id_out
        return "PIN_RESET", user_id_out, mobile_out, device_id_out

    def _issue_session_tokens(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        device_id: uuid.UUID,
        token_family_id: uuid.UUID | None = None,
    ) -> TokenPairResponse:
        now = self._now()
        raw_refresh = generate_refresh_token()
        session = self._repo.create_session(
            db,
            user_id=user_id,
            device_id=device_id,
            refresh_token_hash=hash_refresh_token(raw_refresh),
            token_family_id=token_family_id or uuid.uuid4(),
            expires_at=now + timedelta(days=self._settings.refresh_token_expire_days),
            now=now,
        )
        access_token, expires_in = create_access_token(
            user_id=user_id,
            session_id=session.id,
            device_id=device_id,
            settings=self._settings,
        )
        return TokenPairResponse(
            access_token=access_token,
            refresh_token=raw_refresh,
            expires_in=expires_in,
        )

    def _generate_unique_account_number(self, db: Session) -> str:
        for _ in range(20):
            candidate = generate_account_number()
            if self._accounts.get_by_account_number(db, candidate) is None:
                return candidate
        raise AppError(
            code="INTERNAL_SERVER_ERROR",
            title="Account creation failed",
            detail="Could not allocate a unique account number. Please try again.",
            status_code=500,
        )

    # --- Two-step Registration (DEC-005) ---
    def register(
        self, db: Session, payload: RegisterRequest, *, client_key: str = "global"
    ) -> RegisterChallengeResponse:
        if not payload.consent_accepted:
            raise AppError(
                code="VALIDATION_ERROR",
                title="Consent required",
                detail="Please accept the privacy notice and consent terms to continue.",
                status_code=422,
            )

        mobile = normalize_mobile_number(payload.mobile_number)
        validate_pin_strength(payload.pin)

        self._enforce_rate_limit(f"register:mobile:{mobile}", *RATE_LIMIT_REGISTER)
        self._enforce_rate_limit(f"register:client:{client_key}", 20, 300)

        now = self._now()
        # Hash PIN immediately with Argon2id + pepper; plaintext PIN is never persisted.
        pin_hash = hash_pin(payload.pin, self._settings.pin_pepper)
        existing_user = self._customers.get_by_mobile(db, mobile)
        is_shadow = existing_user is not None

        challenge, ttl_seconds = self._issue_otp_challenge(
            db,
            user_id=None,
            mobile_number=mobile,
            purpose="REGISTER",
            expose_in_dev_inbox=not is_shadow,
        )
        self._repo.create_pending_registration(
            db,
            otp_challenge_id=challenge.id,
            full_name=payload.full_name.strip(),
            mobile_number=mobile,
            region=payload.region.strip(),
            consent_accepted=True,
            consent_accepted_at=now,
            pin_hash=pin_hash,
            device_fingerprint=payload.device_fingerprint.strip(),
            device_name=payload.device_name.strip(),
            is_existing_user_shadow=is_shadow,
            expires_at=now + timedelta(seconds=ttl_seconds),
        )
        self._audit.record(
            db,
            actor_type="SYSTEM",
            actor_id=None,
            action="REGISTRATION_INITIATED",
            resource_type="pending_registration",
            resource_id=str(challenge.id),
            details={"is_shadow": is_shadow},
        )
        db.commit()
        return RegisterChallengeResponse(
            registration_challenge_id=challenge.id,
            otp_required=True,
            expires_in_seconds=ttl_seconds,
        )

    def verify_registration(
        self, db: Session, payload: RegisterVerifyRequest, *, client_key: str = "global"
    ) -> tuple[AuthSuccessResponse, bool]:
        self._enforce_rate_limit(
            f"otp_verify:challenge:{payload.challenge_id}", *RATE_LIMIT_OTP_VERIFY
        )
        self._enforce_rate_limit(f"otp_verify:client:{client_key}", 30, 300)

        self._verify_and_consume_otp(
            challenge_id=payload.challenge_id,
            otp_code=payload.otp_code,
            allowed_purposes={"REGISTER"},
            allow_already_consumed_for_register=True,
        )

        now = self._now()
        pending = self._repo.get_pending_registration_by_challenge_for_update(
            db, payload.challenge_id
        )
        if pending is None:
            raise AppError(
                code="OTP_INVALID",
                title="Invalid verification code",
                detail="The verification code is invalid.",
                status_code=401,
            )

        if pending.is_existing_user_shadow:
            pending.status = "REJECTED"
            db.commit()
            raise AppError(
                code="OTP_INVALID",
                title="Invalid verification code",
                detail="The verification code is invalid.",
                status_code=401,
            )

        # Safe idempotent retry: return existing user & account with no second credit.
        if pending.status == "COMPLETED" and pending.created_user_id is not None:
            device = self._repo.get_device_by_fingerprint(
                db, pending.created_user_id, pending.device_fingerprint
            )
            if device is None:
                device = self._repo.create_device(
                    db,
                    user_id=pending.created_user_id,
                    device_fingerprint=pending.device_fingerprint,
                    device_name=pending.device_name,
                    is_trusted=True,
                    now=now,
                )
            tokens = self._issue_session_tokens(
                db, user_id=pending.created_user_id, device_id=device.id
            )
            profile = self._customers.get_profile(db, pending.created_user_id)
            db.commit()
            return (
                AuthSuccessResponse(
                    access_token=tokens.access_token,
                    refresh_token=tokens.refresh_token,
                    expires_in=tokens.expires_in,
                    user=profile,
                ),
                False,
            )

        try:
            user = self._customers.create_customer(
                db,
                full_name=pending.full_name,
                mobile_number=pending.mobile_number,
                region=pending.region,
                consent_accepted=pending.consent_accepted,
                consent_accepted_at=pending.consent_accepted_at,
            )
            self._repo.create_credential(
                db,
                user_id=user.id,
                pin_hash=pending.pin_hash,
                now=now,
            )
            acct_number = self._generate_unique_account_number(db)
            self._accounts.create_account(
                db,
                user_id=user.id,
                account_number=acct_number,
                account_name="Everyday Account",
                account_type="EVERYDAY",
            )
            # DEC-009: new accounts open with a zero balance (no welcome credit journal).
            device = self._repo.create_device(
                db,
                user_id=user.id,
                device_fingerprint=pending.device_fingerprint,
                device_name=pending.device_name,
                is_trusted=True,
                now=now,
            )
            pending.status = "COMPLETED"
            pending.created_user_id = user.id
            pending.completed_at = now
            tokens = self._issue_session_tokens(db, user_id=user.id, device_id=device.id)
            profile = self._customers.get_profile(db, user.id)
            self._audit.record(
                db,
                actor_type="CUSTOMER",
                actor_id=user.id,
                action="REGISTRATION_COMPLETED",
                resource_type="user",
                resource_id=str(user.id),
                details={"opening_credit_pesewas": OPENING_CREDIT_PESEWAS},
            )
            db.commit()
        except IntegrityError as exc:
            db.rollback()
            raise AppError(
                code="OTP_INVALID",
                title="Invalid verification code",
                detail="The verification code is invalid.",
                status_code=401,
            ) from exc

        return (
            AuthSuccessResponse(
                access_token=tokens.access_token,
                refresh_token=tokens.refresh_token,
                expires_in=tokens.expires_in,
                user=profile,
            ),
            True,
        )

    # --- Sign-In & Device Binding ---
    def sign_in(
        self, db: Session, payload: SignInRequest, *, client_key: str = "global"
    ) -> AuthSuccessResponse | OtpChallengeResponse:
        mobile = normalize_mobile_number(payload.mobile_number)
        self._enforce_rate_limit(f"signin:mobile:{mobile}", *RATE_LIMIT_SIGN_IN)
        self._enforce_rate_limit(f"signin:client:{client_key}", 30, 300)

        user = self._customers.get_by_mobile(db, mobile)
        if user is None:
            dummy_verify_pin(payload.pin, self._settings.pin_pepper)
            raise AppError(
                code="INVALID_CREDENTIALS",
                title="Invalid credentials",
                detail="The mobile number or PIN is incorrect.",
                status_code=401,
            )

        self.verify_pin_with_lockout(user_id=user.id, pin=payload.pin)

        now = self._now()
        fp = payload.device_fingerprint.strip()
        device = self._repo.get_device_by_fingerprint(db, user.id, fp)
        if device is None:
            device = self._repo.create_device(
                db,
                user_id=user.id,
                device_fingerprint=fp,
                device_name=payload.device_name.strip(),
                is_trusted=False,
                now=now,
            )
        else:
            device.device_name = payload.device_name.strip()
            device.last_seen_at = now

        # New or previously revoked devices must complete OTP verification.
        if not device.is_trusted or device.revoked_at is not None:
            challenge, ttl_seconds = self._issue_otp_challenge(
                db,
                user_id=user.id,
                device_id=device.id,
                mobile_number=mobile,
                purpose="DEVICE_BIND",
            )
            self._audit.record(
                db,
                actor_type="CUSTOMER",
                actor_id=user.id,
                action="DEVICE_BIND_CHALLENGE_ISSUED",
                resource_type="device",
                resource_id=str(device.id),
                details={"challenge_id": str(challenge.id)},
            )
            db.commit()
            return OtpChallengeResponse(
                otp_required=True,
                challenge_id=challenge.id,
                purpose="DEVICE_BIND",
                expires_in_seconds=ttl_seconds,
            )

        tokens = self._issue_session_tokens(db, user_id=user.id, device_id=device.id)
        profile = self._customers.get_profile(db, user.id)
        self._audit.record(
            db,
            actor_type="CUSTOMER",
            actor_id=user.id,
            action="USER_SIGNED_IN",
            resource_type="device",
            resource_id=str(device.id),
        )
        db.commit()
        return AuthSuccessResponse(
            access_token=tokens.access_token,
            refresh_token=tokens.refresh_token,
            expires_in=tokens.expires_in,
            user=profile,
        )

    def verify_code(
        self, db: Session, payload: VerifyCodeRequest, *, client_key: str = "global"
    ) -> AuthSuccessResponse | PinResetTokenResponse:
        self._enforce_rate_limit(
            f"otp_verify:challenge:{payload.challenge_id}", *RATE_LIMIT_OTP_VERIFY
        )
        self._enforce_rate_limit(f"otp_verify:client:{client_key}", 30, 300)

        purpose, user_id, _mobile, challenge_device_id = self._verify_and_consume_otp(
            challenge_id=payload.challenge_id,
            otp_code=payload.otp_code,
            allowed_purposes={"DEVICE_BIND", "PIN_RESET"},
        )
        if user_id is None:
            raise AppError(
                code="OTP_INVALID",
                title="Invalid verification code",
                detail="The verification code is invalid.",
                status_code=401,
            )

        if purpose == "PIN_RESET":
            reset_token, expires_in = create_reset_token(
                user_id=user_id,
                challenge_id=payload.challenge_id,
                settings=self._settings,
            )
            self._audit.record(
                db,
                actor_type="CUSTOMER",
                actor_id=user_id,
                action="PIN_RESET_OTP_VERIFIED",
                resource_type="otp_challenge",
                resource_id=str(payload.challenge_id),
            )
            db.commit()
            return PinResetTokenResponse(reset_token=reset_token, expires_in=expires_in)

        # DEVICE_BIND: trust the exact device bound to this challenge.
        now = self._now()
        target_device: Device | None = None
        if challenge_device_id is not None:
            target_device = self._repo.get_device_for_user(db, user_id, challenge_device_id)
        if target_device is None:
            devices = self._repo.list_devices_for_user(db, user_id)
            target_device = next(
                (d for d in devices if not d.is_trusted and d.revoked_at is None),
                next(
                    (d for d in devices if not d.is_trusted or d.revoked_at is not None),
                    devices[0] if devices else None,
                ),
            )
        if target_device is None:
            raise AppError(
                code="NOT_FOUND",
                title="Device not found",
                detail="No device awaiting verification was found.",
                status_code=404,
            )
        target_device.is_trusted = True
        target_device.revoked_at = None
        target_device.last_seen_at = now
        tokens = self._issue_session_tokens(
            db, user_id=user_id, device_id=target_device.id
        )
        profile = self._customers.get_profile(db, user_id)
        if profile.preferences.alerts_enabled:
            self._notifications.create_alert(
                db,
                user_id=user_id,
                kind="new_device",
                category="login",
                severity="info",
                title=f"New device signed in: {target_device.device_name}",
                subtitle="Verified with one-time security code.",
            )
        self._audit.record(
            db,
            actor_type="CUSTOMER",
            actor_id=user_id,
            action="DEVICE_TRUSTED",
            resource_type="device",
            resource_id=str(target_device.id),
        )
        db.commit()
        return AuthSuccessResponse(
            access_token=tokens.access_token,
            refresh_token=tokens.refresh_token,
            expires_in=tokens.expires_in,
            user=profile,
        )

    # --- Token Refresh (single-use rotation + reuse family revocation) ---
    def refresh_session(
        self, db: Session, payload: RefreshRequest
    ) -> TokenPairResponse:
        now = self._now()
        token_hash = hash_refresh_token(payload.refresh_token)
        session = self._repo.get_session_by_refresh_hash_for_update(db, token_hash)
        if session is None:
            raise AppError(
                code="UNAUTHORIZED",
                title="Invalid refresh token",
                detail="Session could not be refreshed. Please sign in again.",
                status_code=401,
            )

        if session.revoked_at is not None:
            # Refresh token reuse detected -> revoke entire token family immediately.
            revoked_count = self._repo.revoke_session_family(
                db, session.token_family_id, now
            )
            self._audit.record(
                db,
                actor_type="CUSTOMER",
                actor_id=session.user_id,
                action="REFRESH_TOKEN_REUSE_DETECTED",
                resource_type="session",
                resource_id=str(session.id),
                details={
                    "token_family_id": str(session.token_family_id),
                    "revoked_count": revoked_count,
                },
            )
            db.commit()
            raise AppError(
                code="REFRESH_TOKEN_REUSED",
                title="Session revoked",
                detail="A previously used refresh token was detected. Please sign in again.",
                status_code=401,
            )

        inactive_seconds = (now - session.last_activity_at).total_seconds()
        if (
            session.expires_at <= now
            or inactive_seconds > self._settings.session_inactivity_timeout_seconds
        ):
            session.revoked_at = now
            db.commit()
            raise AppError(
                code="SESSION_EXPIRED",
                title="Session expired",
                detail="Your session has expired due to inactivity. Please sign in again.",
                status_code=401,
            )

        device = self._repo.get_device_by_id(db, session.device_id)
        if device is None or device.revoked_at is not None:
            self._repo.revoke_session_family(db, session.token_family_id, now)
            db.commit()
            raise AppError(
                code="SESSION_EXPIRED",
                title="Device revoked",
                detail="This device has been revoked. Please sign in again.",
                status_code=401,
            )

        session.revoked_at = now
        device.last_seen_at = now
        tokens = self._issue_session_tokens(
            db,
            user_id=session.user_id,
            device_id=session.device_id,
            token_family_id=session.token_family_id,
        )
        db.commit()
        return tokens

    # --- Sign-out ---
    def sign_out(
        self,
        db: Session,
        principal: AuthenticatedPrincipal,
        *,
        all_devices: bool = False,
    ) -> None:
        now = self._now()
        if all_devices:
            revoked = self._repo.revoke_all_sessions_for_user(db, principal.user_id, now)
        else:
            session = self._repo.get_session_by_id(db, principal.session_id)
            if session is not None:
                revoked = self._repo.revoke_session_family(
                    db, session.token_family_id, now
                )
            else:
                revoked = 0
        self._audit.record(
            db,
            actor_type="CUSTOMER",
            actor_id=principal.user_id,
            action="USER_SIGNED_OUT",
            resource_type="session",
            resource_id=str(principal.session_id),
            details={"all_devices": all_devices, "revoked_count": revoked},
        )
        db.commit()

    # --- PIN Reset (anti-enumeration) & Change ---
    def request_pin_reset(
        self, db: Session, payload: PinResetRequest, *, client_key: str = "global"
    ) -> StatusMessageResponse:
        mobile = normalize_mobile_number(payload.mobile_number)
        self._enforce_rate_limit(f"pin_reset:mobile:{mobile}", *RATE_LIMIT_PIN_RESET)
        self._enforce_rate_limit(f"pin_reset:client:{client_key}", 20, 300)

        user = self._customers.get_by_mobile(db, mobile)
        if user is not None:
            self._issue_otp_challenge(
                db,
                user_id=user.id,
                mobile_number=mobile,
                purpose="PIN_RESET",
            )
            self._audit.record(
                db,
                actor_type="CUSTOMER",
                actor_id=user.id,
                action="PIN_RESET_REQUESTED",
                resource_type="user",
                resource_id=str(user.id),
            )
            db.commit()
        return StatusMessageResponse(message=_UNIFORM_RESET_MESSAGE)

    def confirm_pin_reset(
        self, db: Session, payload: PinResetConfirmRequest
    ) -> StatusMessageResponse:
        user_id, challenge_id = decode_reset_token(payload.reset_token, self._settings)
        validate_pin_strength(payload.new_pin)

        now = self._now()
        challenge = self._repo.get_otp_challenge_for_update(db, challenge_id)
        cred = self._repo.lock_credential_by_user_id(db, user_id)
        if (
            challenge is None
            or challenge.purpose != "PIN_RESET"
            or challenge.user_id != user_id
            or challenge.consumed_at is None
            or cred is None
        ):
            raise AppError(
                code="UNAUTHORIZED",
                title="Invalid reset token",
                detail="PIN reset token is invalid.",
                status_code=401,
            )

        if cred.pin_updated_at >= challenge.consumed_at:
            raise AppError(
                code="OTP_EXPIRED",
                title="Reset token already used",
                detail="This reset token has already been used. Please request a new code.",
                status_code=410,
            )

        cred.pin_hash = hash_pin(payload.new_pin, self._settings.pin_pepper)
        cred.failed_attempts = 0
        cred.locked_until = None
        cred.pin_updated_at = now
        revoked = self._repo.revoke_all_sessions_for_user(db, user_id, now)
        self._audit.record(
            db,
            actor_type="CUSTOMER",
            actor_id=user_id,
            action="PIN_RESET_COMPLETED",
            resource_type="credential",
            resource_id=str(user_id),
            details={"revoked_sessions": revoked},
        )
        db.commit()
        return StatusMessageResponse(
            message="Your PIN has been reset. Please sign in with your new PIN."
        )

    def change_pin(
        self,
        db: Session,
        principal: AuthenticatedPrincipal,
        payload: PinChangeRequest,
    ) -> StatusMessageResponse:
        self._enforce_rate_limit(
            f"pin_change:user:{principal.user_id}", *RATE_LIMIT_PIN_CHANGE
        )
        validate_pin_strength(payload.new_pin)
        self.verify_pin_with_lockout(
            user_id=principal.user_id,
            pin=payload.current_pin,
            invalid_code="PIN_INVALID",
            invalid_detail="Your current PIN is incorrect.",
        )

        now = self._now()
        cred = self._repo.lock_credential_by_user_id(db, principal.user_id)
        if cred is None:
            raise AppError(
                code="NOT_FOUND",
                title="Credentials not found",
                detail="Unable to update PIN.",
                status_code=404,
            )
        cred.pin_hash = hash_pin(payload.new_pin, self._settings.pin_pepper)
        cred.pin_updated_at = now
        revoked = self._repo.revoke_all_sessions_for_user(
            db,
            principal.user_id,
            now,
            exclude_session_id=principal.session_id,
        )
        self._audit.record(
            db,
            actor_type="CUSTOMER",
            actor_id=principal.user_id,
            action="PIN_CHANGED",
            resource_type="credential",
            resource_id=str(principal.user_id),
            details={"revoked_other_sessions": revoked},
        )
        db.commit()
        return StatusMessageResponse(message="Your PIN has been updated.")

    def _to_device_response(
        self, d: Device, *, current_device_id: uuid.UUID
    ) -> DeviceResponse:
        return DeviceResponse(
            id=d.id,
            device_name=d.device_name,
            is_trusted=d.is_trusted,
            biometric_enabled=d.biometric_enabled,
            biometric_enrolled_at=d.biometric_enrolled_at,
            last_seen_at=d.last_seen_at,
            revoked_at=d.revoked_at,
            created_at=d.created_at,
            is_current=d.id == current_device_id,
        )

    # --- Devices ---
    def list_devices(
        self, db: Session, principal: AuthenticatedPrincipal
    ) -> list[DeviceResponse]:
        devices = self._repo.list_devices_for_user(db, principal.user_id)
        return [
            self._to_device_response(d, current_device_id=principal.device_id)
            for d in devices
        ]

    def update_current_device_biometric(
        self,
        db: Session,
        principal: AuthenticatedPrincipal,
        payload: UpdateDeviceBiometricRequest,
    ) -> DeviceResponse:
        device = self._repo.get_device_for_user(
            db, principal.user_id, principal.device_id
        )
        if device is None or device.revoked_at is not None:
            raise AppError(
                code="NOT_FOUND",
                title="Device not found",
                detail="Current device record was not found.",
                status_code=404,
            )
        now = self._now()
        device.biometric_enabled = payload.enabled
        device.biometric_enrolled_at = now if payload.enabled else None
        device.last_seen_at = now
        self._audit.record(
            db,
            actor_type="CUSTOMER",
            actor_id=principal.user_id,
            action="DEVICE_BIOMETRIC_UPDATED",
            resource_type="device",
            resource_id=str(device.id),
            details={"biometric_enabled": payload.enabled},
        )
        db.commit()
        return self._to_device_response(device, current_device_id=principal.device_id)

    def revoke_device(
        self,
        db: Session,
        principal: AuthenticatedPrincipal,
        device_id: uuid.UUID,
    ) -> None:
        device: Device | None = self._repo.get_device_for_user(
            db, principal.user_id, device_id
        )
        if device is None:
            raise AppError(
                code="NOT_FOUND",
                title="Device not found",
                detail="Device was not found.",
                status_code=404,
            )
        now = self._now()
        device.revoked_at = now
        device.is_trusted = False
        device.biometric_enabled = False
        device.biometric_enrolled_at = None
        revoked_sessions = self._repo.revoke_sessions_for_device(db, device.id, now)
        self._audit.record(
            db,
            actor_type="CUSTOMER",
            actor_id=principal.user_id,
            action="DEVICE_REVOKED",
            resource_type="device",
            resource_id=str(device.id),
            details={"revoked_sessions": revoked_sessions},
        )
        db.commit()

    # --- Bearer access token verification ---
    def authenticate_access_token(
        self, db: Session, token: str
    ) -> AuthenticatedPrincipal:
        user_id, session_id, device_id = decode_access_token(token, self._settings)
        now = self._now()
        session: SessionRecord | None = self._repo.get_session_by_id(db, session_id)
        if (
            session is None
            or session.user_id != user_id
            or session.device_id != device_id
            or session.revoked_at is not None
        ):
            raise AppError(
                code="SESSION_EXPIRED",
                title="Session revoked",
                detail="Your session is no longer active. Please sign in again.",
                status_code=401,
            )

        inactive_seconds = (now - session.last_activity_at).total_seconds()
        if (
            session.expires_at <= now
            or inactive_seconds > self._settings.session_inactivity_timeout_seconds
        ):
            session.revoked_at = now
            db.commit()
            raise AppError(
                code="SESSION_EXPIRED",
                title="Session expired",
                detail="Your session has expired due to inactivity. Please sign in again.",
                status_code=401,
            )

        device = self._repo.get_device_by_id(db, device_id)
        if device is None or device.revoked_at is not None:
            session.revoked_at = now
            db.commit()
            raise AppError(
                code="SESSION_EXPIRED",
                title="Device revoked",
                detail="This device has been revoked. Please sign in again.",
                status_code=401,
            )

        if inactive_seconds >= 60:
            session.last_activity_at = now
            device.last_seen_at = now
            db.commit()
        return AuthenticatedPrincipal(
            user_id=user_id,
            session_id=session_id,
            device_id=device_id,
        )

    # --- Dev-only OTP Inbox ---
    def list_dev_otp_inbox(
        self, db: Session, *, mobile_number: str | None = None
    ) -> list[DevOtpInboxItem]:
        if not self._settings.dev_tools_enabled:
            raise AppError(
                code="NOT_FOUND",
                title="Not found",
                detail="Endpoint is not available.",
                status_code=404,
            )
        normalized = normalize_mobile_number(mobile_number) if mobile_number else None
        rows = self._repo.list_dev_otps(db, mobile_number=normalized)
        return [
            DevOtpInboxItem(
                challenge_id=row.id,
                mobile_number=row.mobile_number,
                purpose=row.purpose,
                otp_code=row.dev_code_plaintext or "",
                expires_at=row.expires_at,
                consumed_at=row.consumed_at,
                created_at=row.created_at,
            )
            for row in rows
        ]
