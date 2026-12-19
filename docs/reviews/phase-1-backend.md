# Phase 1 Backend Review — Skeleton, Docker, Migrations & CI

## 1. Pre-Start Confirmation (Phase 0 & Tag)
Confirmed prior to modifying any file:
- `origin/main` at `8962bed` (`Phase 0 update: DEC-002 pause app/, DEC-005 registration OTP safeguards, DEC-006 reference check`).
- Tag `fullapp-phase1` points to `9e2f62abdd326729c3d4ed31a8f79a5370e047cb` on `origin`.
- `app/` and `reference/` were left completely untouched and verified clean (`git status -s app reference` returned empty).

---

## 2. What Was Built

1. **13-Module Modular Monolith Skeleton + Standalone `simulator/`:**
   - Modules under `backend/app/modules/`: `identity`, `customers`, `accounts`, `ledger`, `payments`, `recipients`, `billing`, `disputes`, `notifications`, `limits`, `backoffice`, `audit`, `providers`.
   - Every module has `__init__.py`, `models.py`, `schemas.py`, `repository.py`, `service.py`, `router.py` (no auth, ledger, payments, or seeding business logic built yet — scheduled for Phases 2–5).
   - Standalone FastAPI provider simulator in `simulator/` (`Dockerfile`, `app/main.py` with `GET /health`, `requirements.in`, `requirements.lock`).
   - Metadata registry `backend/app/db/registry.py` imported strictly by `backend/alembic/env.py`.
2. **AST Import-Boundary Checker (`backend/scripts/check_boundaries.py`):**
   - Fails if any module imports another module's `repository` or `models`.
   - Fails if any `router.py` imports `repository`, `models`, or `sqlalchemy`.
   - Fails if any module outside `ledger` imports `LedgerJournal`, `LedgerEntry`, `Hold`, or `ledger`'s `models`/`repository`.
3. **Docker Compose with 4 Healthy Services (`docker-compose.yml`):**
   - `db` (`postgres:16-alpine`) — healthcheck: `pg_isready`
   - `simulator` — healthcheck: HTTP `GET http://127.0.0.1:8010/health`
   - `api` — runs `alembic upgrade head` as `novabank_owner`, starts Uvicorn as `novabank_app`; healthcheck: HTTP `GET http://127.0.0.1:8000/ready`
   - `worker` — connects as `novabank_app`, updates `/tmp/worker_heartbeat`; healthcheck: verifies heartbeat age `< 15s` and live DB `SELECT 1` as `novabank_app`
4. **Fresh Initial Migration (`backend/alembic/versions/20261214_0001_initial_schema.py`):**
   - Replaced previous initial migration with fresh schema matching `docs/DATA_MODEL.md` (36 tables, integer pesewas `BIGINT`, UTC `TIMESTAMPTZ`, `pending_registrations`, `users.consent_accepted_at`, `otp_challenges.max_attempts`, `ledger_journals.idempotency_ref`, maker-checker distinct-staff constraint).
   - **Database-enforced append-only protections:** `forbid_mutation()` triggers block `UPDATE`, `DELETE` (`FOR EACH ROW`), and `TRUNCATE` (`FOR EACH STATEMENT`) on `ledger_entries`, `ledger_journals`, and `audit_log` — blocking even the owner role.
   - **Database-enforced zero-sum journal constraint:** `DEFERRABLE INITIALLY DEFERRED` constraint triggers on `ledger_entries` and `ledger_journals` reject at `COMMIT` any journal with fewer than 2 entries or `SUM(signed_amount_pesewas) <> 0`.
   - **Least-privilege non-owner runtime role (`novabank_app`):** `NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT`; no schema `CREATE` privilege; `SELECT, INSERT` **only** on `ledger_journals`, `ledger_entries`, and `audit_log` (no `UPDATE`, `DELETE`, `TRUNCATE`, or `TRIGGER`); `SELECT` only on `alembic_version`.
5. **Observability & Error Handling (`backend/app/core/`):**
   - `X-Request-ID` propagation + security response headers (`nosniff`, `DENY`, `no-referrer`).
   - RFC 9457 Problem Details (`application/problem+json`) with stable machine `code`, `type`, `title`, `status`, `detail`, `instance`, and `request_id`.
   - Structured JSON logging with secret/PIN/OTP/token redaction and account number masking (`•••• 4756`).
   - `/health`, `/ready` (checks DB, Alembic migration head, and simulator `/health`; returns `503` Problem Details when unready), and `/metrics` (Prometheus text metrics).
6. **Production Startup Guard (`backend/app/core/config.py`):**
   - Refuses to start when `APP_ENV=production` and any of: `DEV_TOOLS_ENABLED=true`, `SCENARIO_SWITCH_ENABLED=true`, `DEFAULT_SCENARIO != "auto"`, empty/short/default `JWT_SECRET_KEY`, `PIN_PEPPER`, or `WEBHOOK_SECRET`, privileged/owner DB role, or default dev DB password.
7. **Hash-Pinned Dependencies:**
   - `backend/requirements.lock` (473 SHA-256 hashes), `backend/requirements-dev.lock` (1228 SHA-256 hashes), `simulator/requirements.lock` (166 SHA-256 hashes), generated via `backend/scripts/lock.sh` inside `python:3.12-slim`.
   - Dockerfiles and CI install with `--require-hashes --no-deps`.
8. **Backend-Only CI (`.github/workflows/ci.yml`):**
   - Excludes paused `app/`. Runs: `ruff check .`, `ruff check ../simulator`, `mypy app scripts tests` (strict), `python scripts/check_boundaries.py`, simulator startup, `alembic upgrade head && alembic downgrade base && alembic upgrade head`, `pytest -v` against real Postgres 16 as `novabank_app`, and `pip-audit -r requirements.lock`.

---

## 3. Commands Run & Real Output

### Checks Inside Docker Stack (`api` container)
```text
=== RUFF BACKEND ===
All checks passed!
=== MYPY ===
Success: no issues found in 101 source files
=== BOUNDARIES ===
Boundary check passed (/app/app/modules).
=== MIGRATIONS DOWN & UP ===
INFO  [alembic.runtime.migration] Running downgrade 20261214_0001 -> , Initial Nova Bank backend schema (36 tables, DB triggers, least-privilege app role).
INFO  [alembic.runtime.migration] Running upgrade  -> 20261214_0001, Initial Nova Bank backend schema (36 tables, DB triggers, least-privilege app role).
=== PYTEST ===
27 passed, 1 warning in 0.64s
=== PIP-AUDIT (backend/requirements.lock) ===
No known vulnerabilities found
=== PIP-AUDIT (simulator/requirements.lock) ===
No known vulnerabilities found
```

### Pytest Details (All 27 Tests Passed)
- `tests/test_boundaries.py`: 5/5 passed (real 13 modules clean + synthetic violation detections)
- `tests/test_db_protections.py`: 7/7 passed (raw SQL under `novabank_app` proving non-superuser, non-owner, valid balanced insert succeeds, `UPDATE`/`DELETE`/`TRUNCATE` blocked on `ledger_entries` & `audit_log`, `DISABLE TRIGGER`/`DROP TRIGGER`/`SET session_replication_role` blocked, unbalanced/single-leg/empty journals rejected at `COMMIT`, owner also blocked by append-only/truncate triggers)
- `tests/test_observability_and_errors.py`: 4/4 passed (`/health`, `/ready`, `/metrics`, `503` Problem Details when simulator unreachable, `404`/`409`/`500` Problem Details without leaking stack traces, structured log redaction)
- `tests/test_production_guard.py`: 11/11 passed (safe production config accepted with `/docs` disabled; 10 unsafe production configs refused with `StartupConfigurationError`)

### Clean Clone Startup Test (Temporary Empty Folder)
Cloned commit `5ae5c54` into a fresh temp folder and ran `docker compose up -d --build --wait`:
```text
NAME                 IMAGE                               COMMAND                  SERVICE     CREATED          STATUS                    PORTS
novabank-api         novabank-clean-a80cf6eb-api         "/app/scripts/entryp…"   api         26 seconds ago   Up 19 seconds (healthy)   0.0.0.0:8000->8000/tcp, [::]:8000->8000/tcp
novabank-db          postgres:16-alpine                  "docker-entrypoint.s…"   db          35 seconds ago   Up 25 seconds (healthy)   0.0.0.0:5432->5432/tcp, [::]:5432->5432/tcp
novabank-simulator   novabank-clean-a80cf6eb-simulator   "uvicorn app.main:ap…"   simulator   35 seconds ago   Up 24 seconds (healthy)   0.0.0.0:8010->8010/tcp, [::]:8010->8010/tcp
novabank-worker      novabank-clean-a80cf6eb-worker      "python -m app.worke…"   worker      26 seconds ago   Up 7 seconds (healthy)    8000/tcp
CLEAN CLONE /ready: {"status":"ready","checks":{"database":"connected","migrations":"20261214_0001","simulator":"connected"},"request_id":"bc6383e9-5710-4779-81be-6cde196c9065"}
CLEAN CLONE sim /health: {"status":"ok","service":"simulator"}
```

### Live Endpoints
```text
API /health: {"status":"ok","service":"api","environment":"development"}
API /ready:  {"status":"ready","checks":{"database":"connected","migrations":"20261214_0001","simulator":"connected"},"request_id":"34178f79-72ca-4e3c-bb94-a383456d8205"}
SIM /health: {"status":"ok","service":"simulator"}
```

---

## 4. GitHub Actions CI Status
- Push of `37a67e6` triggered workflow run [`50554182457`](https://github.com/shadrac-45/Mobile-app/actions/runs/50554182457) (`Nova Bank Backend CI`).
- **Blocked externally (not a code/workflow failure):** GitHub returned:
  ```text
  X Backend (Ruff, mypy, Boundaries, Migrations, Tests, Audit) in 6s (ID 155989759106)
  ANNOTATIONS
  X The job was not started because your account is locked due to a billing issue.
  ```
- Earlier runs (`49188663772`, `49188844527`) also failed for the same account-level billing lock. All CI steps were executed and passed locally inside Docker (`ruff`, `mypy` strict, `check_boundaries.py`, `alembic downgrade/upgrade`, `pytest` 27/27, `pip-audit`).

---

## 5. What Is Not Done (Intentionally Deferred per Phase 1 Scope)
- Ledger service, holds, limits, property & concurrency tests, and demo seeding through the ledger service (Phase 2).
- Identity, Argon2id+pepper PIN hashing, registration OTP flow, sessions, JWTs, rate limiting, and security tests (Phase 3).
- Payments, state machine, transactional outbox, worker handlers, webhooks, and provider simulator scenarios (Phase 4).
- History, alerts, disputes, back office, maker-checker, and daily reconciliation (Phase 5).
- Load testing (Locust), backup/restore drill, `docs/THREAT_MODEL.md`, `docs/RUNBOOK.md`, final `docs/ARCHITECTURE.md`, and exported `openapi.json` (Phase 6).
- **External blocker:** GitHub Actions CI passing on GitHub is blocked until the GitHub account billing lock is resolved by the repository owner.

---

## 6. Known Risks
1. **Missing `reference/` docs & proposal (`DEC-006`):** Only `reference/prototype/` is present on disk; `proposal.pdf`/`.pptx` and the two markdown reference docs remain missing.
2. **Starlette/httpx deprecation warning:** `TestClient` emits a non-blocking `StarletteDeprecationWarning` suggesting `httpx2`. All 27 tests pass.
3. **Production container secrets & DB init:** `docker-compose.yml` uses dev-only default passwords/secrets suitable only for local development. In production, real env vars must be supplied and `backend/Dockerfile` should use a non-dev target installing only `requirements.lock`.
4. **Ruff `EXE002` on Windows bind-mounts:** Binding host NTFS directories directly into Linux containers sets executable bits on `.py` files, causing Ruff `EXE002` if invoked against a host bind-mount; normal Linux checkouts (including CI) are unaffected.
