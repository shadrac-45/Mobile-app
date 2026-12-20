import httpx
from fastapi import Depends, FastAPI, Request, Response
from fastapi.middleware.cors import CORSMiddleware
from sqlalchemy import text
from sqlalchemy.orm import Session

from app.core.config import Settings, get_settings, validate_production_safety
from app.core.database import get_db
from app.core.errors import AppError, register_error_handlers
from app.core.logging import configure_logging
from app.core.metrics import render_metrics
from app.core.middleware import RequestIdAndMetricsMiddleware
from app.modules.accounts.router import router as accounts_router
from app.modules.audit.router import router as audit_router
from app.modules.backoffice.router import router as backoffice_router
from app.modules.billing.router import router as billing_router
from app.modules.customers.router import router as customers_router
from app.modules.disputes.router import router as disputes_router
from app.modules.identity.router import router as identity_router
from app.modules.ledger.router import router as ledger_router
from app.modules.limits.router import router as limits_router
from app.modules.notifications.router import router as notifications_router
from app.modules.payments.router import router as payments_router
from app.modules.providers.router import router as providers_router
from app.modules.recipients.router import router as recipients_router


def _check_simulator(base_url: str) -> tuple[bool, str]:
    url = f"{base_url.rstrip('/')}/health"
    try:
        res = httpx.get(url, timeout=2.0)
        if res.status_code == 200:
            return True, "connected"
        return False, f"http_{res.status_code}"
    except Exception:
        return False, "unreachable"


def create_app(settings: Settings | None = None) -> FastAPI:
    cfg = settings or get_settings()
    validate_production_safety(cfg)
    configure_logging()

    app = FastAPI(
        title=cfg.app_name,
        version="0.1.0",
        docs_url="/docs" if cfg.dev_tools_enabled else None,
        redoc_url="/redoc" if cfg.dev_tools_enabled else None,
        openapi_url="/openapi.json",
    )
    app.state.settings = cfg

    app.add_middleware(RequestIdAndMetricsMiddleware)
    app.add_middleware(
        CORSMiddleware,
        allow_origins=cfg.cors_origin_list,
        allow_credentials=True,
        allow_methods=["*"],
        allow_headers=["*"],
    )
    register_error_handlers(app)

    @app.get("/health", tags=["operations"])
    def health() -> dict[str, str]:
        return {"status": "ok", "service": "api", "environment": cfg.app_env}

    @app.get("/ready", tags=["operations"])
    def ready(request: Request, db: Session = Depends(get_db)) -> dict[str, object]:
        checks: dict[str, str] = {}
        ok = True
        try:
            db.execute(text("SELECT 1"))
            checks["database"] = "connected"
        except Exception:
            checks["database"] = "unreachable"
            ok = False

        if ok:
            try:
                rev = db.execute(text("SELECT version_num FROM alembic_version LIMIT 1")).scalar()
                checks["migrations"] = str(rev) if rev else "missing"
                if not rev:
                    ok = False
            except Exception:
                checks["migrations"] = "unavailable"
                ok = False

        sim_ok, sim_status = _check_simulator(cfg.simulator_base_url)
        checks["simulator"] = sim_status
        if not sim_ok:
            ok = False

        if not ok:
            raise AppError(
                code="SERVICE_NOT_READY",
                title="Service not ready",
                detail="One or more required dependencies are not ready.",
                status_code=503,
                extra={"checks": checks},
            )
        return {
            "status": "ready",
            "checks": checks,
            "request_id": str(getattr(request.state, "request_id", "unknown")),
        }

    @app.get("/metrics", tags=["operations"])
    def metrics() -> Response:
        payload, content_type = render_metrics()
        return Response(content=payload, media_type=content_type)

    for router in (
        identity_router,
        customers_router,
        accounts_router,
        ledger_router,
        limits_router,
        recipients_router,
        billing_router,
        payments_router,
        disputes_router,
        notifications_router,
        backoffice_router,
        audit_router,
        providers_router,
    ):
        app.include_router(router, prefix="/v1")

    return app


app = create_app()
