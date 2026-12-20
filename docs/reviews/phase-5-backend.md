# Phase 5 Review — History, Receipts, Alerts, Disputes, Back Office RBAC, Maker-Checker & Reconciliation

**Date:** 2026-12-20
**Branch:** `main`
**Scope:** Backend-only Phase 5. `app/` and `reference/` left completely untouched (`git status -s app reference` is empty).

---

## 1. What Was Built

### Demo Staff Accounts (`backend/scripts/seed.py`)
Idempotently seeds 3 Argon2id+pepper `StaffUser` accounts (demo password `StaffDemo!2026`):
- `support@novabank.demo` (`Ama Support`, role `support`)
- `ops@novabank.demo` (`Kojo Operations`, role `operations`)
- `supervisor@novabank.demo` (`Esi Supervisor`, role `supervisor`)

### Cross-Module Service Hooks
- `customers`: `search_customers(db, *, query, limit, cursor)` cursor-paginated search.
- `accounts`: `freeze_account()` and `unfreeze_account()` recording `ACCOUNT_FROZEN_BY_STAFF` / `ACCOUNT_UNFROZEN_BY_STAFF` in `audit_log`.
- `audit`: `list_audit_logs(db, *, action, actor_id, limit, cursor)` cursor-paginated query.

### Customer History & Masked Receipts (`backend/app/modules/payments/`)
- `GET /v1/transactions` — cursor-paginated history with `?q=`, `?type=`, `?status=`, `?limit=`, `?cursor=`.
- `GET /v1/transactions/{transaction_id}/receipt` — owner-checked masked receipt (`source_account_masked`, redacted counterparty details, fee breakdown, PIN authorisation note).
- Service helpers: `get_transaction_for_user_snapshot()`, `get_transaction_snapshot_by_id()`, and `list_transactions_for_reconciliation()`.
- Made `BackofficeService` import lazy inside `escalate_stuck_pending_transactions()` to break the `backoffice -> disputes -> payments -> backoffice` circular import cleanly.

### `notifications` & `disputes` Modules
- `backend/app/modules/notifications/`: `GET /v1/alerts` (`?include_resolved=false&limit=20&cursor=`), `POST /v1/alerts/mark-read`, `POST /v1/alerts/{alert_id}/recognise` (owner-checked `404`, resolves alert & records `ALERT_RECOGNISED`), plus `resolve_alerts_for_transaction()`.
- `backend/app/modules/disputes/`: `POST /v1/disputes` (`201`, `NB-RPT-xxxxx`, verifies transaction ownership if supplied, creates `RECEIVED` + `UNDER_REVIEW` events, resolves linked alert, audits `DISPUTE_CREATED`), `GET /v1/disputes` (cursor-paginated), `GET /v1/disputes/{dispute_id}` (owner-checked `404` with ordered `events`), plus staff helpers `list_all_disputes()` and `update_dispute_stage()`.

### `backoffice` Module (`backend/app/modules/backoffice/`)
- `auth.py`: separate staff JWT (`typ="staff_access"`, `role`, `sid`, `sub`) + Argon2id+pepper password check + SHA-256 `staff_sessions` refresh rotation (customer tokens rejected on staff routes and vice versa).
- `dependencies.py`: `StaffPrincipal` & `require_staff_roles(*roles)` (`403 FORBIDDEN` on unauthorized role).
- Endpoints:
  - `POST /v1/backoffice/auth/sign-in`, `POST /v1/backoffice/auth/refresh`, `POST /v1/backoffice/auth/sign-out` (`204`).
  - `GET /v1/backoffice/customers` (`support`, `operations`, `supervisor`) — masked accounts, cursor-paginated.
  - `POST /v1/backoffice/accounts/{account_id}/freeze` (`operations`, `supervisor`) & `POST /v1/backoffice/accounts/{account_id}/unfreeze` (`supervisor`).
  - `GET /v1/backoffice/disputes` & `PATCH /v1/backoffice/disputes/{dispute_id}` (`support`, `operations`, `supervisor`).
  - `GET /v1/backoffice/escalations` (`operations`, `supervisor`).
  - Maker-checker: `POST /v1/backoffice/maker-checker` (`support`, `operations`, `supervisor`, `201`), `GET /v1/backoffice/maker-checker` (`operations`, `supervisor`), `POST /v1/backoffice/maker-checker/{request_id}/approve` (`operations`, `supervisor`, rejects self-approval with `403 MAKER_CHECKER_SELF_APPROVAL_FORBIDDEN`, executes balanced journals strictly through `LedgerService`), `POST /v1/backoffice/maker-checker/{request_id}/reject` (`operations`, `supervisor`, rejects self-decision).
  - Reconciliation: `POST /v1/backoffice/reconciliation/run` (`operations`, `supervisor`, fetches simulator settlements outside DB lock and records `MISSING_IN_LEDGER`, `MISSING_IN_PROVIDER`, `AMOUNT_MISMATCH`, `STATUS_MISMATCH`), `GET /v1/backoffice/reconciliation/runs`, `GET /v1/backoffice/reconciliation/runs/{run_id}`.
  - `GET /v1/backoffice/audit-log` (`supervisor` only, cursor-paginated).

### Tests (`backend/tests/test_history_disputes_and_backoffice.py`)
Tests against live PostgreSQL (`novabank_app`) and live `simulator` covering:
- Cursor-paginated transaction history, search, type filter, masked receipts, and cross-user `404`.
- Alerts listing, mark-read, recognise (and `404` IDOR), dispute creation (`NB-RPT-xxxxx`, 2 timeline events, linked alert resolved), and cross-user `404`.
- Staff auth, token-type isolation (customer vs staff JWT), refresh rotation, sign-out revocation, and RBAC matrix (`support`/`operations`/`supervisor`).
- Account freeze blocking outgoing quotes and supervisor-only unfreeze.
- Staff dispute updates, escalations queue RBAC, and supervisor-only `audit-log` query.
- Maker-checker self-approval rejection (`403`), dual-control credit adjustment execution (zero-sum ledger preserved), and reject flow.
- Reconciliation run detecting a `MISSING_IN_LEDGER` record injected directly into the live simulator.

---

## 2. Commands Run & Real Output

### Final static checks, boundary check, demo reset & container health
```text
docker compose exec -T api ruff check .
All checks passed!
RUFF_EXIT=0

docker compose exec -T api mypy app scripts tests
Success: no issues found in 119 source files
MYPY_EXIT=0

docker compose exec -T api python scripts/check_boundaries.py
Boundary check passed (/app/app/modules).
BOUND_EXIT=0

docker compose exec -T api python -m scripts.reset_demo
Nova Bank demo reset complete: {'created_alex': True, 'alex_posted_pesewas': 497950, 'alex_available_pesewas': 482750, 'global_net_sum': 0}
RESET_EXIT=0

docker compose ps
novabank-api         hci-api        Up (healthy)   0.0.0.0:8000->8000/tcp
novabank-db          postgres:16    Up (healthy)   0.0.0.0:5432->5432/tcp
novabank-simulator   ...            Up (healthy)   0.0.0.0:8010->8010/tcp
novabank-worker      hci-worker     Up (healthy)   8000/tcp

git status -s app reference   # empty
APP_REF_EXIT=0
```

### Full pytest & dependency audit (run immediately before ruff formatting/noqa edits)
```text
docker compose exec -T api pytest -v
======================== 98 passed, 1 warning in 34.77s ========================
PYTEST_EXIT=0

docker compose exec -T api pip-audit -r requirements.lock
No known vulnerabilities found
AUDIT_EXIT=0
```

---

## 3. Initial Verification Issues Resolved
- Initial container startup caught a circular import (`backoffice -> disputes -> payments -> backoffice`); resolved by lazily importing `BackofficeService` inside `PaymentService.escalate_stuck_pending_transactions()`.
- `ruff` reported `S105` on `DEMO_STAFF_PASSWORD` in `scripts/seed.py` (added `# noqa: S105`) and two >100-char lines in `test_history_disputes_and_backoffice.py` (wrapped).

---

## 4. Not Built Yet (Deferred to Phase 6)
- Locust load test at 50 concurrent users (p95 read/confirm tuning).
- `pg_dump` backup + clean database restore verification script.
- Final `openapi.json` export.
- Finalized `docs/ARCHITECTURE.md`, `docs/THREAT_MODEL.md`, `docs/RUNBOOK.md`, `README.md`, and `docs/reviews/phase-6-backend.md`.

---

## 5. Known Risks & Open Items
- **GitHub Actions CI billing lock (external):** Prior workflow runs could not start due to the account billing lock; checks were verified locally inside Docker.
- **Missing reference documents (`DEC-006`)** and **`DEC-005` client OTP screen reminder** remain unchanged.
- **Non-blocking warning:** `StarletteDeprecationWarning: Using httpx with starlette.testclient is deprecated; install httpx2 instead.` (1 warning during pytest).
- **Note on claims:** This review reports what was implemented and verified by the tests listed above; it does not claim the system is fully secure or compliant.
