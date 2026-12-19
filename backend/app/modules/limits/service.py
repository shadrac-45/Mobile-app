import uuid
from datetime import UTC, date, datetime

from sqlalchemy.orm import Session

from app.core.errors import AppError
from app.modules.limits.models import FeeLimitConfig
from app.modules.limits.repository import LimitsRepository
from app.modules.limits.schemas import (
    DailyUsageDTO,
    FeeLimitConfigDTO,
    FeeQuoteCalculation,
    PaymentKind,
)

# Default versioned fee & limit values (integer pesewas; 1 GHS = 100 pesewas)
DEFAULT_TRANSFER_FEE_TIER1_PESEWAS = 100  # GH₵ 1.00
DEFAULT_TRANSFER_TIER1_MAX_PESEWAS = 50_000  # GH₵ 500.00
DEFAULT_TRANSFER_FEE_TIER2_PESEWAS = 250  # GH₵ 2.50
DEFAULT_BILL_FEE_PESEWAS = 200  # GH₵ 2.00
DEFAULT_AIRTIME_FEE_PESEWAS = 0  # Free
DEFAULT_PER_TX_LIMIT_PESEWAS = 500_000  # GH₵ 5,000.00
DEFAULT_DAILY_LIMIT_PESEWAS = 1_000_000  # GH₵ 10,000.00


def _require_positive_int(value: int) -> int:
    if isinstance(value, bool) or not isinstance(value, int) or value <= 0:
        raise AppError(
            code="INVALID_AMOUNT",
            title="Invalid amount",
            detail="Amount must be a positive integer in pesewas.",
            status_code=422,
        )
    return value


def _to_config_dto(cfg: FeeLimitConfig) -> FeeLimitConfigDTO:
    return FeeLimitConfigDTO(
        id=cfg.id,
        version=cfg.version,
        is_active=cfg.is_active,
        transfer_fee_tier1_pesewas=cfg.transfer_fee_tier1_pesewas,
        transfer_tier1_max_pesewas=cfg.transfer_tier1_max_pesewas,
        transfer_fee_tier2_pesewas=cfg.transfer_fee_tier2_pesewas,
        bill_fee_pesewas=cfg.bill_fee_pesewas,
        airtime_fee_pesewas=cfg.airtime_fee_pesewas,
        per_tx_limit_pesewas=cfg.per_tx_limit_pesewas,
        daily_limit_pesewas=cfg.daily_limit_pesewas,
        effective_from=cfg.effective_from,
    )


def _today_utc() -> date:
    return datetime.now(UTC).date()


class LimitsService:
    """Versioned server-side fee calculator and per-transaction / daily limit enforcer."""

    def __init__(self, repo: LimitsRepository | None = None) -> None:
        self._repo = repo or LimitsRepository()

    def ensure_default_config(self, db: Session) -> FeeLimitConfigDTO:
        existing = self._repo.get_config_by_version(db, 1)
        if existing is not None:
            return _to_config_dto(existing)
        created = self._repo.insert_config(
            db,
            version=1,
            transfer_fee_tier1_pesewas=DEFAULT_TRANSFER_FEE_TIER1_PESEWAS,
            transfer_tier1_max_pesewas=DEFAULT_TRANSFER_TIER1_MAX_PESEWAS,
            transfer_fee_tier2_pesewas=DEFAULT_TRANSFER_FEE_TIER2_PESEWAS,
            bill_fee_pesewas=DEFAULT_BILL_FEE_PESEWAS,
            airtime_fee_pesewas=DEFAULT_AIRTIME_FEE_PESEWAS,
            per_tx_limit_pesewas=DEFAULT_PER_TX_LIMIT_PESEWAS,
            daily_limit_pesewas=DEFAULT_DAILY_LIMIT_PESEWAS,
            is_active=True,
        )
        return _to_config_dto(created)

    def get_active_config(self, db: Session) -> FeeLimitConfigDTO:
        cfg = self._repo.get_active_config(db)
        if cfg is None:
            raise AppError(
                code="LIMIT_CONFIG_MISSING",
                title="Fee and limit configuration missing",
                detail="No active fee and limit configuration is available.",
                status_code=500,
            )
        return _to_config_dto(cfg)

    def calculate_fee_and_total(
        self,
        db: Session,
        *,
        kind: PaymentKind,
        amount_pesewas: int,
        currency: str = "GHS",
    ) -> FeeQuoteCalculation:
        _require_positive_int(amount_pesewas)
        cfg = self.get_active_config(db)

        if kind == "transfer":
            fee = (
                cfg.transfer_fee_tier1_pesewas
                if amount_pesewas <= cfg.transfer_tier1_max_pesewas
                else cfg.transfer_fee_tier2_pesewas
            )
        elif kind == "payment":
            fee = cfg.bill_fee_pesewas
        else:
            fee = cfg.airtime_fee_pesewas

        return FeeQuoteCalculation(
            kind=kind,
            config_version=cfg.version,
            amount_pesewas=amount_pesewas,
            fee_pesewas=fee,
            total_pesewas=amount_pesewas + fee,
            currency=currency,
        )

    def check_limits(
        self,
        db: Session,
        *,
        account_id: uuid.UUID,
        amount_pesewas: int,
        usage_date: date | None = None,
    ) -> DailyUsageDTO:
        _require_positive_int(amount_pesewas)
        cfg = self.get_active_config(db)
        day = usage_date or _today_utc()

        if amount_pesewas > cfg.per_tx_limit_pesewas:
            raise AppError(
                code="PER_TX_LIMIT_EXCEEDED",
                title="Transaction limit exceeded",
                detail="This amount is above your per-transaction limit.",
                status_code=422,
                extra={"per_tx_limit_pesewas": cfg.per_tx_limit_pesewas},
            )

        usage_row = self._repo.get_daily_usage(db, account_id, day)
        used = usage_row.total_debited_pesewas if usage_row is not None else 0
        if used + amount_pesewas > cfg.daily_limit_pesewas:
            raise AppError(
                code="DAILY_LIMIT_EXCEEDED",
                title="Daily limit exceeded",
                detail="This transaction would exceed your daily sending limit.",
                status_code=422,
                extra={
                    "daily_limit_pesewas": cfg.daily_limit_pesewas,
                    "used_today_pesewas": used,
                },
            )

        return DailyUsageDTO(
            account_id=account_id,
            usage_date=day,
            total_debited_pesewas=used,
            per_tx_limit_pesewas=cfg.per_tx_limit_pesewas,
            daily_limit_pesewas=cfg.daily_limit_pesewas,
            remaining_daily_pesewas=cfg.daily_limit_pesewas - used,
        )

    def reserve_daily_limit(
        self,
        db: Session,
        *,
        account_id: uuid.UUID,
        amount_pesewas: int,
        usage_date: date | None = None,
    ) -> DailyUsageDTO:
        """Atomically lock daily rollup row, enforce limits, and reserve usage."""
        _require_positive_int(amount_pesewas)
        cfg = self.get_active_config(db)
        day = usage_date or _today_utc()

        if amount_pesewas > cfg.per_tx_limit_pesewas:
            raise AppError(
                code="PER_TX_LIMIT_EXCEEDED",
                title="Transaction limit exceeded",
                detail="This amount is above your per-transaction limit.",
                status_code=422,
                extra={"per_tx_limit_pesewas": cfg.per_tx_limit_pesewas},
            )

        row = self._repo.lock_or_create_daily_usage(db, account_id, day)
        if row.total_debited_pesewas + amount_pesewas > cfg.daily_limit_pesewas:
            raise AppError(
                code="DAILY_LIMIT_EXCEEDED",
                title="Daily limit exceeded",
                detail="This transaction would exceed your daily sending limit.",
                status_code=422,
                extra={
                    "daily_limit_pesewas": cfg.daily_limit_pesewas,
                    "used_today_pesewas": row.total_debited_pesewas,
                },
            )

        new_total = row.total_debited_pesewas + amount_pesewas
        self._repo.set_daily_usage(db, row, new_total)
        return DailyUsageDTO(
            account_id=account_id,
            usage_date=day,
            total_debited_pesewas=new_total,
            per_tx_limit_pesewas=cfg.per_tx_limit_pesewas,
            daily_limit_pesewas=cfg.daily_limit_pesewas,
            remaining_daily_pesewas=cfg.daily_limit_pesewas - new_total,
        )

    def release_daily_limit(
        self,
        db: Session,
        *,
        account_id: uuid.UUID,
        amount_pesewas: int,
        usage_date: date | None = None,
    ) -> DailyUsageDTO:
        """Atomically release previously reserved daily usage (clamped at zero)."""
        _require_positive_int(amount_pesewas)
        cfg = self.get_active_config(db)
        day = usage_date or _today_utc()
        row = self._repo.lock_or_create_daily_usage(db, account_id, day)
        new_total = max(0, row.total_debited_pesewas - amount_pesewas)
        self._repo.set_daily_usage(db, row, new_total)
        return DailyUsageDTO(
            account_id=account_id,
            usage_date=day,
            total_debited_pesewas=new_total,
            per_tx_limit_pesewas=cfg.per_tx_limit_pesewas,
            daily_limit_pesewas=cfg.daily_limit_pesewas,
            remaining_daily_pesewas=cfg.daily_limit_pesewas - new_total,
        )
