import logging
import signal
import time
from datetime import UTC, datetime
from types import FrameType

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.database import SessionLocal
from app.db.models import Job

logging.basicConfig(
    level=logging.INFO,
    format="%(asctime)s %(levelname)s [nova-worker] %(message)s",
)
logger = logging.getLogger("nova.worker")

_running = True


def _handle_signal(signum: int, _frame: FrameType | None) -> None:
    global _running
    logger.info("Received signal %s; shutting down worker gracefully.", signum)
    _running = False


def process_one_job(db: Session) -> bool:
    """Claim and execute one due PENDING job using SELECT ... FOR UPDATE SKIP LOCKED."""
    now = datetime.now(UTC)
    stmt = (
        select(Job)
        .where(Job.status == "PENDING", Job.run_after <= now)
        .order_by(Job.run_after.asc())
        .with_for_update(skip_locked=True)
        .limit(1)
    )
    job = db.execute(stmt).scalar_one_or_none()
    if job is None:
        return False

    job.status = "PROCESSING"
    job.locked_at = now
    job.attempts += 1
    db.flush()

    try:
        logger.info("Executing job id=%s type=%s", job.id, job.job_type)
        # Job handlers (pending_check, reversal, notification) are wired in Phase 3.
        if job.job_type == "noop":
            job.status = "COMPLETED"
        else:
            job.status = "FAILED"
            job.last_error = f"Unhandled job_type: {job.job_type}"
        db.commit()
    except Exception as exc:  # pragma: no cover - defensive worker guard
        db.rollback()
        logger.exception("Job id=%s failed: %s", job.id, exc)
    return True


def run_worker_loop() -> None:
    settings = get_settings()
    signal.signal(signal.SIGTERM, _handle_signal)
    signal.signal(signal.SIGINT, _handle_signal)

    logger.info(
        "Worker started (poll_interval=%ss, env=%s).",
        settings.worker_poll_interval_seconds,
        settings.app_env,
    )
    while _running:
        db = SessionLocal()
        try:
            did_work = process_one_job(db)
        except Exception as exc:
            logger.warning("Worker poll cycle failed (will retry): %s", exc)
            did_work = False
        finally:
            db.close()

        if not did_work:
            time.sleep(settings.worker_poll_interval_seconds)

    logger.info("Worker stopped.")


if __name__ == "__main__":
    run_worker_loop()
