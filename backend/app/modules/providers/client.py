from typing import Any

import httpx

from app.core.config import Settings, get_settings
from app.modules.providers.schemas import ProviderOutcomeStatus, ProviderResult


def _map_status(raw: str | None) -> ProviderOutcomeStatus:
    val = (raw or "").strip().upper()
    if val == "SUCCESSFUL":
        return "SUCCESSFUL"
    if val == "FAILED":
        return "FAILED"
    if val == "FAILED_AFTER_DEBIT":
        return "FAILED_AFTER_DEBIT"
    return "PENDING"


_SHARED_HTTP_CLIENT: httpx.Client | None = None


def _get_http_client(timeout_seconds: float) -> httpx.Client:
    global _SHARED_HTTP_CLIENT
    if _SHARED_HTTP_CLIENT is None:
        _SHARED_HTTP_CLIENT = httpx.Client(
            limits=httpx.Limits(max_connections=60, max_keepalive_connections=30),
            timeout=timeout_seconds,
        )
    return _SHARED_HTTP_CLIENT


class ProviderClient:
    """HTTP client for the standalone Ember Bank provider simulator.

    Timeouts, network errors, and 5xx responses ALWAYS map to PENDING
    so funds stay held until the outcome is definitively known.
    """

    def __init__(
        self,
        settings: Settings | None = None,
        *,
        timeout_seconds: float = 5.0,
    ) -> None:
        cfg = settings or get_settings()
        self._base_url = cfg.simulator_base_url.rstrip("/")
        self._timeout = timeout_seconds

    def submit_payment(
        self,
        *,
        reference: str,
        kind: str,
        amount_pesewas: int,
        fee_pesewas: int,
        currency: str,
        counterparty: str,
        scenario: str,
        auto_outcome: str | None = None,
    ) -> ProviderResult:
        url = f"{self._base_url}/provider/payments"
        payload: dict[str, Any] = {
            "reference": reference,
            "kind": kind,
            "amount_pesewas": amount_pesewas,
            "fee_pesewas": fee_pesewas,
            "currency": currency,
            "counterparty": counterparty,
            "scenario": scenario,
            "auto_outcome": auto_outcome,
        }
        try:
            res = _get_http_client(self._timeout).post(url, json=payload, timeout=self._timeout)
            if res.status_code >= 500:
                body = _safe_json(res)
                return ProviderResult(
                    status="PENDING",
                    provider_ref=_opt_str(body.get("provider_ref")),
                )
            if res.status_code >= 400:
                return ProviderResult(
                    status="FAILED",
                    failure_reason="Provider rejected the request payload.",
                )
            body = _safe_json(res)
            return ProviderResult(
                status=_map_status(_opt_str(body.get("status"))),
                provider_ref=_opt_str(body.get("provider_ref")),
                failure_reason=_opt_str(body.get("failure_reason")),
            )
        except (httpx.TimeoutException, httpx.RequestError):
            return ProviderResult(status="PENDING")

    def get_payment_status(self, reference: str) -> ProviderResult:
        url = f"{self._base_url}/provider/payments/{reference}"
        try:
            res = _get_http_client(self._timeout).get(url, timeout=self._timeout)
            if res.status_code == 404 or res.status_code >= 500:
                return ProviderResult(status="PENDING")
            if res.status_code >= 400:
                return ProviderResult(status="PENDING")
            body = _safe_json(res)
            return ProviderResult(
                status=_map_status(_opt_str(body.get("status"))),
                provider_ref=_opt_str(body.get("provider_ref")),
                failure_reason=_opt_str(body.get("failure_reason")),
            )
        except (httpx.TimeoutException, httpx.RequestError):
            return ProviderResult(status="PENDING")

    def list_settlements(self, *, include_all: bool = False) -> list[dict[str, Any]]:
        url = f"{self._base_url}/provider/settlements"
        res = _get_http_client(self._timeout).get(
            url,
            params={"include_all": str(include_all).lower()},
            timeout=self._timeout,
        )
        res.raise_for_status()
        body = _safe_json(res)
        items = body.get("items", [])
        return list(items) if isinstance(items, list) else []

    def reset(self) -> None:
        url = f"{self._base_url}/provider/reset"
        try:
            _get_http_client(self._timeout).post(url, timeout=self._timeout)
        except (httpx.TimeoutException, httpx.RequestError):
            return


def _safe_json(res: httpx.Response) -> dict[str, Any]:
    try:
        data = res.json()
        return data if isinstance(data, dict) else {}
    except ValueError:
        return {}


def _opt_str(val: Any) -> str | None:
    return str(val) if val is not None else None
