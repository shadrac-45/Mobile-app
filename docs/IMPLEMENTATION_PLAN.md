# Ember Bank Backend — Implementation Plan (Phases 0–6)

This plan covers building **the Ember Bank backend only** as a production-grade modular monolith (`Python 3.12+`, `FastAPI`, `Pydantic v2`, `PostgreSQL 16`, `SQLAlchemy 2`, `Alembic`, separate `worker`, separate `simulator`), following Sections 1–13 of the backend build specification.

---

## 1. Target Repository Structure (Backend-Only)

```text
.
├── AGENTS.md                        # Standing rules (Sections 2, 5, 6, 7, 13)
├── README.md                        # Exact run, reset, test, backup/restore steps
├── docker-compose.yml               # 4 services: db, api, worker, simulator
├── .env.example                     # All required env vars (including PIN_PEPPER, WEBHOOK_SECRET)
├── .github/workflows/ci.yml         # Ruff, strict mypy, import-boundary check, migrations, pytest+cov, pip-audit
├── openapi.json                     # Generated OpenAPI 3.1 contract deliverable
├── reference/                       # Read-only reference prototype (and proposal/docs if supplied)
├── app/                             # Paused Flutter scaffold (left untouched; excluded from backend work & CI)
├── docs/
│   ├── ARCHITECTURE.md
│   ├── DATA_MODEL.md
│   ├── API_CONTRACT_DRAFT.md
│   ├── THREAT_MODEL.md
│   ├── RUNBOOK.md
│   ├── DECISIONS.md
│   ├── IMPLEMENTATION_PLAN.md
│   └── reviews/phase-0.md .. phase-6.md
├── backend/
│   ├── Dockerfile
│   ├── pyproject.toml               # Ruff, strict mypy, pytest, coverage (>=85%, 100% ledger/state-machine)
│   ├── requirements.in / requirements.lock  # Pinned lockfile audited by pip-audit
│   ├── alembic.ini & alembic/       # Schema + PostgreSQL append-only & zero-sum triggers
│   ├── scripts/
│   │   ├── check_boundaries.py      # CI AST import checker enforcing 13-module boundaries
│   │   ├── export_openapi.py        # Exports openapi.json deterministically
│   │   ├── seed.py                  # Idempotent demo seed (Alex Mensah + staff + system accounts)
│   │   ├── reset_demo.py            # One-command demo reset
│   │   └── backup_restore_test.sh   # pg_dump + restore verification script
│   ├── app/
│   │   ├── main.py                  # FastAPI app, production safety guard, RFC 9457 handlers, /health /ready /metrics
│   │   ├── core/                    # Config, DB, RFC 9457 Problem Details, redacting JSON logger, middleware, pagination
│   │   ├── modules/
│   │   │   ├── identity/            # router, service, repository, schemas, models
│   │   │   ├── customers/           # router, service, repository, schemas, models
│   │   │   ├── accounts/            # router, service, repository, schemas, models
│   │   │   ├── ledger/              # service, repository, schemas, models (SOLE writer of money movements)
│   │   │   ├── limits/              # service, repository, schemas, models (versioned fees & tx/daily limits)
│   │   │   ├── recipients/          # router, service, repository, schemas, models
│   │   │   ├── billing/             # router, service, repository, schemas, models
│   │   │   ├── payments/            # router, service, repository, schemas, models, state_machine
│   │   │   ├── disputes/            # router, service, repository, schemas, models
│   │   │   ├── notifications/       # router, service, repository, schemas, models
│   │   │   ├── backoffice/          # router, service, repository, schemas, models (RBAC, maker-checker, recon)
│   │   │   ├── audit/               # service, repository, models (append-only audit writer)
│   │   │   └── providers/           # client, webhook_verifier, dev_router (scenario/OTP inbox)
│   │   └── worker/
│   │       └── main.py              # Outbox dispatcher, pending poll, reversal runner, escalation, reconciliation
│   ├── loadtests/
│   │   └── locustfile.py            # 50 concurrent users testing p95 < 300ms reads & < 800ms confirm
│   └── tests/                       # Unit, integration, security, concurrency, Hypothesis property, crash-recovery
└── simulator/                       # Standalone FastAPI Provider Simulator container
    ├── Dockerfile
    └── app/main.py                  # Success, delay, timeout, decline, duplicate/OOO webhooks, failed-after-debit, settlement ledger
```

---

## 2. Phase-by-Phase Execution Plan

### Phase 0 — Plan, Data Model, API Contract Draft & Questions *(Current — No App Code)*
- Inspect `reference/` and existing workspace state.
- Produce `AGENTS.md`, `docs/IMPLEMENTATION_PLAN.md`, `docs/DATA_MODEL.md`, `docs/API_CONTRACT_DRAFT.md`, `docs/DECISIONS.md`, and `docs/reviews/phase-0.md`.
- Stop for user approval and clarification of open questions.

### Phase 1 — Skeleton, Docker, Migrations & CI
- Leave `app/` untouched and paused (excluded from all backend work, backend CI, and phase reviews), keep `reference/prototype/` read-only, and restructure `backend/` into the 13 modules plus `simulator/`, reusing valid existing components and configuration where correct.
- Check & pin exact latest stable versions into a lockfile (`fastapi`, `uvicorn`, `pydantic`, `pydantic-settings`, `sqlalchemy`, `alembic`, `psycopg`, `argon2-cffi`, `PyJWT`, `httpx`, `pytest`, `pytest-asyncio`, `pytest-cov`, `hypothesis`, `locust`, `ruff`, `mypy`, `pip-audit`).
- Scaffold all 13 backend modules (`router.py`, `service.py`, `repository.py`, `models.py`, `schemas.py`) + standalone `simulator/` service.
- Implement `scripts/check_boundaries.py` AST import checker verifying:
  - Routers never import repositories or SQLAlchemy sessions/models directly.
  - Modules never import another module's `repository.py` or `models.py` (service-to-service only).
  - Only `ledger` imports/writes `LedgerJournal`, `LedgerEntry`, `Hold`.
- Implement Alembic migrations creating all tables + PostgreSQL triggers (`forbid_mutation` on `ledger_entries` & `audit_log`; `DEFERRABLE INITIALLY DEFERRED` `enforce_balanced_journal` on `ledger_entries`; maker-checker self-approval check constraint).
- Implement idempotent seed (`Alex Mensah` with ledger-seeded `GH₵ 4,827.50` available balance, system accounts including suspense, banks, billers, networks, recipients, transactions, alerts, default fee/limit config v1, demo staff accounts for `support`/`operations`/`supervisor`) + one-command reset (`reset_demo.py`).
- Configure 4-service `docker-compose.yml` (`db`, `api`, `worker`, `simulator`), RFC 9457 Problem Details error handlers, redacting structured JSON logging, `/health`, `/ready`, `/metrics`, and production startup guard (refuse start if `APP_ENV=production` and `DEV_TOOLS_ENABLED=true`).
- Configure `.github/workflows/ci.yml` running Ruff, strict mypy, boundary checker, Alembic upgrade, pytest, and `pip-audit`.
- Write `docs/reviews/phase-1.md`.

### Phase 2 — Ledger, Holds & Limits (with Property & Concurrency Tests)
- Implement `ledger` module:
  - Deterministic account row locking (`ORDER BY id ASC FOR UPDATE`).
  - Double-entry journal posting (`post_journal`) and reversal posting (`post_reversal_journal` referencing original journal/entries).
  - Active hold placement (`place_hold`), capture (`capture_hold_and_post`), and release (`release_hold`).
  - Cached balance synchronization inside the same transaction + ledger recomputation verifier.
- Implement `limits` module:
  - Versioned fee & limit config loader (`GH₵ 1.00 <= GH₵ 500`, `GH₵ 2.50 > GH₵ 500`, bills `GH₵ 2.00`, airtime `GH₵ 0.00`; defaults `GH₵ 5,000`/tx, `GH₵ 10,000`/day) with stable RFC 9457 error codes (`PER_TX_LIMIT_EXCEEDED`, `DAILY_LIMIT_EXCEEDED`).
- Tests against live PostgreSQL:
  - Trigger tests proving DB rejects `UPDATE`/`DELETE` on `ledger_entries` and commits of unbalanced journals.
  - Concurrency tests (20 parallel workers competing for funds & cross-account deadlock stress test).
  - **Hypothesis property-based tests** generating arbitrary sequences of credits, holds, captures, releases, debits, and reversals asserting `SUM(signed_amount_pesewas) == 0` and no customer balance goes negative.
  - Verify **100% branch coverage** of `ledger` and `limits`.
- Write `docs/reviews/phase-2.md`.

### Phase 3 — Identity, Sessions & Security
- Implement `identity`, `customers`, `accounts`, and `audit` modules:
  - Registration with OTP verification (`register -> verify -> create Everyday Account with GH₵ 1,000.00 via LedgerService`), rejecting obvious/weak PINs, storing only the peppered Argon2id hash in `pending_registrations` (never plaintext PIN), recording `consent_accepted_at` in UTC, enforcing OTP expiry, max attempts, and rate limiting, returning uniform `202` anti-enumeration responses for already-registered numbers, and ensuring retrying `verify` never creates a second account or a second `GH₵ 1,000.00` credit.
  - Argon2id + server-side `PIN_PEPPER` (env var).
  - Race-safe 3-try lockout using `SELECT ... FOR UPDATE` on `credentials` committed in an independent transaction so failed requests & parallel guesses never bypass lockout.
  - Device binding, OTP on new devices & PIN reset (dev-only inbox), short-lived JWT access tokens, rotating refresh tokens with reuse detection (revoke token family), server-side revocation on sign-out / PIN change / PIN reset, inactivity expiry, device listing/revocation.
  - Rate limiting on sign-in, OTP, PIN verify, and recipient lookups; anti-enumeration responses.
  - Masked account numbers by default + audited `POST /v1/accounts/{id}/reveal`.
  - Strict object-level authorization + cross-user negative tests + log redaction verification tests.
- Write `docs/reviews/phase-3.md`.

### Phase 4 — Payments, Provider Simulator, Worker & Webhooks
- Implement `recipients`, `billing`, `payments`, `providers`, `simulator`, and `worker`:
  - Central state machine (`payments/state_machine.py`) with **100% branch coverage**.
  - Quotes with expiry + server-computed versioned fees/totals; confirm with PIN + strict `Idempotency-Key` (replay, conflict `409`, voided `409`).
  - Hold placed + `PROCESSING` + `outbox_events` committed **before** calling `simulator` HTTP API (zero DB locks held during HTTP I/O).
  - Void-on-missing idempotency lookup (`GET /v1/transactions/by-idempotency/{key}`).
  - Standalone `simulator` service implementing: success, delay, timeout, decline, duplicate webhook, out-of-order webhook, failed-after-debit, auto-mode rules (`City Water Services` -> Pending, `FibreNet Services` -> Failed), plus settlement records endpoint for reconciliation.
  - Signed HMAC-SHA256 webhooks with timestamp window & event-ID replay protection (`webhook_receipts`).
  - Worker processing transactional outbox, polling pending provider outcomes, posting reversals on `FAILED (deducted)`, and escalating stuck pending transactions to `ops_escalations`.
  - Failure/crash-recovery tests: simulate API/worker interruption mid-flow & verify idempotent recovery, duplicate/out-of-order webhooks, and concurrent confirm tests.
- Write `docs/reviews/phase-4.md`.

### Phase 5 — History, Alerts, Disputes, Back Office & Reconciliation
- Implement customer history (cursor pagination, search, type/status filters, detail, masked receipt), `notifications` (alerts, mark-read, "I recognise this"), and `disputes` (report unfamiliar debit, 3-step timeline).
- Implement `backoffice` module:
  - Separate staff auth & RBAC (`support`, `operations`, `supervisor`).
  - Masked customer search, account freeze/unfreeze (blocking outgoing debits when frozen).
  - Dispute case management (`RECEIVED`/`UNDER_REVIEW`/`RESOLVED` + notes).
  - Stuck pending escalation queue review.
  - **Maker-checker** manual reversals & ledger adjustments (enforcing checker != maker in service & DB).
  - Daily reconciliation job/endpoint comparing `simulator` settlement records against `ledger_entries` and recording every mismatch (`MISSING_IN_LEDGER`, `MISSING_IN_PROVIDER`, `AMOUNT_MISMATCH`, `STATUS_MISMATCH`).
  - Append-only `audit_log` query endpoint + trigger test proving no updates/deletes.
- Write `docs/reviews/phase-5.md`.

### Phase 6 — Hardening, Load Testing, Backup/Restore & Final Deliverables
- Run **Locust** load test at 50 concurrent users; measure & tune until reads p95 < 300ms and confirm p95 < 800ms with 0 unexpected errors.
- Verify >= 85% overall line coverage and 100% branch coverage on `ledger` and `payments/state_machine.py`.
- Run `pg_dump` backup + clean database restore test and verify zero data/ledger drift.
- Run `pip-audit`, Ruff, strict mypy, boundary checker, and export final `openapi.json`.
- Finalize `docs/ARCHITECTURE.md` (with context, component, ER, sequence, state machine, deployment, limitations), `docs/THREAT_MODEL.md` (mapped against OWASP API Security Top 10), `docs/RUNBOOK.md`, `docs/DECISIONS.md`, `README.md`, and `docs/reviews/phase-6.md`.
