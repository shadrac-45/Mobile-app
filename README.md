# Ember Bank Backend (Group 8, GCTU HCI)

Backend-only modular monolith for **Ember Bank** (fictional retail mobile banking app for Group 8, GCTU HCI). Built with Python 3.12, FastAPI, Pydantic v2, SQLAlchemy 2, Alembic, PostgreSQL 16, a separate background worker, and a standalone provider simulator.

> `app/` (earlier Flutter scaffold) is **paused and untouched** per `docs/DECISIONS.md` (`DEC-002`). `reference/` is read-only. All money/data is simulated; no real banks, networks, billers, or SMS providers are connected.

---

## Repository Layout

- `backend/` — 13-module FastAPI modular monolith (`identity`, `customers`, `accounts`, `ledger`, `payments`, `recipients`, `billing`, `disputes`, `notifications`, `limits`, `backoffice`, `audit`, `providers`), Alembic migrations with DB-enforced immutability & balance triggers, worker, lock files, boundary checker, OpenAPI exporter, backup/restore test, Locust load test, and pytest suite
- `simulator/` — Standalone provider simulator FastAPI service (port `8010`)
- `openapi.json` — Deterministically exported OpenAPI 3.1 contract (`59` paths)
- `docs/` — [ARCHITECTURE.md](docs/ARCHITECTURE.md), [THREAT_MODEL.md](docs/THREAT_MODEL.md), [RUNBOOK.md](docs/RUNBOOK.md), [DATA_MODEL.md](docs/DATA_MODEL.md), [API_CONTRACT_DRAFT.md](docs/API_CONTRACT_DRAFT.md), [IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md), [DECISIONS.md](docs/DECISIONS.md), and `docs/reviews/phase-0.md` .. `phase-6-backend.md`
- `reference/` — Read-only prototype reference
- `app/` — Paused Flutter scaffold (excluded from backend work and CI)
- `docker-compose.yml` — 4-service local stack (`db`, `simulator`, `api`, `worker`), each with health checks
- `AGENTS.md` — Standing engineering rules

---

## Quick Start (Clean Clone)

Prerequisites: Docker Desktop (with Docker Compose v2+).

```bash
git clone https://github.com/shadrac-45/Mobile-app.git
cd Mobile-app
docker compose up -d --build --wait
docker compose ps
```

All 4 services report `(healthy)`:
- **`db`** — PostgreSQL 16 on `localhost:5432` (tables owned by `emberbank_owner`; runtime connects as non-owner `emberbank_app`)
- **`simulator`** — Provider simulator on `http://localhost:8010/health`
- **`api`** — Runs `alembic upgrade head` as `emberbank_owner`, then serves FastAPI (`--workers 2`) as `emberbank_app` on `http://localhost:8000` (`/health`, `/ready`, `/metrics`)
- **`worker`** — Background worker connecting as `emberbank_app` processing outbox events, pending polls, reversals, and stuck escalations

### Reset & Seed Demo Data

```bash
docker compose exec -T api python -m scripts.reset_demo
```

Seeded demo accounts (dev/demo only):
- Customer: Alex Mensah — mobile `0245550101`, PIN `1234`, balance `GH₵ 4,827.50` available (`482750` pesewas)
- Staff (`StaffDemo!2026`): `support@emberbank.demo`, `ops@emberbank.demo`, `supervisor@emberbank.demo`

---

## Verification, Coverage & Operations Commands

```bash
# Lint, strict typing, module boundaries, dependency audit
docker compose exec -T api ruff check .
docker compose exec -T api mypy app scripts tests
docker compose exec -T api python scripts/check_boundaries.py
docker compose exec -T api pip-audit -r requirements.lock

# Migrations down and up
docker compose exec -T api alembic downgrade base
docker compose exec -T api alembic upgrade head

# Full test suite + overall coverage
docker compose exec -T api pytest --cov=app --cov-report=term-missing

# 100% branch coverage on ledger, limits, and payments state machine
docker compose exec -T api pytest tests/test_ledger_and_limits.py tests/test_ledger_concurrency.py tests/test_ledger_properties.py tests/test_payments_state_machine.py --cov=app.modules.ledger --cov=app.modules.limits --cov=app.modules.payments.state_machine --cov-branch --cov-report=term-missing

# Export OpenAPI contract
docker compose exec -T api python -m scripts.export_openapi /tmp/openapi.json
docker compose cp api:/tmp/openapi.json ./openapi.json

# Backup & restore verification
sh backend/scripts/backup_restore_test.sh

# Locust 50-user load test
docker compose exec -T api python -m loadtests.prepare_loadtest /tmp/loadtest_users.json
docker compose cp api:/tmp/loadtest_users.json ./backend/loadtests/tmp_users.json
docker run --rm --network hci_default -v "$PWD/backend/loadtests:/mnt/loadtests:ro" \
  -e LOADTEST_DATA_FILE=/mnt/loadtests/tmp_users.json \
  locustio/locust -f /mnt/loadtests/locustfile.py --headless --host http://api:8000 -u 50 -r 10 -t 30s
rm -f ./backend/loadtests/tmp_users.json
docker compose exec -T api python -m scripts.reset_demo

# Regenerate hash-pinned lock files
docker run --rm -v "$PWD:/repo" -w /repo python:3.12-slim sh backend/scripts/lock.sh
```
