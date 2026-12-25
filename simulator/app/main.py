from __future__ import annotations

import hashlib
import hmac
import json
import os
import threading
import time
import urllib.error
import urllib.request
import uuid
from datetime import UTC, datetime
from typing import Any, Literal

from fastapi import FastAPI, HTTPException, Query
from fastapi.responses import JSONResponse
from pydantic import BaseModel, Field

app = FastAPI(title="Ember Bank Provider Simulator", version="0.2.0")

WEBHOOK_SECRET = os.environ.get(
    "WEBHOOK_SECRET", "dev-only-change-me-32-bytes-minimum-webhook-secret"
)
API_WEBHOOK_URL = os.environ.get(
    "API_WEBHOOK_URL", "http://api:8000/v1/webhooks/provider"
)

ProviderStatus = Literal["PROCESSING", "SUCCESSFUL", "FAILED", "FAILED_AFTER_DEBIT"]

_lock = threading.Lock()
_records: dict[str, dict[str, Any]] = {}


class PaymentSubmitRequest(BaseModel):
    reference: str = Field(min_length=3, max_length=64)
    kind: Literal["transfer", "payment", "purchase"]
    amount_pesewas: int = Field(gt=0)
    fee_pesewas: int = Field(ge=0)
    currency: str = Field(default="GHS", min_length=3, max_length=3)
    counterparty: str = Field(default="Demo Counterparty", max_length=120)
    scenario: str = Field(default="auto", max_length=48)
    auto_outcome: str | None = Field(default=None, max_length=48)
    delay_ms: int = Field(default=0, ge=0, le=5000)


class ResolvePaymentRequest(BaseModel):
    status: Literal["SUCCESSFUL", "FAILED", "FAILED_AFTER_DEBIT"]
    failure_reason: str | None = None
    send_webhook: bool = False
    duplicate_webhook: bool = False
    out_of_order_webhook: bool = False


def _now_iso() -> str:
    return datetime.now(UTC).isoformat()


def _sign_webhook(secret: str, timestamp: str, raw_body: bytes) -> str:
    signed_payload = f"{timestamp}.".encode() + raw_body
    digest = hmac.new(secret.encode("utf-8"), signed_payload, hashlib.sha256).hexdigest()
    return f"sha256={digest}"


def _send_webhook_http(payload: dict[str, Any], event_id: str) -> None:
    raw_body = json.dumps(payload, separators=(",", ":")).encode("utf-8")
    ts = str(int(time.time()))
    sig = _sign_webhook(WEBHOOK_SECRET, ts, raw_body)
    req = urllib.request.Request(
        API_WEBHOOK_URL,
        data=raw_body,
        method="POST",
        headers={
            "Content-Type": "application/json",
            "X-Provider-Timestamp": ts,
            "X-Provider-Event-Id": event_id,
            "X-Provider-Signature": sig,
        },
    )
    try:
        with urllib.request.urlopen(req, timeout=5.0) as resp:  # noqa: S310
            resp.read()
    except (urllib.error.URLError, TimeoutError, OSError):
        pass


def _dispatch_webhooks_async(
    record: dict[str, Any],
    *,
    duplicate: bool = False,
    out_of_order: bool = False,
) -> None:
    def _worker() -> None:
        base_payload = {
            "reference": record["reference"],
            "provider_ref": record["provider_ref"],
            "status": record["status"],
            "amount_pesewas": record["amount_pesewas"],
            "fee_pesewas": record["fee_pesewas"],
            "currency": record["currency"],
            "failure_reason": record["failure_reason"],
            "occurred_at": _now_iso(),
        }
        event_id = f"evt-{uuid.uuid4().hex}"
        _send_webhook_http(base_payload, event_id)
        if duplicate:
            # Deliver the exact same event_id a second time.
            _send_webhook_http(base_payload, event_id)
        if out_of_order:
            # Deliver a stale PROCESSING event after the terminal event.
            stale_payload = dict(base_payload, status="PROCESSING", failure_reason=None)
            _send_webhook_http(stale_payload, f"evt-stale-{uuid.uuid4().hex}")

    thread = threading.Thread(target=_worker, daemon=True)
    thread.start()


@app.get("/health", tags=["operations"])
def health() -> dict[str, str]:
    return {"status": "ok", "service": "simulator"}


@app.post("/provider/payments", tags=["provider"])
def submit_payment(payload: PaymentSubmitRequest) -> JSONResponse:
    if payload.delay_ms > 0:
        time.sleep(payload.delay_ms / 1000.0)

    scenario = payload.scenario.strip().lower()
    if scenario == "auto":
        effective = (payload.auto_outcome or "success").strip().lower()
    else:
        effective = scenario

    with _lock:
        existing = _records.get(payload.reference)
        if existing is not None:
            return JSONResponse(status_code=200, content=existing)

        provider_ref = f"SIM-{uuid.uuid4().hex[:12].upper()}"
        failure_reason: str | None = None
        http_status = 200
        status: ProviderStatus = "SUCCESSFUL"
        money_deducted = True
        fire_dup = False
        fire_ooo = False

        if effective in {"decline", "failed", "failed_not_deducted"}:
            status = "FAILED"
            money_deducted = False
            failure_reason = "Provider declined the request before debit."
        elif effective in {"weak_connection", "pending"}:
            status = "PROCESSING"
            money_deducted = False
        elif effective == "timeout":
            status = "PROCESSING"
            money_deducted = False
            http_status = 504
        elif effective == "network_down":
            status = "PROCESSING"
            money_deducted = False
            http_status = 503
        elif effective in {"reversal", "failed_after_debit"}:
            status = "FAILED_AFTER_DEBIT"
            money_deducted = True
            failure_reason = "Provider failed after debit; reversal required."
        elif effective == "duplicate_webhook":
            status = "SUCCESSFUL"
            money_deducted = True
            fire_dup = True
        elif effective == "out_of_order_webhook":
            status = "SUCCESSFUL"
            money_deducted = True
            fire_ooo = True
        else:
            status = "SUCCESSFUL"
            money_deducted = True

        record: dict[str, Any] = {
            "reference": payload.reference,
            "provider_ref": provider_ref,
            "kind": payload.kind,
            "status": status,
            "money_deducted": money_deducted,
            "amount_pesewas": payload.amount_pesewas,
            "fee_pesewas": payload.fee_pesewas,
            "currency": payload.currency,
            "counterparty": payload.counterparty,
            "scenario_used": effective,
            "failure_reason": failure_reason,
            "created_at": _now_iso(),
            "updated_at": _now_iso(),
        }
        _records[payload.reference] = record

    if fire_dup or fire_ooo:
        _dispatch_webhooks_async(record, duplicate=fire_dup, out_of_order=fire_ooo)

    if http_status in {503, 504}:
        return JSONResponse(
            status_code=http_status,
            content={
                "error": "provider_unavailable" if http_status == 503 else "provider_timeout",
                "reference": payload.reference,
                "provider_ref": provider_ref,
                "status": "PROCESSING",
            },
        )
    return JSONResponse(status_code=200, content=record)


@app.get("/provider/payments/{reference}", tags=["provider"])
def get_payment(reference: str) -> dict[str, Any]:
    with _lock:
        record = _records.get(reference)
        if record is None:
            raise HTTPException(status_code=404, detail="Payment reference not found.")
        return dict(record)


@app.post("/provider/payments/{reference}/resolve", tags=["provider"])
def resolve_payment(reference: str, payload: ResolvePaymentRequest) -> dict[str, Any]:
    with _lock:
        record = _records.get(reference)
        if record is None:
            raise HTTPException(status_code=404, detail="Payment reference not found.")
        record["status"] = payload.status
        record["money_deducted"] = payload.status in {"SUCCESSFUL", "FAILED_AFTER_DEBIT"}
        record["failure_reason"] = payload.failure_reason or (
            "Provider declined the request before debit."
            if payload.status == "FAILED"
            else "Provider failed after debit; reversal required."
            if payload.status == "FAILED_AFTER_DEBIT"
            else None
        )
        record["updated_at"] = _now_iso()
        snapshot = dict(record)

    if payload.send_webhook or payload.duplicate_webhook or payload.out_of_order_webhook:
        _dispatch_webhooks_async(
            snapshot,
            duplicate=payload.duplicate_webhook,
            out_of_order=payload.out_of_order_webhook,
        )
    return snapshot


@app.get("/provider/settlements", tags=["provider"])
def list_settlements(include_all: bool = Query(default=False)) -> dict[str, Any]:
    with _lock:
        items = [
            dict(rec)
            for rec in _records.values()
            if include_all or rec["status"] in {"SUCCESSFUL", "FAILED_AFTER_DEBIT"}
        ]
    return {"items": items, "count": len(items)}


@app.post("/provider/reset", tags=["provider"])
def reset_simulator() -> dict[str, str]:
    with _lock:
        _records.clear()
    return {"status": "reset"}
