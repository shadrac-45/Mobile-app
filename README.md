# Nova Bank Backend (Group 8, GCTU HCI)

Backend-only modular monolith for **Nova Bank** (fictional retail mobile banking app for Group 8, GCTU HCI). Built with Python 3.12, FastAPI, Pydantic v2, SQLAlchemy 2, Alembic, PostgreSQL 16, a separate background worker, and a standalone provider simulator.

> `app/` (earlier Flutter scaffold) is **paused and untouched** per `docs/DECISIONS.md` (`DEC-002`). `reference/` is read-only. All money/data is simulated; no real banks, networks, billers, or SMS providers are connected.

---

## Repository Layout

- `backend/` — 13-module FastAPI modular monolith (`identity`, `customers`, `accounts`, `ledger`, `payments`, `recipients`, `billing`, `disputes`, `notifications`, `limits`, `backoffice`, `audit`, `providers`), Alembic migrations with DB-enforced immutability & balance triggers, worker, lock files, boundary checker, and pytest suite
- `simulator/` — Standalone provider simulator FastAPI service (port `8010`)
- `docs/` — [DATA_MODEL.md](docs/DATA_MODEL.md), [API_CONTRACT_DRAFT.md](docs/API_CONTRACT_DRAFT.md), [IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md), [DECISIONS.md](docs/DECISIONS.md), and `docs/reviews/`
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
- **`db`** — PostgreSQL 16 on `localhost:5432` (tables owned by `novabank_owner`; runtime connects as non-owner `novabank_app`)
- **`simulator`** — Provider simulator on `http://localhost:8010/health`
- **`api`** — Runs `alembic upgrade head` as `novabank_owner`, then serves FastAPI as `novabank_app` on `http://localhost:8000` (`/health`, `/ready`, `/metrics`)
- **`worker`** — Background worker connecting as `novabank_app` with live DB + heartbeat health check

---

## Running Verification Checks Locally

```bash
docker compose exec -T api ruff check .
docker compose exec -T api mypy app scripts tests
docker compose exec -T api python scripts/check_boundaries.py
docker compose exec -T api alembic downgrade base
docker compose exec -T api alembic upgrade head
docker compose exec -T api pytest -v
docker compose exec -T api pip-audit -r requirements.lock
```

### Regenerate Hash-Pinned Lock Files

```bash
docker run --rm -v "$PWD:/repo" -w /repo python:3.12-slim sh backend/scripts/lock.sh
```
