# Ember Bank Backend — Operations Runbook

## 1. Starting & Checking Health

```bash
docker compose up -d --build --wait
docker compose ps
```

Check endpoints:
- `GET http://localhost:8000/health` — API process liveness
- `GET http://localhost:8000/ready` — verifies PostgreSQL, Alembic head, and simulator `/health`
- `GET http://localhost:8000/metrics` — Prometheus metrics
- `GET http://localhost:8010/health` — Provider simulator liveness

All 4 containers must show `(healthy)`.

---

## 2. Demo Reset & Seeded Credentials

To wipe all test data, re-run migrations down/up, and restore the clean demo baseline:

```bash
docker compose exec -T api python -m scripts.reset_demo
```

Expected output:
```text
Ember Bank demo reset complete: {'created_alex': True, 'alex_posted_pesewas': 497950, 'alex_available_pesewas': 482750, 'global_net_sum': 0}
```

### Seeded Demo Accounts (dev/demo only — never use in production)
- **Customer:** Alex Mensah — mobile `0245550101`, PIN `1234`, account `1029384756` (`•••• 4756`), available `GH₵ 4,827.50`
- **Staff (`StaffDemo!2026`):**
  - `support@emberbank.demo` (`support`)
  - `ops@emberbank.demo` (`operations`)
  - `supervisor@emberbank.demo` (`supervisor`)

---

## 3. Common Failure & Recovery Procedures

### Stuck `PENDING` Transactions & Escalations
1. Never manually `UPDATE` or `DELETE` `ledger_entries` (blocked by DB triggers).
2. Inspect open escalations via `GET /v1/backoffice/escalations` (`operations` or `supervisor` JWT).
3. Query the provider simulator at `GET http://localhost:8010/provider/payments/{reference}`.
4. If the provider still reports `PROCESSING`, resolve via `POST /provider/payments/{reference}/resolve` (with `status`: `SUCCESSFUL`, `FAILED`, or `FAILED_AFTER_DEBIT` and `send_webhook: true`) or wait for the worker's `POLL_PROVIDER_STATUS` job.
5. Check `emberbank-worker` logs if jobs are not progressing:
   ```bash
   docker compose logs --tail=100 worker
   ```

### Outbox / API Crash Recovery
If `emberbank-api` crashes between Phase A DB commit and Phase B simulator call, `emberbank-worker` automatically picks up the unpublished `PAYMENT_INITIATED` row from `outbox_events`, enqueues `POLL_PROVIDER_STATUS`, submits to the simulator idempotently by `reference`, and settles/releases/reverses the hold.

### Manual Adjustments & Reversals (Maker-Checker)
1. `support`, `operations`, or `supervisor` submits `POST /v1/backoffice/maker-checker` (`REVERSAL`, `CREDIT_ADJUSTMENT`, or `DEBIT_ADJUSTMENT`).
2. A **different** `operations` or `supervisor` user approves via `POST /v1/backoffice/maker-checker/{id}/approve` (self-approval returns `403 MAKER_CHECKER_SELF_APPROVAL_FORBIDDEN`).
3. Ledger postings execute strictly through `LedgerService` against `SYS-SUSPENSE` (or reversing the original settlement journal).

### Daily Reconciliation
1. Run `POST /v1/backoffice/reconciliation/run` (`operations` or `supervisor`).
2. Inspect `mismatches` (`MISSING_IN_LEDGER`, `MISSING_IN_PROVIDER`, `AMOUNT_MISMATCH`, `STATUS_MISMATCH`).
3. Investigate any mismatch using `GET /v1/backoffice/audit-log` (`supervisor` only) and `GET /provider/settlements?include_all=true`.

### Account Lockout
After 3 consecutive wrong PIN attempts, the customer account is locked for 15 minutes (`423 ACCOUNT_LOCKED`). Customers recover via the OTP-verified PIN reset flow (`/v1/auth/pin/reset/request` -> `/v1/auth/verify-code` -> `/v1/auth/pin/reset/confirm`), which clears `failed_attempts` and `locked_until` and revokes all existing sessions.

---

## 4. Backup & Restore Verification

Run against the running Docker Compose stack:

```bash
sh backend/scripts/backup_restore_test.sh
```

The script dumps `emberbank` with `pg_dump -Fc`, restores into `emberbank_restore_test`, verifies 36 application tables (+ `alembic_version`), Alex Mensah's posted/available balances (`497950` / `482750`), global ledger net sum (`0`), and all immutability/balance triggers (`>= 6`), then drops the temporary database.

---

## 5. Production Startup Safety Guard

When `APP_ENV=production`, both `api` and `worker` refuse to start if:
- `DEV_TOOLS_ENABLED=true`
- `SCENARIO_SWITCH_ENABLED=true`
- `DEFAULT_SCENARIO != auto`
- `JWT_SECRET_KEY`, `PIN_PEPPER`, or `WEBHOOK_SECRET` is empty, `< 32` characters, or contains default markers (`dev-only`, `change-me`, `placeholder`, `example`)
- `DATABASE_URL` uses a privileged role (`emberbank_owner`, `postgres`) or a default dev password.

---

## 6. Exporting OpenAPI Contract

```bash
docker compose exec -T api python -m scripts.export_openapi /tmp/openapi.json
docker compose cp api:/tmp/openapi.json ./openapi.json
```
