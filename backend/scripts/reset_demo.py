"""One-command non-production demo reset.

Uses Alembic downgrade/upgrade (as table owner) so append-only and no-truncate
triggers remain fully enforced, then re-seeds via LedgerService as emberbank_app.

Run with:
    python -m scripts.reset_demo
"""

from __future__ import annotations

from pathlib import Path

from alembic import command
from alembic.config import Config

from app.core.config import get_settings
from app.core.database import SessionLocal
from scripts.seed import seed_database


def reset_demo_database() -> dict[str, object]:
    cfg = get_settings()
    if cfg.app_env.strip().lower() == "production":
        raise RuntimeError("Demo reset is forbidden when APP_ENV=production.")

    alembic_ini = Path(__file__).resolve().parent.parent / "alembic.ini"
    alembic_cfg = Config(str(alembic_ini))
    command.downgrade(alembic_cfg, "base")
    command.upgrade(alembic_cfg, "head")

    db = SessionLocal()
    try:
        return seed_database(db, cfg)
    finally:
        db.close()


def main() -> None:
    summary = reset_demo_database()
    print(f"Ember Bank demo reset complete: {summary}")


if __name__ == "__main__":
    main()
