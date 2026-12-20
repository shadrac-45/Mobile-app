# Phase 6 Review — Hardening, Load Testing, Backup/Restore & Final Deliverables

**Date:** 2026-12-20
**Branch:** `main`
**Scope:** Backend-only Phase 6 (final phase). `app/` and `reference/` left completely untouched (`git status -s app reference` is empty).

---

## 1. What Was Built

### Performance & Connection Pooling
- Configured SQLAlchemy pooling in `backend/app/core/database.py` (`pool_size=15`, `max_overflow=15`, `pool_timeout=30`, `pool_pre_ping=True`).
- Reused a pooled `httpx.Client` (`max_connections=60`, `max_keepalive_connections=30`) in `backend/app/modules/providers/client.py`.
- Updated `backend/scripts/entrypoint.sh` to run `--workers "${UVICORN_WORKERS:-2}"`.
- Throttled `session.last_activity_at` / `device.last_seen_at` writes in `IdentityService.authenticate_access_token()` to once per 60s (exact expiry & revocation checks still run on every request).

### OpenAPI Export & Backup/Restore Verification
- Added `backend/scripts/export_openapi.py` and generated deterministic [openapi.json](../../openapi.json) (`59` paths).
- Added `backend/scripts/backup_restore_test.sh` (custom-format `pg_dump`, restore to clean `novabank_restore_test`, verify 36 app tables + `alembic_version`, Alex balances, global ledger net sum `0`, and triggers, then clean up).

### Locust 50-User Load Test
- Added `backend/loadtests/prepare_loadtest.py` (refuses `APP_ENV=production`) and `backend/loadtests/locustfile.py`.
- Temporary generated token file (`tmp_users.json`) was deleted immediately after testing and never committed.

### Final Documentation Deliverables
- [ARCHITECTURE.md](../ARCHITECTURE.md) — system context, deployment topology, 13-module diagram, data model invariants, payment sequence diagram, canonical state machine diagram, known limitations.
- [THREAT_MODEL.md](../THREAT_MODEL.md) — OWASP API Security Top 10 (2023) mapping with implemented controls, test references, and residual risks.
- [RUNBOOK.md](../RUNBOOK.md) — startup, demo reset, seeded credentials, failure/recovery procedures, maker-checker, reconciliation, backup/restore, production safety guard.
- Updated [README.md](../../README.md) with complete run, test, coverage, OpenAPI, backup/restore, and load-test commands.

---

## 2. Real Verification Output

### OpenAPI Export
```text
Exported OpenAPI schema (59 paths) to /tmp/openapi.json
OPENAPI_EXIT=0
```

### Backup & Restore Verification (against live `novabank-db`)
```text
DROP DATABASE
CREATE DATABASE
app_tables=36 (expected 36, + alembic_version)
alex_posted_pesewas=497950 (expected 497950)
alex_available_pesewas=482750 (expected 482750)
global_ledger_net_sum=0 (expected 0)
triggers=8 (expected >= 6)
DROP DATABASE
BACKUP_RESTORE_PASSED
BACKUP_EXIT=0
```

### Locust 50-User Load Test (`-u 50 -r 10 -t 30s`, live Docker network)

#### Run 1 — Baseline (1 Uvicorn worker, per-read session write)
- **Requests:** `1,198`, **Failures:** `0 (0.00%)`, **Throughput:** `40.62 req/s`
- Read median: `600–720 ms` | Read p95: `910–1,000 ms`
- `POST /v1/payments/quotes` p95: `1,300 ms`
- `POST /v1/payments/confirm` p95: `2,800 ms` (`47` confirms)

#### Run 2 — After tuning (`--workers 2`, pool `15+15`, pooled `httpx.Client`, 60s `last_activity_at` throttle)
- **Requests:** `1,784`, **Failures:** `0 (0.00%)`, **Throughput:** **`60.06 req/s`** (+48%)
- `GET /v1/accounts`: median `230 ms`, p95 `680 ms` (`461` reqs, `0` fails)
- `GET /v1/banks`: median `200 ms`, p95 `670 ms` (`177` reqs, `0` fails)
- `GET /v1/billers`: median `170 ms`, p95 `610 ms` (`176` reqs, `0` fails)
- `GET /v1/me`: median `180 ms`, p95 `610 ms` (`390` reqs, `0` fails)
- `GET /v1/transactions`: median `210 ms`, p95 `690 ms` (`385` reqs, `0` fails)
- `POST /v1/payments/quotes`: median `390 ms`, p95 `1,000 ms` (`98` reqs, `0` fails)
- `POST /v1/payments/confirm`: median `1,400 ms`, p95 `3,800 ms` (`97` reqs, `0` fails)

**Honest gap vs target (`p95 < 300ms` reads / `< 800ms` confirm):** Reads improved ~3x at the median (`170–230 ms`), and throughput jumped +48% with **0.00% errors**, but tail p95 on this single Docker Desktop laptop host (running Postgres + API + worker + simulator + Locust simultaneously) remained above the target because **Argon2id** (`memory_cost=19456`, `time_cost=2`) saturates CPU during concurrent `POST /v1/payments/confirm` calls. We deliberately did **not** weaken Argon2id parameters; multi-replica/dedicated-CPU deployment is required to meet the p95 target under 50 concurrent users.

### Quality, Coverage, Boundary & Security Checks
```text
docker compose exec -T api ruff check .
All checks passed!
RUFF_EXIT=0

docker compose exec -T api mypy app scripts tests
Success: no issues found in 120 source files
MYPY_EXIT=0

docker compose exec -T api python scripts/check_boundaries.py
Boundary check passed (/app/app/modules).
BOUND_EXIT=0

docker compose exec -T api pytest -q --cov=app --cov-report=term-missing
TOTAL                                      4214    297    93%
98 passed, 1 warning in 47.60s
COV_ALL_EXIT=0

docker compose exec -T api pytest -q tests/test_ledger_and_limits.py tests/test_ledger_concurrency.py tests/test_ledger_properties.py tests/test_payments_state_machine.py --cov=app.modules.ledger --cov=app.modules.limits --cov=app.modules.payments.state_machine --cov-branch --cov-report=term-missing
Name                                    Stmts   Miss Branch BrPart  Cover   Missing
-----------------------------------------------------------------------------------
app/modules/ledger/repository.py           49      0      2      0   100%
app/modules/ledger/schemas.py              59      0      2      0   100%
app/modules/ledger/service.py             145      2     68      0    99%   139-140
app/modules/limits/service.py              76      0     18      0   100%
app/modules/payments/state_machine.py      21      0      8      0   100%
-----------------------------------------------------------------------------------
TOTAL                                     486      2     98      0    99%
34 passed, 1 warning in 11.53s
COV_BRANCH_EXIT=0

docker compose exec -T api pip-audit -r requirements.lock
No known vulnerabilities found
AUDIT_EXIT=0

docker compose exec -T api python -m scripts.reset_demo
Nova Bank demo reset complete: {'created_alex': True, 'alex_posted_pesewas': 497950, 'alex_available_pesewas': 482750, 'global_net_sum': 0}
RESET_EXIT=0
```
*(Note: lines 139–140 of `ledger/service.py` — `get_journal_id_by_idempotency_ref` — are covered in the full suite, where `ledger/service.py` reports `145/145 = 100%`.)*

---

## 3. Known Risks & Open Items
- **Single-host dev latency under 50 concurrent users:** Reported honestly above; Argon2id hashing was intentionally kept strong.
- **`mypy` on `loadtests/locustfile.py`:** `locust` runs via the `locustio/locust` container and is not installed in the backend image; CI/local mypy checks `app scripts tests` (`120 source files`, exit `0`).
- **GitHub Actions CI billing lock (external):** Prior workflow runs could not start due to the account billing lock; all checks were verified locally inside Docker.
- **Missing reference docs (`DEC-006`)** and **`DEC-005` Flutter OTP screen reminder** remain documented.
- **Note on claims:** This review reports what was built and verified by the commands above; it does not claim the system is fully secure or compliant.
