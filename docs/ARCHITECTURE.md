# Ember Bank Backend — Architecture

This document describes the shipped **Ember Bank** backend (Group 8, GCTU HCI). All money is simulated in integer Ghana pesewas (`GHS`); no real banks, mobile money networks, billers, or SMS gateways are connected.

---

## 1. System Context

```mermaid
flowchart LR
    Client["Mobile / Web Client (paused app/)"] -->|HTTPS / REST + Bearer JWT| API["Ember Bank API (FastAPI, :8000)"]
    Staff["Back Office Client"] -->|HTTPS / REST + Staff JWT| API
    API -->|SQL / Least-Privilege emberbank_app| DB["PostgreSQL 16 (:5432)"]
    Worker["Background Worker"] -->|SQL / Outbox + Jobs| DB
    API -->|HTTP POST/GET| Sim["Provider Simulator (FastAPI, :8010)"]
    Worker -->|HTTP Poll / Recovery| Sim
    Sim -->|Signed HMAC-SHA256 Webhook| API
```

---

## 2. Deployment Topology (`docker-compose.yml`)

| Service | Container | Port | Database Role | Health Check |
| --- | --- | --- | --- | --- |
| PostgreSQL 16 | `emberbank-db` | `5432` | `emberbank_owner` (init/migrations) | `pg_isready` |
| Provider Simulator | `emberbank-simulator` | `8010` | None (in-memory demo store) | `GET /health` |
| API Server | `emberbank-api` | `8000` | Migrates as `emberbank_owner`, runs as `emberbank_app` (`--workers 2`, pool `15+15` per worker) | `GET /ready` (DB + Alembic head + simulator `/health`) |
| Background Worker | `emberbank-worker` | internal | `emberbank_app` | Fresh `/tmp/worker_heartbeat` + `SELECT 1` |

---

## 3. Modular Monolith (13 Modules)

Each module under `backend/app/modules/` follows strict layering: `router.py` -> `service.py` -> `repository.py` -> `models.py` (with `schemas.py` DTOs). `backend/scripts/check_boundaries.py` enforces via AST in CI that:
1. No module imports another module's `repository` or `models`.
2. No `router.py` imports `sqlalchemy`, `repository`, or `models`.
3. Only `ledger` imports `LedgerJournal`, `LedgerEntry`, or `Hold`.

```mermaid
flowchart TD
    subgraph CustomerAPI["Customer /v1 Routers"]
        ID["identity"]
        CU["customers"]
        AC["accounts"]
        RC["recipients"]
        BL["billing"]
        PM["payments"]
        NT["notifications"]
        DP["disputes"]
    end
    subgraph StaffAPI["Staff & External /v1 Routers"]
        BO["backoffice"]
        PR["providers"]
    end
    subgraph CoreDomain["Core Money & Compliance Services"]
        LG["ledger (sole money writer)"]
        LM["limits (versioned fees & limits)"]
        AU["audit (append-only trail)"]
    end
    PM --> LG
    PM --> LM
    PM --> ID
    PM --> RC
    PM --> BL
    PM --> PR
    PM --> AU
    AC --> LG
    AC --> AU
    ID --> CU
    ID --> AC
    ID --> LG
    ID --> AU
    DP --> PM
    DP --> NT
    DP --> AU
    BO --> CU
    BO --> AC
    BO --> LG
    BO --> PM
    BO --> DP
    BO --> PR
    BO --> ID
    BO --> AU
```

---

## 4. Data Model Summary (36 Application Tables + `alembic_version`)

Key database-enforced invariants (`backend/alembic/versions/20261214_0001_initial_schema.py`):
- **Append-only immutability:** `forbid_mutation()` triggers block `UPDATE`, `DELETE`, and `TRUNCATE` on `ledger_entries`, `ledger_journals`, and `audit_log` (blocking even `emberbank_owner`).
- **Zero-sum journals at commit:** `DEFERRABLE INITIALLY DEFERRED` constraint triggers verify every modified `journal_id` has `>= 2` entries and `SUM(signed_amount_pesewas) = 0`.
- **Least-privilege runtime role (`emberbank_app`):** `NOSUPERUSER NOCREATEDB NOCREATEROLE NOINHERIT`; `SELECT, INSERT` only on `ledger_journals`, `ledger_entries`, `audit_log`; `SELECT` only on `alembic_version`.
- **Integer minor units only:** All money columns are `BIGINT` pesewas with explicit `currency` (`GHS`).
- **Maker-checker DB guard:** `ck_maker_checker_distinct_staff` forbids `checker_staff_id = maker_staff_id`.
- **Unique idempotency & deduplication:** `(user_id, scope, key)` on `idempotency_keys`, `idempotency_ref` on `ledger_journals`, `dedupe_key` on `jobs`, `provider_event_id` on `webhook_receipts`, `transaction_id` on `ops_escalations`.

---

## 5. Payment Flow (Quote -> Confirm -> Settle / Recover)

```mermaid
sequenceDiagram
    participant C as Customer
    participant A as API (payments)
    participant D as PostgreSQL
    participant S as Provider Simulator
    participant W as Worker

    C->>A: POST /v1/payments/quotes
    A->>D: Check account, limits, available balance; insert Quote
    A-->>C: 201 Quote (amount, fee, total, expires_at)

    C->>A: POST /v1/payments/confirm (Idempotency-Key, quote_id, pin)
    A->>D: Phase A TX: lock IdempotencyKey & Quote, verify PIN (independent TX),<br/>reserve daily limit, insert Transaction (PROCESSING), place hold,<br/>insert OutboxEvent (PAYMENT_INITIATED) -> COMMIT
    A->>S: Phase B HTTP (no DB locks): POST /provider/payments
    alt Definitive SUCCESSFUL / FAILED
        A->>D: Phase C TX: capture_hold_and_post or release_hold + release limit -> COMMIT
    else Timeout / 5xx / PENDING
        A->>D: Retain hold, enqueue POLL_PROVIDER_STATUS job -> COMMIT
    else FAILED_AFTER_DEBIT
        A->>D: Capture debit, mark FAILED (IN_PROGRESS), enqueue REVERSE_TRANSACTION -> COMMIT
        W->>D: Post reversing journal referencing original settlement journal -> COMPLETED
    end
    S-->>A: Signed HMAC-SHA256 webhook (optional / async)
    W->>S: Poll / idempotent recovery submission if API crashed after Phase A
```

---

## 6. Canonical Transaction State Machine (`payments/state_machine.py`)

```mermaid
stateDiagram-v2
    [*] --> CREATED
    CREATED --> PROCESSING
    PROCESSING --> SUCCESSFUL
    PROCESSING --> FAILED
    SUCCESSFUL --> [*]
    FAILED --> [*]
```

External API status maps `CREATED | PROCESSING` -> `PENDING`, `SUCCESSFUL` -> `SUCCESSFUL`, `FAILED` -> `FAILED`, always paired with `money_deducted` (`bool`) and `reversal_status` (`NONE -> IN_PROGRESS -> COMPLETED`).

---

## 7. Known Limitations
- **Simulator persistence:** `simulator` holds payment records in memory; restarting it clears provider-side settlement records.
- **Dev-host Argon2id CPU saturation:** Under 50 concurrent users on a single dev laptop running Postgres + API + worker + simulator + Locust, `POST /v1/payments/confirm` is CPU-bound on Argon2id (`memory_cost=19456`). We deliberately did not weaken Argon2id parameters; horizontal API replicas solve this in deployment.
- **Rate-limit cleanup:** `rate_limit_events` rows are not yet pruned by a scheduled retention job.
- **Reference docs (`DEC-006`):** Only `reference/prototype/` is present in `reference/`; Group 8's proposal PDF/PPTX were not supplied on disk.
- **External CI lock:** GitHub Actions runs are blocked by an account billing lock; all checks are executed locally inside Docker.
