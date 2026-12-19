import uuid
from datetime import date, datetime

from sqlalchemy import (
    BigInteger,
    Boolean,
    CheckConstraint,
    Date,
    DateTime,
    ForeignKey,
    Integer,
    UniqueConstraint,
)
from sqlalchemy.dialects.postgresql import UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base, utcnow


class FeeLimitConfig(Base):
    __tablename__ = "fee_limit_configs"
    __table_args__ = (
        CheckConstraint("version > 0", name="ck_fee_limit_configs_version_positive"),
        CheckConstraint("per_tx_limit_pesewas > 0", name="ck_fee_limit_per_tx_positive"),
        CheckConstraint("daily_limit_pesewas >= per_tx_limit_pesewas", name="ck_fee_limit_daily"),
    )

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    version: Mapped[int] = mapped_column(Integer, nullable=False, unique=True)
    is_active: Mapped[bool] = mapped_column(Boolean, nullable=False, default=True)
    transfer_fee_tier1_pesewas: Mapped[int] = mapped_column(BigInteger, nullable=False)
    transfer_tier1_max_pesewas: Mapped[int] = mapped_column(BigInteger, nullable=False)
    transfer_fee_tier2_pesewas: Mapped[int] = mapped_column(BigInteger, nullable=False)
    bill_fee_pesewas: Mapped[int] = mapped_column(BigInteger, nullable=False)
    airtime_fee_pesewas: Mapped[int] = mapped_column(BigInteger, nullable=False)
    per_tx_limit_pesewas: Mapped[int] = mapped_column(BigInteger, nullable=False)
    daily_limit_pesewas: Mapped[int] = mapped_column(BigInteger, nullable=False)
    effective_from: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow
    )


class DailyUsageRollup(Base):
    __tablename__ = "daily_usage_rollups"
    __table_args__ = (
        UniqueConstraint("account_id", "usage_date", name="uq_daily_usage_account_date"),
        CheckConstraint("total_debited_pesewas >= 0", name="ck_daily_usage_non_negative"),
    )

    id: Mapped[uuid.UUID] = mapped_column(UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    account_id: Mapped[uuid.UUID] = mapped_column(
        UUID(as_uuid=True), ForeignKey("accounts.id", ondelete="CASCADE"), nullable=False
    )
    usage_date: Mapped[date] = mapped_column(Date, nullable=False)
    total_debited_pesewas: Mapped[int] = mapped_column(BigInteger, nullable=False, default=0)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, default=utcnow
    )
