# Phase 1 Review — Project Setup, Database, Migrations, Seed & CI

## 1. What Was Built
- **Repository structure:** Organized to match the specification: `app/`, `backend/`, `docs/`, `reference/prototype/` (read-only original prototype), `docker-compose.yml`, `.github/workflows/ci.yml`, `.env.example`, `.gitignore`, `README.md`, `AGENTS.md`.
- **Pinned dependencies (checked live against PyPI & pub.dev):**
  - Backend (`backend/requirements.txt`, `backend/requirements-dev.txt`): `fastapi==0.168.0`, `uvicorn==0.56.0`, `pydantic==2.14.4`, `pydantic-settings==2.16.4`, `sqlalchemy==2.1.10`, `alembic==1.20.1`, `psycopg==3.3.10`, `psycopg-binary==3.3.10`, `argon2-cffi==25.1.0`, `PyJWT==2.15.1`, `httpx==0.29.0`, `pytest==9.2.0`, `pytest-asyncio==1.5.0`, `ruff==0.17.7`, `mypy==2.4.1`.
  - Flutter (`app/pubspec.yaml`): `flutter_riverpod: 3.5.0`, `go_router: 18.2.0`, `dio: 5.11.1`, `flutter_secure_storage: 11.2.0`, `local_auth: 3.0.3`, `connectivity_plus: 7.3.2`, `uuid: 4.7.0`, `intl: 0.20.2` (SDK-pinned by `flutter_localizations`), `flutter_lints: 6.0.0`, `mocktail: 1.0.5`.
- **Database schema & Alembic migration (`backend/app/db/models.py`, `backend/alembic/versions/20261214_0001_initial_schema.py`):**
  - 22 PostgreSQL tables: `users`, `credentials`, `devices`, `sessions`, `otp_challenges`, `accounts`, `quotes`, `ledger_entries`, `transactions`, `holds`, `idempotency_keys`, `recipients`, `banks`, `billers`, `bill_customers`, `networks`, `alerts`, `dispute_reports`, `dispute_events`, `audit_log`, `jobs`, `dev_state`.
  - All monetary columns use `BIGINT` (`*_pesewas`); all timestamps use `TIMESTAMPTZ` in UTC; DB check constraints enforce positive amounts, balanced totals, valid statuses, and immutable ledger directions.
- **Idempotent seed & one-command demo reset (`backend/scripts/seed.py`, `backend/scripts/reset_demo.py`):**
  - Seeds system accounts (`SYS-FUNDING`, `SYS-CLEARING`, `SYS-FEE-REVENUE`), 3 fictional banks, 9 billers across 4 categories, 3 bill customer refs, 2 telecom networks, and demo customer **Alex Mensah** (`Everyday Account`, `•••• 4756`, Argon2id-hashed demo PIN `1234`, 2 saved recipients, 4 seeded transactions, 1 active `GH₵ 152.00` hold on pending `Volta Power Co.`, 2 alerts, ledger-derived posted balance `497,950` pesewas minus `15,200` hold = **`482,750` pesewas / `GH₵ 4,827.50` available**).
- **One-command local stack (`docker-compose.yml`, `backend/Dockerfile`, `backend/scripts/entrypoint.sh`, `backend/app/worker/main.py`):**
  - `docker compose up --build` starts `db` (Postgres 16), `api` (runs `alembic upgrade head`, idempotent seed, and Uvicorn on port 8000 with `/health`), and `worker` (polls `jobs` using `FOR UPDATE SKIP LOCKED`).
- **Flutter scaffold (`app/`):** Android + Web project with Riverpod + `go_router` + Nova Bank logo asset (`app/assets/images/nova-bank-logo.png`).
- **CI (`.github/workflows/ci.yml`):** Backend lint (`ruff`), strict type check (`mypy`), Alembic migration + seed, `pytest`; Flutter `pub get`, `flutter analyze`, `flutter test`.

---

## 2. Commands Run & Real Output

### Clean-Volume One-Command Stack Startup
```powershell
docker compose down -v
docker compose up -d --build --wait
docker compose ps
```
Output:
```text
 Container novabank-db Healthy
 Container novabank-api Healthy
 Container novabank-worker Healthy

NAME              IMAGE                COMMAND                  SERVICE   CREATED          STATUS                    PORTS
novabank-api      hci-api              "/app/scripts/entryp…"   api       31 seconds ago   Up 21 seconds (healthy)   0.0.0.0:8000->8000/tcp, [::]:8000->8000/tcp
novabank-db       postgres:16-alpine   "docker-entrypoint.s…"   db        31 seconds ago   Up 28 seconds (healthy)   0.0.0.0:5432->5432/tcp, [::]:5432->5432/tcp
novabank-worker   hci-worker           "python -m app.worke…"   worker    30 seconds ago   Up 1 second               8000/tcp
```

### API Health & Worker Logs
```powershell
(Invoke-WebRequest -UseBasicParsing http://localhost:8000/health).Content
docker compose logs --tail=10 worker
```
Output:
```text
{"status":"ok","database":"connected","environment":"development"}
novabank-worker  | 2026-12-14 00:46:21,316 INFO [nova-worker] Worker started (poll_interval=2.0s, env=development).
```

### Backend Lint, Typecheck & One-Command Demo Reset
```powershell
docker compose exec -T api ruff check .
docker compose exec -T api mypy app scripts tests
docker compose exec -T api python -m scripts.reset_demo
```
Output:
```text
All checks passed!
Success: no issues found in 26 source files
Nova Bank demo reset complete: {'created_alex': True, 'alex_posted_pesewas': 497950, 'alex_available_pesewas': 482750}
```

### Flutter Dependencies, Static Analysis & Tests
```powershell
cd app
flutter pub get
flutter analyze
flutter test
```
Output:
```text
Changed 70 dependencies!
Analyzing app...
No issues found! (ran in 165.6s)
00:00 +0: loading C:/Users/HP/Desktop/HCI/app/test/widget_test.dart
00:00 +0: NovaBankApp renders root shell cleanly
00:04 +1: All tests passed!
```

---

## 3. Test Results
```powershell
docker compose exec -T api pytest -v
```
Output:
```text
============================= test session starts ==============================
platform linux -- Python 3.12.16, pytest-9.2.0, pluggy-1.7.0 -- /usr/local/bin/python3.12
collecting ... collected 4 items

tests/test_phase1_setup.py::test_health_endpoint_connects_to_db PASSED   [ 25%]
tests/test_phase1_setup.py::test_all_required_tables_exist PASSED        [ 50%]
tests/test_phase1_setup.py::test_seed_creates_alex_mensah_with_balanced_double_entry_ledger PASSED [ 75%]
tests/test_phase1_setup.py::test_seed_is_idempotent PASSED               [ 100%]

========================= 4 passed, 1 warning in 6.33s =========================
```
Flutter: `1/1` widget test passed (`flutter test`).

---

## 4. Screenshots
Not applicable in Phase 1 (Flutter design system & UI component gallery are built in Phase 4).

---

## 5. What Is Not Done
- Authentication, sessions, OTP inbox, and IDOR security tests (Phase 2).
- Ledger service, transaction confirmation engine, provider adapters, disputes, and worker job handlers (Phase 3).
- Flutter design system tokens, `IBM Plex Sans` font bundle, selective glass components, and screens (Phases 4–6).
- `docs/HCI_TRACEABILITY.md` (Phase 7).
- Remote Git push: local Git repository is initialized and committed, but no remote URL is configured yet.

---

## 6. Known Risks
1. **No remote repository configured:** `git push` cannot execute until a remote URL (e.g., GitHub) is added.
2. **Starlette/httpx deprecation notice:** `fastapi==0.168.0` / `starlette==1.10.0` emitted a non-blocking `StarletteDeprecationWarning` suggesting `httpx2` for `TestClient`; tests pass cleanly and we can monitor this if upgrading.
3. **`proposal.pdf` / reference markdown docs still absent:** Scope follows Prompt Section 3 strictly per `docs/DECISIONS.md` (`DEC-002`, `DEC-003`).
