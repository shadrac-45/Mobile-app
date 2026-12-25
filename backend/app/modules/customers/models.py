import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import Boolean, CheckConstraint, DateTime, ForeignKey, String
from sqlalchemy.dialects.postgresql import JSONB, UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base, utcnow


class User(Base):
    __tablename__ = "users"

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    full_name: Mapped[str] = mapped_column(String(120), nullable=False)
    mobile_number: Mapped[str] = mapped_column(String(20), nullable=False, unique=True, index=True)
    email: Mapped[str] = mapped_column(String(160), nullable=False)
    region: Mapped[str] = mapped_column(String(64), nullable=False)
    consent_accepted: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    consent_accepted_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow
    )
    preferences: Mapped[dict[str, Any]] = mapped_column(JSONB, nullable=False, default=dict)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow
    )


class CustomerOnboardingProfile(Base):
    """Act-843 data-minimised onboarding completion & preference summary.

    Stores non-sensitive simulated verification states and preferences only;
    never stores national ID numbers, document images, passwords, or security answers.
    """

    __tablename__ = "customer_onboarding_profiles"
    __table_args__ = (
        CheckConstraint(
            "onboarding_status IN ('BASIC', 'IN_PROGRESS', 'COMPLETED')",
            name="ck_onboarding_status",
        ),
        CheckConstraint(
            "kyc_status_simulated IN ('NOT_STARTED', 'PENDING', 'VERIFIED', 'UNSUCCESSFUL')",
            name="ck_onboarding_kyc_status",
        ),
    )

    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), primary_key=True
    )
    onboarding_status: Mapped[str] = mapped_column(String(24), nullable=False, default="BASIC")
    email_verified_simulated: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    phone_verified_simulated: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    kyc_status_simulated: Mapped[str] = mapped_column(
        String(24), nullable=False, default="NOT_STARTED"
    )
    id_document_type_simulated: Mapped[str | None] = mapped_column(String(32), nullable=True)
    employment_status: Mapped[str | None] = mapped_column(String(48), nullable=True)
    monthly_income_band: Mapped[str | None] = mapped_column(String(48), nullable=True)
    source_of_funds: Mapped[str | None] = mapped_column(String(48), nullable=True)
    account_purpose: Mapped[str | None] = mapped_column(String(64), nullable=True)
    preferred_account_label: Mapped[str | None] = mapped_column(String(48), nullable=True)
    communication_channel: Mapped[str] = mapped_column(
        String(32), nullable=False, default="in_app_and_sms"
    )
    security_questions_configured: Mapped[bool] = mapped_column(
        Boolean, nullable=False, default=False
    )
    terms_version: Mapped[str] = mapped_column(String(24), nullable=False, default="v1.1")
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow, onupdate=utcnow
    )
