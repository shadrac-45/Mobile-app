from datetime import UTC, datetime

from sqlalchemy.orm import DeclarativeBase


class Base(DeclarativeBase):
    """Declarative base for all Nova Bank SQLAlchemy 2 ORM models."""


def utcnow() -> datetime:
    return datetime.now(UTC)
