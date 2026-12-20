import uuid
from datetime import datetime
from typing import Any

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.modules.customers.models import User


class CustomerRepository:
    def get_by_id(self, db: Session, user_id: uuid.UUID) -> User | None:
        return db.get(User, user_id)

    def get_by_mobile(self, db: Session, mobile_number: str) -> User | None:
        stmt = select(User).where(User.mobile_number == mobile_number)
        return db.execute(stmt).scalar_one_or_none()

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
