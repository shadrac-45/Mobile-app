import uuid
from datetime import datetime

from sqlalchemy import BigInteger, Boolean, CheckConstraint, DateTime, ForeignKey, String
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base, utcnow


class Account(Base):
    __tablename__ = "accounts"
    __table_args__ = (
        CheckConstraint("account_type IN ('EVERYDAY', 'SYSTEM')", name="ck_accounts_type"),
        CheckConstraint("status IN ('ACTIVE', 'FROZEN')", name="ck_accounts_status"),
    )

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID | None] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=True, index=True
    )
    account_number: Mapped[str] = mapped_column(String(32), nullable=False, unique=True, index=True)
    account_name: Mapped[str] = mapped_column(String(80), nullable=False)
    account_type: Mapped[str] = mapped_column(String(24), nullable=False, default="EVERYDAY")
    status: Mapped[str] = mapped_column(String(16), nullable=False, default="ACTIVE")
    currency: Mapped[str] = mapped_column(String(3), nullable=False, default="GHS")
    cached_posted_pesewas: Mapped[int] = mapped_column(BigInteger, nullable=False, default=0)
    cached_available_pesewas: Mapped[int] = mapped_column(BigInteger, nullable=False, default=0)
    frozen_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    freeze_reason: Mapped[str | None] = mapped_column(String(200), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow
    )


class VirtualCard(Base):
    """Architectural schema foundation for simulated virtual banking cards (Phase 3C).

    All spending limits are stored strictly in integer pesewas (`BIGINT`) with explicit
    currency (`GHS`), and no full PAN or CVV is stored at rest.
    """

    __tablename__ = "virtual_cards"
    __table_args__ = (
        CheckConstraint(
            "status IN ('ACTIVE', 'FROZEN', 'TERMINATED')",
            name="ck_virtual_cards_status",
        ),
        CheckConstraint(
            "per_tx_limit_pesewas > 0",
            name="ck_virtual_cards_per_tx_positive",
        ),
        CheckConstraint(
            "monthly_limit_pesewas >= per_tx_limit_pesewas",
            name="ck_virtual_cards_monthly_limit",
        ),
    )

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    user_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("users.id", ondelete="CASCADE"), nullable=False, index=True
    )
    account_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True),
        ForeignKey("accounts.id", ondelete="RESTRICT"),
        nullable=False,
        index=True,
    )
    card_last4: Mapped[str] = mapped_column(String(4), nullable=False)
    cardholder_name: Mapped[str] = mapped_column(String(120), nullable=False)
    scheme: Mapped[str] = mapped_column(String(24), nullable=False, default="VISA_SIMULATED")
    status: Mapped[str] = mapped_column(String(16), nullable=False, default="ACTIVE")
    currency: Mapped[str] = mapped_column(String(3), nullable=False, default="GHS")
    per_tx_limit_pesewas: Mapped[int] = mapped_column(BigInteger, nullable=False, default=200_000)
    monthly_limit_pesewas: Mapped[int] = mapped_column(
        BigInteger, nullable=False, default=1_000_000
    )
    online_enabled: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    international_enabled: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    frozen_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    created_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow
    )
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow, onupdate=utcnow
    )
