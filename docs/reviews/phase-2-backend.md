# Phase 2 Backend Review — Ledger, Holds, Limits & Demo Seeding

## 1. What Was Built
1. **Hash-Pinned Dependencies Updated:**
   - Added `argon2-cffi==25.1.0` to `backend/requirements.in` and `hypothesis==6.173.3` to `backend/requirements-dev.in`; regenerated hash-pinned lock files via `backend/scripts/lock.sh` inside `python:3.12-slim`.
2. **Internal `accounts` Service Layer (`backend/app/modules/accounts/`):**
   - `AccountSnapshot` DTO, `AccountRepository` (with `lock_by_ids_ordered()` issuing `SELECT ... ORDER BY id ASC FOR UPDATE` to prevent deadlocks), and `AccountService` wrapping all account reads, locking, creation, and cached-balance sync cleanly across module boundaries.
3. **Double-Entry `ledger` Module (`backend/app/modules/ledger/`):**
   - Sole writer of `ledger_journals`, `ledger_entries`, and `holds` (verified by `check_boundaries.py`).
   - Strict positive integer pesewas validation (rejects booleans, floats, strings, zero, and negative values).
   - `LedgerService.post_journal()` — idempotent via `idempotency_ref`, deterministic ascending-UUID locking, currency mismatch check, frozen-account debit rejection (`ACCOUNT_FROZEN`), insufficient available balance rejection (`INSUFFICIENT_FUNDS`), balanced zero-sum assertion, atomic cached balance sync.
   - `LedgerService.post_reversal_journal()` — appends balancing mirror entries referencing `reverses_journal_id` and `reverses_entry_id`.
   - `LedgerService.place_hold()`, `capture_hold_and_post()`, and `release_hold()` — atomic hold lifecycle (`ACTIVE -> CAPTURED | RELEASED`) with idempotency and conflict guards (`INVALID_STATE_TRANSITION`).
4. **Versioned `limits` Module (`backend/app/modules/limits/`):**
   - Default config v1: transfers `100` pesewas (`GH₵ 1.00`) up to `50_000` pesewas (`GH₵ 500.00`), `250` pesewas (`GH₵ 2.50`) above; bills `200` pesewas (`GH₵ 2.00`); airtime `0` pesewas (free); per-tx limit `500_000` pesewas (`GH₵ 5,000.00`); daily limit `1_000_000` pesewas (`GH₵ 10,000.00`).
   - `calculate_fee_and_total()`, `check_limits()`, `reserve_daily_limit()` (race-safe PostgreSQL `INSERT ... ON CONFLICT DO NOTHING` + `SELECT ... FOR UPDATE`), and `release_daily_limit()`.
   - Stable error codes: `INVALID_AMOUNT`, `LIMIT_CONFIG_MISSING`, `PER_TX_LIMIT_EXCEEDED`, `DAILY_LIMIT_EXCEEDED`.
5. **Demo Seeding Through `LedgerService` (`backend/scripts/seed.py`, `backend/scripts/reset_demo.py`):**
   - Refuses to run when `APP_ENV=production`.
   - Seeds fee/limit config v1, all 6 system accounts (`SYS-FUNDING`, `SYS-EXTERNAL-SETTLEMENT`, `SYS-BILLER-SETTLEMENT`, `SYS-TELECOM-SETTLEMENT`, `SYS-FEE-REVENUE`, `SYS-SUSPENSE`), 3 banks, 3 external directory accounts, 9 billers, 3 bill customers, 2 telecom networks, `dev_state`, and **Alex Mensah** (`0245550101`, `Everyday Account`, `1029384756`, demo PIN `1234` Argon2id+pepper-hashed, 2 saved recipients, 4 historical transactions, 2 alerts).
   - Every balance and active hold is created strictly via `LedgerService.post_journal()` and `LedgerService.place_hold()` (`posted = 497_950`, `active_hold = 15_200`, `available = 482_750` / `GH₵ 4,827.50`, `global_net_sum = 0`).
   - `reset_demo.py` resets cleanly via `alembic downgrade base` + `alembic upgrade head` (preserving DB append-only/no-truncate triggers) and re-seeds via `LedgerService`.
6. **Paused `app/` and `reference/`:** Left completely untouched (`git status -s app reference` is empty).

---

## 2. Commands Run & Real Output

```text
=== RUFF ===
All checks passed!
=== MYPY ===
Success: no issues found in 106 source files
=== BOUNDARIES ===
Boundary check passed (/app/app/modules).
=== RESET & DOUBLE SEED ===
INFO  [alembic.runtime.migration] Running downgrade 20261214_0001 -> , Initial Nova Bank backend schema (36 tables, DB triggers, least-privilege app role).
INFO  [alembic.runtime.migration] Running upgrade  -> 20261214_0001, Initial Nova Bank backend schema (36 tables, DB triggers, least-privilege app role).
Nova Bank demo reset complete: {'created_alex': True, 'alex_posted_pesewas': 497950, 'alex_available_pesewas': 482750, 'global_net_sum': 0}
Nova Bank seed complete: {'created_alex': False, 'alex_posted_pesewas': 497950, 'alex_available_pesewas': 482750, 'global_net_sum': 0}
=== PIP-AUDIT ===
No known vulnerabilities found
```

### Pytest + Branch Coverage (`pytest -v --cov=app.modules.ledger --cov=app.modules.limits --cov-branch --cov-report=term-missing`)
```text
Name                               Stmts   Miss Branch BrPart  Cover   Missing
------------------------------------------------------------------------------
app/modules/ledger/__init__.py         0      0      0      0   100%
app/modules/ledger/models.py          38      0      0      0   100%
app/modules/ledger/repository.py      49      0      2      0   100%
app/modules/ledger/router.py           2      0      0      0   100%
app/modules/ledger/schemas.py         59      0      2      0   100%
app/modules/ledger/service.py        142      0     68      0   100%
app/modules/limits/__init__.py         0      0      0      0   100%
app/modules/limits/models.py          28      0      0      0   100%
app/modules/limits/repository.py      32      0      0      0   100%
app/modules/limits/router.py           2      0      0      0   100%
app/modules/limits/schemas.py         34      0      0      0   100%
app/modules/limits/service.py         76      0     18      0   100%
------------------------------------------------------------------------------
TOTAL                                462      0     90      0   100%
======================== 37 passed, 1 warning in 12.37s ========================
```

### Tests Verified in Phase 2 (37 Total Passed)
- `test_ledger_and_limits.py` (5 tests): integer pesewa enforcement, idempotency, error branches, reversals, holds (`place`/`capture`/`release`), tiered fees, per-tx/daily limits, reserve/release, idempotent seed & production refusal.
- `test_ledger_concurrency.py` (4 tests against live PostgreSQL):
  - 20 concurrent debits of `2_000` on `10_000` -> exactly 5 `OK`, 15 `INSUFFICIENT_FUNDS`, balance `0`, global sum `0`.
  - 20 concurrent holds of `2_000` on `10_000` -> exactly 5 `OK`, 15 `INSUFFICIENT_FUNDS`, available `0`.
  - 16 concurrent bidirectional transfers (`A <-> B`) -> zero deadlocks, total conserved, global sum `0`.
  - 10 concurrent daily-limit reservations of `300_000` against `1_000_000` -> exactly 3 `OK`, 7 `DAILY_LIMIT_EXCEEDED`.
- `test_ledger_properties.py` (Hypothesis, 20 randomized sequences against live PostgreSQL): global net sum always `0`, every customer account `posted >= 0`, `active_holds >= 0`, `available == posted - active_holds >= 0`, cached balances always match live SQL sums.
- All 27 Phase 1 tests (boundaries, raw SQL DB protections, production guard, Problem Details, redaction, `/health`/`/ready`/`/metrics`) remain green.

---

## 3. What Is Not Done (Deferred to Phases 3–6)
- Identity, Argon2id+pepper authentication endpoints, registration OTP flow, sessions, JWT rotation, rate limiting, and security tests (Phase 3).
- Payments state machine, quotes/confirm API, transactional outbox, worker handlers, signed webhooks, and provider simulator scenarios (Phase 4).
- History, alerts, disputes, back office RBAC, maker-checker, and daily reconciliation (Phase 5).
- Locust load testing, backup/restore drill, `docs/THREAT_MODEL.md`, `docs/RUNBOOK.md`, final `docs/ARCHITECTURE.md`, and `openapi.json` export (Phase 6).

---

## 4. Known Risks
1. **GitHub Actions billing lock (external):** Prior push failed to start GitHub Actions due to the account billing lock (`The job was not started because your account is locked due to a billing issue.`). All CI steps pass locally inside Docker.
2. **Missing `reference/` docs & proposal (`DEC-006`):** Still open until added to `reference/`.
3. **Starlette/httpx deprecation warning:** Non-blocking `StarletteDeprecationWarning` in `TestClient` suggesting `httpx2`.
