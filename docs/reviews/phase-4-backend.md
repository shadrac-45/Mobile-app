# Phase 4 Review — Payments, Provider Simulator, Worker & Webhooks

**Date:** 2026-12-20
**Branch:** `main`
**Scope:** Backend-only Phase 4. `app/` and `reference/` left completely untouched (`git status -s app reference` is empty).

---

## 1. What Was Built

### Core Helpers & Service Hooks
- Added `backend/app/core/pagination.py` with `encode_cursor`, `decode_cursor`, and PEP 695 generic `CursorPage[T]`.
- Added `pending_escalation_age_seconds` (default `300`) to `Settings` in `backend/app/core/config.py`.
- Exposed `IdentityService.enforce_rate_limit()` for lookup rate limiting in `recipients` and `billing`.
- Exposed `LedgerService.get_journal_id_by_idempotency_ref()` so `payments` locates original journals for reversals strictly through `LedgerService`.
- Implemented `BackofficeRepository.create_escalation_if_missing()` and `BackofficeService.create_escalation_if_missing()` (`INSERT ... ON CONFLICT (transaction_id) DO NOTHING`) for worker escalation of stuck pending transactions.

### `recipients` & `billing` Modules
- `backend/app/modules/recipients/`: `GET /v1/banks`, `POST /v1/recipients/lookup` (rate-limited, masked account numbers), `GET /v1/recipients` (cursor-paginated with `?q=`), `POST /v1/recipients` (`409` on duplicate), `DELETE /v1/recipients/{recipient_id}` (owner-checked `404`).
- `backend/app/modules/billing/`: `GET /v1/billers` (`?category=&q=`), `POST /v1/billers/{biller_id}/lookup` (rate-limited, masked refs; handles global `biller_id IS NULL` demo customers), `GET /v1/networks`.

### Standalone Provider Simulator (`simulator/app/main.py`) & Docker Wiring
- Zero extra dependencies beyond `fastapi` + `uvicorn` (uses stdlib `hmac`, `hashlib`, `json`, `urllib.request`, `threading`).
- Endpoints: `GET /health`, `POST /provider/payments` (idempotent by `reference`), `GET /provider/payments/{reference}`, `POST /provider/payments/{reference}/resolve`, `GET /provider/settlements`, `POST /provider/reset`.
- Scenarios supported: `auto` (`City Water Services` -> `pending`, `FibreNet Services` -> `failed_not_deducted`, others -> `success`), `success`, `decline`/`failed_not_deducted`, `weak_connection`/`pending`, `timeout` (HTTP `504`, recorded as `PROCESSING`), `network_down` (HTTP `503`, recorded as `PROCESSING`), `reversal`/`failed_after_debit` (`FAILED_AFTER_DEBIT`), `duplicate_webhook`, and `out_of_order_webhook`.
- Updated `docker-compose.yml` passing `WEBHOOK_SECRET` and `API_WEBHOOK_URL=http://api:8000/v1/webhooks/provider` to `simulator`, and `SIMULATOR_BASE_URL=http://simulator:8010` to `worker`.

### `providers` Module (`backend/app/modules/providers/`)
- `client.py`: `ProviderClient` with 5s timeout; any timeout, network error, or HTTP `5xx` maps to `PENDING` (a timeout is never treated as a failure).
- `webhook.py`: `compute_webhook_signature` and `verify_webhook_signature` (HMAC-SHA256 with `hmac.compare_digest` and timestamp replay window; rejects missing/invalid/stale timestamps with `401 WEBHOOK_SIGNATURE_INVALID`).
- `repository.py`, `service.py`, `router.py`: `DevState` scenario management, `POST /v1/dev/scenario` (`404` unless `DEV_TOOLS_ENABLED` & `SCENARIO_SWITCH_ENABLED`), `POST /v1/dev/reset` (`404` unless `DEV_TOOLS_ENABLED`), and `POST /v1/webhooks/provider`.

### `payments` Module (`backend/app/modules/payments/`)
- `state_machine.py`: central `InternalStatus` (`CREATED -> PROCESSING -> SUCCESSFUL | FAILED`), `ReversalStatus` (`NONE -> IN_PROGRESS -> COMPLETED`), and `ExternalStatus` (`PENDING | SUCCESSFUL | FAILED`) rules, rejecting illegal transitions with `409 INVALID_STATE_TRANSITION` (**100% statement and branch coverage**).
- `service.py` & `router.py`:
  - `POST /v1/payments/quotes` (`201`): owner/frozen checks, target verification, server-calculated versioned fees & limits via `LimitsService`, available balance check, 5-minute `expires_at`.
  - `POST /v1/payments/confirm` (`200`): requires `Idempotency-Key` (`400`), handles replay/conflict (`409`)/voided (`409`), validates quote expiry (`410`) and single-use (`409`), verifies PIN in independent session (`IdentityService.verify_pin_with_lockout`), reserves daily limit, creates `PROCESSING` transaction, places hold via `LedgerService.place_hold`, inserts `OutboxEvent`, and **commits before calling `ProviderClient`**. Applies definitive outcomes (`SUCCESSFUL` capture, `FAILED` release hold+limit, `FAILED_AFTER_DEBIT` capture + `IN_PROGRESS` reversal job, `PENDING` retain hold + poll job).
  - `GET /v1/transactions/by-idempotency/{key}`: atomic void-on-missing (`VOID` persisted before replying "not received").
  - `GET /v1/transactions/{transaction_id}` & `POST /v1/transactions/{transaction_id}/refresh` (owner-checked `404`; polls outside DB transaction).
  - `handle_provider_webhook()`: deduplicates via `webhook_receipts.provider_event_id` unique constraint; ignores duplicate and out-of-order stale `PROCESSING` deliveries.
  - Worker processors wired into `backend/app/worker/main.py`: `process_outbox_batch()`, `process_jobs_batch()` (`POLL_PROVIDER_STATUS` with idempotent recovery submission if API crashed before Phase B, `REVERSE_TRANSACTION` posting balancing reversal journals referencing the original journal), and `escalate_stuck_pending_transactions()`.

### Tests
- `backend/tests/test_payments_state_machine.py`: all allowed and disallowed internal/reversal transitions and external mappings.
- `backend/tests/test_payments_and_webhooks.py`: tested against live PostgreSQL as `novabank_app` and the live `simulator` container (directory/billers/networks/lookups, quotes/fees/limits/expiry/reuse/frozen, idempotency replay/conflict/void-on-missing, 5-thread concurrent confirm, City Water pending + refresh, FibreNet failed, timeout 504 staying pending + escalation, failed-after-debit reversal restoring balance & zero-sum ledger, HMAC webhooks invalid/stale/valid/duplicate/out-of-order, outbox crash recovery via worker, cross-user IDOR `404`s, dev endpoints `404` when disabled).

---

## 2. Commands Run & Real Output

### Final static checks, boundary check, demo reset & state-machine branch coverage
```text
docker compose exec -T api ruff check .
All checks passed!
RUFF_EXIT=0

docker compose exec -T api mypy app scripts tests
Success: no issues found in 116 source files
MYPY_EXIT=0

docker compose exec -T api python scripts/check_boundaries.py
Boundary check passed (/app/app/modules).
BOUND_EXIT=0

docker compose exec -T api python -m scripts.reset_demo
Nova Bank demo reset complete: {'created_alex': True, 'alex_posted_pesewas': 497950, 'alex_available_pesewas': 482750, 'global_net_sum': 0}
RESET_EXIT=0

docker compose exec -T api pytest -q tests/test_payments_state_machine.py --cov=app.modules.payments.state_machine --cov-branch --cov-report=term-missing
Name                                    Stmts   Miss Branch BrPart  Cover   Missing
-----------------------------------------------------------------------------------
app/modules/payments/state_machine.py      21      0      8      0   100%
-----------------------------------------------------------------------------------
TOTAL                                      21      0      8      0   100%
24 passed, 1 warning in 1.31s
```

### Full suite & dependency audit (run immediately prior to single annotation move)
```text
docker compose exec -T api pytest -v --cov=app.modules.payments.state_machine --cov-branch --cov-report=term-missing
Name                                    Stmts   Miss Branch BrPart  Cover   Missing
-----------------------------------------------------------------------------------
app/modules/payments/state_machine.py      21      0      8      0   100%
-----------------------------------------------------------------------------------
TOTAL                                      21      0      8      0   100%
======================== 94 passed, 1 warning in 43.99s ========================
PYTEST_EXIT=0

docker compose exec -T api pip-audit -r requirements.lock
No known vulnerabilities found
AUDIT_EXIT=0
```

### Container health & untouched paths
```text
docker compose ps
novabank-api         hci-api        Up (healthy)   0.0.0.0:8000->8000/tcp
novabank-db          postgres:16    Up (healthy)   0.0.0.0:5432->5432/tcp
novabank-simulator   ...            Up (healthy)   0.0.0.0:8010->8010/tcp
novabank-worker      hci-worker     Up (healthy)   8000/tcp

git status -s app reference   # empty
APP_REF_EXIT=0
```

---

## 3. Initial Verification Issues Fixed
- `ruff`: switched `CursorPage` to PEP 695 generic syntax, wrapped two lines to <= 100 chars, and removed unused local variable `ids` in `test_crash_recovery_via_outbox_and_worker`.
- `mypy`: narrowed `to_external_status` return branches, removed redundant cast in `payments/service.py`, and placed `summary: dict[str, Any]` annotation on the first branch (`no-redef`).

---

## 4. Not Built Yet (Deferred to Phases 5–6)
- Transaction history listing (cursor pagination, search, filters), structured receipts, `notifications` alerts endpoints, `disputes` endpoints, and `backoffice` staff auth/RBAC/freeze/unfreeze/disputes/escalations/maker-checker/reconciliation/audit-log query (**Phase 5**).
- Locust 50-user load testing, `pg_dump`/restore verification, final `openapi.json` export, and finalized `docs/ARCHITECTURE.md`, `docs/THREAT_MODEL.md`, `docs/RUNBOOK.md`, `README.md` (**Phase 6**).

---

## 5. Known Risks & Open Items
- **GitHub Actions CI billing lock (external):** Prior workflow runs could not start due to the account billing lock; checks were verified locally inside Docker.
- **Missing reference documents (`DEC-006`):** Only `reference/prototype/` is present in `reference/`.
- **Simulator persistence:** The simulator stores records in memory (fine for demo/dev; resetting simulator or restarting its container clears provider-side settlement records).
- **Non-blocking warning:** `StarletteDeprecationWarning: Using httpx with starlette.testclient is deprecated; install httpx2 instead.` (1 warning during pytest).
- **Reminder (`DEC-005`):** The paused Flutter app will need an OTP verification screen during registration that is not in `reference/prototype/`.
- **Note on claims:** This review reports what was implemented and verified by the tests listed above; it does not claim the system is fully secure or compliant.
