import uuid
from datetime import datetime

from sqlalchemy import delete, func, select
from sqlalchemy.orm import Session

from app.modules.identity.models import (
    Credential,
    Device,
    OtpChallenge,
    PendingRegistration,
    RateLimitEvent,
    SessionRecord,
)


class IdentityRepository:
    # --- Credentials ---
    def get_credential_by_user_id(
        self, db: Session, user_id: uuid.UUID
    ) -> Credential | None:
        return db.get(Credential, user_id)

    def lock_credential_by_user_id(
        self, db: Session, user_id: uuid.UUID
    ) -> Credential | None:
        stmt = (
            select(Credential)
            .where(Credential.user_id == user_id)
            .with_for_update()
        )
        return db.execute(stmt).scalar_one_or_none()

    def create_credential(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        pin_hash: str,
        now: datetime,
    ) -> Credential:
        cred = Credential(
            user_id=user_id,
            pin_hash=pin_hash,
            failed_attempts=0,
            locked_until=None,
            pin_updated_at=now,
        )
        db.add(cred)
        db.flush()
        return cred

    # --- Devices ---
    def get_device_by_id(self, db: Session, device_id: uuid.UUID) -> Device | None:
        return db.get(Device, device_id)

    def get_device_for_user(
        self, db: Session, user_id: uuid.UUID, device_id: uuid.UUID
    ) -> Device | None:
        stmt = select(Device).where(Device.id == device_id, Device.user_id == user_id)
        return db.execute(stmt).scalar_one_or_none()

    def get_device_by_fingerprint(
        self, db: Session, user_id: uuid.UUID, device_fingerprint: str
    ) -> Device | None:
        stmt = select(Device).where(
            Device.user_id == user_id,
            Device.device_fingerprint == device_fingerprint,
        )
        return db.execute(stmt).scalar_one_or_none()

    def list_devices_for_user(self, db: Session, user_id: uuid.UUID) -> list[Device]:
        stmt = (
            select(Device)
            .where(Device.user_id == user_id)
            .order_by(Device.last_seen_at.desc(), Device.created_at.desc())
        )
        return list(db.execute(stmt).scalars().all())

    def create_device(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        device_fingerprint: str,
        device_name: str,
        is_trusted: bool,
        now: datetime,
    ) -> Device:
        device = Device(
            user_id=user_id,
            device_fingerprint=device_fingerprint,
            device_name=device_name,
            is_trusted=is_trusted,
            last_seen_at=now,
        )
        db.add(device)
        db.flush()
        return device

    # --- Sessions ---
    def get_session_by_id(
        self, db: Session, session_id: uuid.UUID
    ) -> SessionRecord | None:
        return db.get(SessionRecord, session_id)

    def get_session_by_refresh_hash_for_update(
        self, db: Session, refresh_token_hash: str
    ) -> SessionRecord | None:
        stmt = (
            select(SessionRecord)
            .where(SessionRecord.refresh_token_hash == refresh_token_hash)
            .with_for_update()
        )
        return db.execute(stmt).scalar_one_or_none()

    def create_session(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        device_id: uuid.UUID,
        refresh_token_hash: str,
        token_family_id: uuid.UUID,
        expires_at: datetime,
        now: datetime,
    ) -> SessionRecord:
        session = SessionRecord(
            user_id=user_id,
            device_id=device_id,
            refresh_token_hash=refresh_token_hash,
            token_family_id=token_family_id,
            expires_at=expires_at,
            last_activity_at=now,
        )
        db.add(session)
        db.flush()
        return session

    def revoke_session_family(
        self, db: Session, token_family_id: uuid.UUID, now: datetime
    ) -> int:
        stmt = select(SessionRecord).where(
            SessionRecord.token_family_id == token_family_id,
            SessionRecord.revoked_at.is_(None),
        )
        rows = list(db.execute(stmt).scalars().all())
        for row in rows:
            row.revoked_at = now
        db.flush()
        return len(rows)

    def revoke_all_sessions_for_user(
        self,
        db: Session,
        user_id: uuid.UUID,
        now: datetime,
        *,
        exclude_session_id: uuid.UUID | None = None,
    ) -> int:
        stmt = select(SessionRecord).where(
            SessionRecord.user_id == user_id,
            SessionRecord.revoked_at.is_(None),
        )
        if exclude_session_id is not None:
            stmt = stmt.where(SessionRecord.id != exclude_session_id)
        rows = list(db.execute(stmt).scalars().all())
        for row in rows:
            row.revoked_at = now
        db.flush()
        return len(rows)

    def revoke_sessions_for_device(
        self, db: Session, device_id: uuid.UUID, now: datetime
    ) -> int:
        stmt = select(SessionRecord).where(
            SessionRecord.device_id == device_id,
            SessionRecord.revoked_at.is_(None),
        )
        rows = list(db.execute(stmt).scalars().all())
        for row in rows:
            row.revoked_at = now
        db.flush()
        return len(rows)

    # --- OTP Challenges ---
    def create_otp_challenge(
        self,
        db: Session,
        *,
        challenge_id: uuid.UUID,
        user_id: uuid.UUID | None,
        device_id: uuid.UUID | None = None,
        mobile_number: str,
        purpose: str,
        code_hash: str,
        dev_code_plaintext: str | None,
        max_attempts: int,
        expires_at: datetime,
    ) -> OtpChallenge:
        challenge = OtpChallenge(
            id=challenge_id,
            user_id=user_id,
            device_id=device_id,
            mobile_number=mobile_number,
            purpose=purpose,
            code_hash=code_hash,
            dev_code_plaintext=dev_code_plaintext,
            attempts=0,
            max_attempts=max_attempts,
            expires_at=expires_at,
        )
        db.add(challenge)
        db.flush()
        return challenge

    def get_otp_challenge_for_update(
        self, db: Session, challenge_id: uuid.UUID
    ) -> OtpChallenge | None:
        stmt = (
            select(OtpChallenge)
            .where(OtpChallenge.id == challenge_id)
            .with_for_update()
        )
        return db.execute(stmt).scalar_one_or_none()

    def get_otp_challenge(
        self, db: Session, challenge_id: uuid.UUID
    ) -> OtpChallenge | None:
        return db.get(OtpChallenge, challenge_id)

    def list_dev_otps(
        self,
        db: Session,
        *,
        mobile_number: str | None = None,
        limit: int = 50,
    ) -> list[OtpChallenge]:
        stmt = select(OtpChallenge).where(OtpChallenge.dev_code_plaintext.is_not(None))
        if mobile_number is not None:
            stmt = stmt.where(OtpChallenge.mobile_number == mobile_number)
        stmt = stmt.order_by(OtpChallenge.created_at.desc()).limit(limit)
        return list(db.execute(stmt).scalars().all())

    # --- Pending Registrations ---
    def create_pending_registration(
        self,
        db: Session,
        *,
        otp_challenge_id: uuid.UUID,
        full_name: str,
        mobile_number: str,
        region: str,
        consent_accepted: bool,
        consent_accepted_at: datetime,
        pin_hash: str,
        device_fingerprint: str,
        device_name: str,
        is_existing_user_shadow: bool,
        expires_at: datetime,
    ) -> PendingRegistration:
        pending = PendingRegistration(
            otp_challenge_id=otp_challenge_id,
            full_name=full_name,
            mobile_number=mobile_number,
            region=region,
            consent_accepted=consent_accepted,
            consent_accepted_at=consent_accepted_at,
            pin_hash=pin_hash,
            device_fingerprint=device_fingerprint,
            device_name=device_name,
            is_existing_user_shadow=is_existing_user_shadow,
            status="PENDING",
            expires_at=expires_at,
        )
        db.add(pending)
        db.flush()
        return pending

    def get_pending_registration_by_challenge_for_update(
        self, db: Session, challenge_id: uuid.UUID
    ) -> PendingRegistration | None:
        stmt = (
            select(PendingRegistration)
            .where(PendingRegistration.otp_challenge_id == challenge_id)
            .with_for_update()
        )
        return db.execute(stmt).scalar_one_or_none()

    # --- Rate Limits ---
    def count_rate_limit_events(
        self, db: Session, *, bucket_key: str, since: datetime
    ) -> int:
        stmt = select(func.count(RateLimitEvent.id)).where(
            RateLimitEvent.bucket_key == bucket_key,
            RateLimitEvent.created_at >= since,
        )
        count = db.execute(stmt).scalar_one()
        return int(count)

    def record_rate_limit_event(
        self, db: Session, *, bucket_key: str, now: datetime
    ) -> None:
        db.add(RateLimitEvent(bucket_key=bucket_key, created_at=now))
        db.flush()

    def delete_rate_limit_events_older_than(
        self, db: Session, *, cutoff: datetime
    ) -> int:
        stmt = (
            delete(RateLimitEvent)
            .where(RateLimitEvent.created_at < cutoff)
            .returning(RateLimitEvent.id)
        )
        deleted_ids = list(db.execute(stmt).scalars().all())
        db.flush()
        return len(deleted_ids)
