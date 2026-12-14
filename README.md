# Nova Bank (Group 8, GCTU HCI)

Nova Bank is a fictional mobile banking product built by Group 8 for the GCTU Human-Computer Interaction course. It pairs a Flutter app (Android + Web) with a Python/FastAPI modular monolith, a PostgreSQL double-entry ledger, and a PostgreSQL-backed background worker.

> All balances, accounts, banks, billers, telecom networks, and OTP codes are **simulated demo data**. No real funds or external banking rails are connected.

---

## Repository Layout

- `app/` — Flutter client (Android + Web), feature-first architecture with Riverpod, `go_router`, `dio`, `flutter_secure_storage`, and `local_auth`
- `backend/` — FastAPI modular monolith (`app/modules/*`), SQLAlchemy 2 models, Alembic migrations, seed/reset scripts, and worker (`app/worker/main.py`)
- `docs/` — Architecture ([ARCHITECTURE.md](docs/ARCHITECTURE.md)), decision log ([DECISIONS.md](docs/DECISIONS.md)), implementation plan ([IMPLEMENTATION_PLAN.md](docs/IMPLEMENTATION_PLAN.md)), and phase reviews (`docs/reviews/`)
- `reference/` — Read-only original HTML/CSS/JS prototype
- `docker-compose.yml` — One-command local stack (`db`, `api`, `worker`)
- `AGENTS.md` — Standing security, money-safety, UI, and engineering rules

---

## Quick Start (One Command)

Prerequisites: Docker Desktop (with Docker Compose) and Flutter (stable).

```bash
docker compose up --build
```

This starts:
1. **`db`** — PostgreSQL 16 on `localhost:5432`
2. **`api`** — Automatically runs `alembic upgrade head`, runs the idempotent demo seed (`Alex Mensah`), and serves FastAPI at `http://localhost:8000` (health check: `http://localhost:8000/health`)
3. **`worker`** — Background job runner polling the `jobs` table in PostgreSQL

### Demo Account Baseline
- **Customer:** Alex Mensah (`0245550101`)
- **Account:** Everyday Account (`•••• 4756`)
- **Available Balance:** `GH₵ 4,827.50` (`GH₵ 4,979.50` posted minus `GH₵ 152.00` active hold for pending Volta Power Co. bill)
- **Demo PIN:** `1234` (Argon2id-hashed in PostgreSQL)

### Reset Demo Data (One Command)

```bash
docker compose exec api python -m scripts.reset_demo
```

---

## Running Verification Suites

### Backend (inside Docker against live PostgreSQL)
```bash
docker compose exec api ruff check .
docker compose exec api mypy app scripts tests
docker compose exec api pytest -v
```

### Flutter App
```bash
cd app
flutter pub get
flutter analyze
flutter test
# Run on Android emulator/device or Chrome web for classroom projection:
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8000
```
