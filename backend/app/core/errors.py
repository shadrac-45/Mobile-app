import logging
from typing import Any

from fastapi import FastAPI, Request
from fastapi.exceptions import RequestValidationError
from fastapi.responses import JSONResponse
from sqlalchemy.exc import InterfaceError, OperationalError
from starlette.exceptions import HTTPException as StarletteHTTPException

PROBLEM_MEDIA_TYPE = "application/problem+json"
ERROR_TYPE_BASE = "https://emberbank.demo/errors/"
logger = logging.getLogger("emberbank.errors")


class AppError(Exception):
    def __init__(
        self,
        *,
        code: str,
        title: str,
        detail: str,
        status_code: int = 400,
        error_type_slug: str | None = None,
        extra: dict[str, Any] | None = None,
    ) -> None:
        super().__init__(detail)
        self.code = code
        self.title = title
        self.detail = detail
        self.status_code = status_code
        self.error_type_slug = error_type_slug or code.lower().replace("_", "-")
        self.extra = extra


def _request_id(request: Request) -> str:
    return str(getattr(request.state, "request_id", "unknown"))


def build_problem_response(
    *,
    request: Request,
    status_code: int,
    code: str,
    title: str,
    detail: str,
    error_type_slug: str | None = None,
    extra: dict[str, Any] | None = None,
) -> JSONResponse:
    slug = error_type_slug or code.lower().replace("_", "-")
    body: dict[str, Any] = {
        "type": f"{ERROR_TYPE_BASE}{slug}",
        "title": title,
        "status": status_code,
        "detail": detail,
        "instance": str(request.url.path),
        "code": code,
        "request_id": _request_id(request),
    }
    if extra:
        body.update(extra)
    return JSONResponse(
        status_code=status_code,
        content=body,
        media_type=PROBLEM_MEDIA_TYPE,
    )


def register_error_handlers(app: FastAPI) -> None:
    @app.exception_handler(AppError)
    async def handle_app_error(request: Request, exc: AppError) -> JSONResponse:
        return build_problem_response(
            request=request,
            status_code=exc.status_code,
            code=exc.code,
            title=exc.title,
            detail=exc.detail,
            error_type_slug=exc.error_type_slug,
            extra=exc.extra,
        )

    @app.exception_handler(RequestValidationError)
    async def handle_validation_error(
        request: Request, exc: RequestValidationError
    ) -> JSONResponse:
        fields = [
            ".".join(str(part) for part in err["loc"]) for err in exc.errors()
        ]
        return build_problem_response(
            request=request,
            status_code=422,
            code="VALIDATION_ERROR",
            title="Validation error",
            detail="Please check your input and try again.",
            error_type_slug="validation-error",
            extra={"invalid_fields": fields},
        )

    @app.exception_handler(StarletteHTTPException)
    async def handle_http_error(
        request: Request, exc: StarletteHTTPException
    ) -> JSONResponse:
        title_map = {
            401: "Unauthorized",
            403: "Forbidden",
            404: "Not found",
            405: "Method not allowed",
        }
        code_map = {
            401: "UNAUTHORIZED",
            403: "FORBIDDEN",
            404: "NOT_FOUND",
            405: "METHOD_NOT_ALLOWED",
        }
        return build_problem_response(
            request=request,
            status_code=exc.status_code,
            code=code_map.get(exc.status_code, f"HTTP_{exc.status_code}"),
            title=title_map.get(exc.status_code, "Request failed"),
            detail=str(exc.detail),
        )

    @app.exception_handler(OperationalError)
    async def handle_db_operational_error(
        request: Request, _exc: OperationalError
    ) -> JSONResponse:
        logger.error(
            "database operational error",
            extra={"path": str(request.url.path), "method": request.method},
        )
        return build_problem_response(
            request=request,
            status_code=503,
            code="SERVICE_UNAVAILABLE",
            title="Service temporarily unavailable",
            detail="The banking database is temporarily unavailable. Please try again shortly.",
            error_type_slug="service-unavailable",
        )

    @app.exception_handler(InterfaceError)
    async def handle_db_interface_error(
        request: Request, _exc: InterfaceError
    ) -> JSONResponse:
        logger.error(
            "database interface error",
            extra={"path": str(request.url.path), "method": request.method},
        )
        return build_problem_response(
            request=request,
            status_code=503,
            code="SERVICE_UNAVAILABLE",
            title="Service temporarily unavailable",
            detail="The banking database is temporarily unavailable. Please try again shortly.",
            error_type_slug="service-unavailable",
        )

    @app.exception_handler(Exception)
    async def handle_unexpected_error(
        request: Request, _exc: Exception
    ) -> JSONResponse:
        logger.exception(
            "unhandled server exception",
            extra={"path": str(request.url.path), "method": request.method},
        )
        return build_problem_response(
            request=request,
            status_code=500,
            code="INTERNAL_SERVER_ERROR",
            title="Internal server error",
            detail="Something went wrong on our side. Please try again.",
            error_type_slug="internal-server-error",
        )
