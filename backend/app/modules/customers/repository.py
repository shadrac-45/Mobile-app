import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import and_, or_, select
from sqlalchemy.orm import Session

from app.modules.customers.models import CustomerOnboardingProfile, User


class CustomerRepository:
    def get_by_id(self, db: Session, user_id: uuid.UUID) -> User | None:
        return db.get(User, user_id)

    def get_by_mobile(self, db: Session, mobile_number: str) -> User | None:
        stmt = select(User).where(User.mobile_number == mobile_number)
        return db.execute(stmt).scalar_one_or_none()

    def search_paginated(
        self,
        db: Session,
        *,
        query: str | None = None,
        cursor: tuple[datetime, uuid.UUID] | None = None,
        limit: int = 20,
    ) -> list[User]:
        stmt = select(User)
        if query:
            pattern = f"%{query.strip()}%"
            stmt = stmt.where(
                or_(
                    User.full_name.ilike(pattern),
                    User.mobile_number.ilike(pattern),
                    User.email.ilike(pattern),
                )
            )
        if cursor is not None:
            cursor_dt, cursor_id = cursor
            stmt = stmt.where(
                or_(
                    User.created_at < cursor_dt,
                    and_(User.created_at == cursor_dt, User.id < cursor_id),
                )
            )
        stmt = stmt.order_by(User.created_at.desc(), User.id.desc()).limit(limit + 1)
        return list(db.execute(stmt).scalars().all())

    def create(
        self,
        db: Session,
        *,
        full_name: str,
        mobile_number: str,
        email: str,
        region: str,
        consent_accepted: bool,
        consent_accepted_at: datetime,
        preferences: dict[str, Any] | None = None,
    ) -> User:
        user = User(
            full_name=full_name,
            mobile_number=mobile_number,
            email=email,
            region=region,
            consent_accepted=consent_accepted,
            consent_accepted_at=consent_accepted_at,
            preferences=preferences
            or {
                "theme": "light",
                "text_scale": "1",
                "reduce_transparency": False,
                "reduce_motion": False,
                "hide_balance_on_signin": False,
                "alerts_enabled": True,
            },
        )
        db.add(user)
        db.flush()
        return user

    def update_preferences(
        self, db: Session, user: User, updates: dict[str, Any]
    ) -> User:
        merged = dict(user.preferences or {})
        merged.update(updates)
        user.preferences = merged
        db.flush()
        return user

    def get_onboarding_profile(
        self, db: Session, user_id: uuid.UUID
    ) -> CustomerOnboardingProfile | None:
        return db.get(CustomerOnboardingProfile, user_id)

    def upsert_onboarding_profile(
        self,
        db: Session,
        *,
        user_id: uuid.UUID,
        values: dict[str, Any],
        now: datetime,
    ) -> CustomerOnboardingProfile:
        profile = db.get(CustomerOnboardingProfile, user_id)
        if profile is None:
            profile = CustomerOnboardingProfile(user_id=user_id, updated_at=now, **values)
            db.add(profile)
        else:
            for key, val in values.items():
                setattr(profile, key, val)
            profile.updated_at = now
        db.flush()
        return profile
