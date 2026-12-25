import logging
import signal
import time
from pathlib import Path
from types import FrameType

from sqlalchemy import text

from app.core.config import get_settings, validate_production_safety
from app.core.database import SessionLocal
from app.core.logging import configure_logging
from app.modules.identity.service import IdentityService
from app.modules.payments.service import PaymentService

logger = logging.getLogger("emberbank.worker")
_running = True


def _handle_signal(signum: int, _frame: FrameType | None) -> None:
    global _running
    logger.info("shutdown signal received", extra={"signal": signum})
    _running = False


def _touch_heartbeat(path: str) -> None:
    hb = Path(path)
    hb.parent.mkdir(parents=True, exist_ok=True)
    hb.write_text(str(time.time()), encoding="utf-8")


def poll_once(heartbeat_path: str) -> bool:
    """Verify DB connectivity, process outbox/jobs/escalations, and update heartbeat."""
    settings = get_settings()
    db = SessionLocal()
    try:
        db.execute(text("SELECT 1"))
        service = PaymentService(settings=settings)
        outbox_count = service.process_outbox_batch(db)
        jobs_count = service.process_jobs_batch(db)
        escalated_count = service.escalate_stuck_pending_transactions(db)
        IdentityService(settings=settings).prune_expired_rate_limits(db)
        if outbox_count or jobs_count or escalated_count:
            logger.info(
                "worker batch complete",
                extra={
                    "outbox_published": outbox_count,
                    "jobs_processed": jobs_count,
                    "escalations_created": escalated_count,
                },
            )
        _touch_heartbeat(heartbeat_path)
        return True
    except Exception:
        logger.exception("worker poll cycle failed")
        return False
    finally:
        db.close()


def run_worker_loop() -> None:
    settings = get_settings()
    validate_production_safety(settings)
    configure_logging()

    signal.signal(signal.SIGTERM, _handle_signal)
    signal.signal(signal.SIGINT, _handle_signal)

    logger.info(
        "worker started",
        extra={
            "poll_interval_seconds": settings.worker_poll_interval_seconds,
            "environment": settings.app_env,
        },
    )
    while _running:
        poll_once(settings.worker_heartbeat_path)
        time.sleep(settings.worker_poll_interval_seconds)

    logger.info("worker stopped")


if __name__ == "__main__":
    run_worker_loop()
