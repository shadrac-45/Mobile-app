import uuid
from datetime import date

from sqlalchemy import select
from sqlalchemy.dialects.postgresql import insert as pg_insert
from sqlalchemy.orm import Session

from app.db.base import utcnow
from app.modules.limits.models import DailyUsageRollup, FeeLimitConfig


class LimitsRepository:
    def get_active_config(self, db: Session) -> FeeLimitConfig | None:
        stmt = (
            select(FeeLimitConfig)
            .where(FeeLimitConfig.is_active.is_(True))
            .order_by(FeeLimitConfig.version.desc())
            .limit(1)
        )
        return db.execute(stmt).scalar_one_or_none()

    def get_config_by_version(self, db: Session, version: int) -> FeeLimitConfig | None:
        stmt = select(FeeLimitConfig).where(FeeLimitConfig.version == version)
        return db.execute(stmt).scalar_one_or_none()

    def insert_config(
        self,
        db: Session,
        *,
        version: int,
        transfer_fee_tier1_pesewas: int,
        transfer_tier1_max_pesewas: int,
        transfer_fee_tier2_pesewas: int,
        bill_fee_pesewas: int,
        airtime_fee_pesewas: int,
        per_tx_limit_pesewas: int,
        daily_limit_pesewas: int,
        is_active: bool = True,
    ) -> FeeLimitConfig:
        cfg = FeeLimitConfig(
            id=uuid.uuid4(),
            version=version,
            is_active=is_active,
            transfer_fee_tier1_pesewas=transfer_fee_tier1_pesewas,
            transfer_tier1_max_pesewas=transfer_tier1_max_pesewas,
            transfer_fee_tier2_pesewas=transfer_fee_tier2_pesewas,
            bill_fee_pesewas=bill_fee_pesewas,
            airtime_fee_pesewas=airtime_fee_pesewas,
            per_tx_limit_pesewas=per_tx_limit_pesewas,
            daily_limit_pesewas=daily_limit_pesewas,
            effective_from=utcnow(),
        )
        db.add(cfg)
        db.flush()
        return cfg

    def get_daily_usage(
        self, db: Session, account_id: uuid.UUID, usage_date: date
    ) -> DailyUsageRollup | None:
        stmt = select(DailyUsageRollup).where(
            DailyUsageRollup.account_id == account_id,
            DailyUsageRollup.usage_date == usage_date,
        )
        return db.execute(stmt).scalar_one_or_none()

    def lock_or_create_daily_usage(
        self, db: Session, account_id: uuid.UUID, usage_date: date
    ) -> DailyUsageRollup:
        """Atomically ensure a rollup row exists, then lock it FOR UPDATE."""
        ins = (
            pg_insert(DailyUsageRollup)
            .values(
                id=uuid.uuid4(),
                account_id=account_id,
                usage_date=usage_date,
                total_debited_pesewas=0,
                updated_at=utcnow(),
            )
            .on_conflict_do_nothing(
                index_elements=["account_id", "usage_date"],
            )
        )
        db.execute(ins)
        stmt = (
            select(DailyUsageRollup)
            .where(
                DailyUsageRollup.account_id == account_id,
                DailyUsageRollup.usage_date == usage_date,
            )
            .with_for_update()
        )
        return db.execute(stmt).scalar_one()

    def set_daily_usage(
        self, db: Session, row: DailyUsageRollup, total_debited_pesewas: int
    ) -> DailyUsageRollup:
        row.total_debited_pesewas = total_debited_pesewas
        row.updated_at = utcnow()
        db.flush()
        return row
