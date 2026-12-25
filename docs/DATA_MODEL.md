# Ember Bank Backend — Data Model Draft (Phase 0)

All monetary amounts are stored as **`BIGINT`** integer **pesewas** (`1 GH₵ = 100 pesewas`) paired with a 3-letter currency code (`GHS`). Zero floating-point columns exist anywhere in the schema. All timestamps are `TIMESTAMPTZ` in UTC.

---

## 1. Module Table Ownership Map (Enforced by CI Import Check)

| Module | Owned Tables |
| --- | --- |
| `identity` | `credentials`, `devices`, `sessions`, `otp_challenges`, `pending_registrations`, `rate_limit_events` |
| `customers` | `users` |
| `accounts` | `accounts` (read/status/freeze; balance columns synced only via `ledger` service) |
| `ledger` | `ledger_journals`, `ledger_entries`, `holds` (**sole writer** of money movements) |
| `limits` | `fee_limit_configs`, `daily_usage_rollups` (or ledger/tx aggregate via `limits` service) |
| `recipients` | `banks`, `recipients`, `external_directory_accounts` |
| `billing` | `billers`, `bill_customers`, `networks` |
| `payments` | `quotes`, `transactions`, `idempotency_keys`, `outbox_events`, `jobs`, `webhook_receipts` |
| `disputes` | `dispute_reports`, `dispute_events` |
| `notifications` | `alerts` |
| `backoffice` | `staff_users`, `staff_sessions`, `maker_checker_requests`, `reconciliation_runs`, `reconciliation_mismatches`, `ops_escalations` |
| `audit` | `audit_log` (append-only) |
| `providers` | `dev_state` (scenario config; simulator runs as a separate service with its own persistence/state) |

---

## 2. Database-Enforced Invariants (PostgreSQL Triggers & Constraints)

1. **Append-only `ledger_entries` & `audit_log` (No `UPDATE` or `DELETE`):**
   ```sql
   CREATE OR REPLACE FUNCTION forbid_mutation() RETURNS trigger AS $$
   BEGIN
     RAISE EXCEPTION '% is append-only; % is not allowed', TG_TABLE_NAME, TG_OP;
   END;
   $$ LANGUAGE plpgsql;

   CREATE TRIGGER trg_ledger_entries_append_only
     BEFORE UPDATE OR DELETE ON ledger_entries
     FOR EACH ROW EXECUTE FUNCTION forbid_mutation();

   CREATE TRIGGER trg_audit_log_append_only
     BEFORE UPDATE OR DELETE ON audit_log
     FOR EACH ROW EXECUTE FUNCTION forbid_mutation();
   ```
   Reversals are inserted as **new** `ledger_journals` + `ledger_entries` rows referencing `reverses_journal_id` / `reverses_entry_id`.

2. **Database-level zero-sum journal constraint (`DEFERRABLE INITIALLY DEFERRED`):**
   Each row in `ledger_entries` stores `signed_amount_pesewas` (`BIGINT NOT NULL CHECK (signed_amount_pesewas <> 0)`), where `CREDIT` > 0 and `DEBIT` < 0 (matching `entry_type` via check constraint: `(entry_type = 'CREDIT' AND signed_amount_pesewas > 0) OR (entry_type = 'DEBIT' AND signed_amount_pesewas < 0)`).
   At transaction commit, a deferred constraint trigger verifies:
   ```sql
   CREATE OR REPLACE FUNCTION enforce_balanced_journal() RETURNS trigger AS $$
   DECLARE
     net_sum BIGINT;
     entry_count INT;
   BEGIN
     SELECT COALESCE(SUM(signed_amount_pesewas), 0), COUNT(*)
       INTO net_sum, entry_count
       FROM ledger_entries
      WHERE journal_id = NEW.journal_id;
     IF entry_count < 2 OR net_sum <> 0 THEN
       RAISE EXCEPTION 'Unbalanced ledger journal %: count=%, net_sum=%',
         NEW.journal_id, entry_count, net_sum;
     END IF;
     RETURN NULL;
   END;
   $$ LANGUAGE plpgsql;

   CREATE CONSTRAINT TRIGGER trg_ledger_journal_balanced
     AFTER INSERT ON ledger_entries
     DEFERRABLE INITIALLY DEFERRED
     FOR EACH ROW EXECUTE FUNCTION enforce_balanced_journal();
   ```
   Any attempt — even via raw SQL — to commit an unbalanced journal fails at `COMMIT`.

3. **Deadlock-free deterministic locking:**
   `LedgerService` sorts all participating `account_id`s in ascending UUID order before issuing `SELECT ... FROM accounts WHERE id = ANY(:ids) ORDER BY id ASC FOR UPDATE`.

4. **System Accounts:**
   - `SYS-FUNDING` (`SYSTEM`): Demo funding & payroll inflows
   - `SYS-EXTERNAL-SETTLEMENT` (`SYSTEM`): Interbank external transfer settlement
   - `SYS-BILLER-SETTLEMENT` (`SYSTEM`): Utility & service biller settlement
   - `SYS-TELECOM-SETTLEMENT` (`SYSTEM`): Airtime provider settlement
   - `SYS-FEE-REVENUE` (`SYSTEM`): Fee revenue account
   - `SYS-SUSPENSE` (`SYSTEM`): Suspense / failed-after-debit & reconciliation adjustment clearing

---

## 3. Entity-Relationship Diagram

```mermaid
erDiagram
  users ||--|| credentials : authenticates
  users ||--o{ devices : registers
  users ||--o{ sessions : owns
  users ||--o{ otp_challenges : verifies
  otp_challenges ||--o| pending_registrations : initiates
  pending_registrations }o--o| users : creates
  users ||--o{ accounts : owns
  users ||--o{ recipients : saves
  users ||--o{ alerts : receives
  users ||--o{ dispute_reports : files
  users ||--o{ idempotency_keys : scopes

  devices ||--o{ sessions : binds
  accounts ||--o{ ledger_entries : records
  accounts ||--o{ holds : reserves
  accounts ||--o{ quotes : quotes
  accounts ||--o{ transactions : initiates

  ledger_journals ||--|{ ledger_entries : groups
  ledger_journals ||--o| ledger_journals : reverses
  transactions ||--o{ ledger_journals : posts
  transactions ||--o| holds : places
  transactions ||--o{ alerts : triggers
  transactions ||--o{ dispute_reports : disputed_by
  transactions ||--o| ops_escalations : escalates

  dispute_reports ||--o{ dispute_events : tracks
  banks ||--o{ recipients : destination_bank
  banks ||--o{ external_directory_accounts : hosts
  billers ||--o{ bill_customers : registers

  staff_users ||--o{ staff_sessions : holds
  staff_users ||--o{ maker_checker_requests : requests
  staff_users ||--o{ maker_checker_requests : approves
  reconciliation_runs ||--o{ reconciliation_mismatches : finds

  users {
    uuid id PK
    text full_name
    text mobile_number UK
    text email
    text region
    boolean consent_accepted
    timestamptz consent_accepted_at
    jsonb preferences
    timestamptz created_at
  }
  credentials {
    uuid user_id PK
    text pin_hash
    int failed_attempts
    timestamptz locked_until
    timestamptz pin_updated_at
  }
  devices {
    uuid id PK
    uuid user_id FK
    text device_fingerprint
    text device_name
    boolean is_trusted
    timestamptz last_seen_at
    timestamptz revoked_at
  }
  sessions {
    uuid id PK
    uuid user_id FK
    uuid device_id FK
    text refresh_token_hash UK
    uuid token_family_id
    timestamptz expires_at
    timestamptz revoked_at
    timestamptz last_activity_at
  }
  otp_challenges {
    uuid id PK
    uuid user_id FK
    text mobile_number
    text purpose
    text code_hash
    text dev_code_plaintext
    int attempts
    int max_attempts
    timestamptz expires_at
    timestamptz consumed_at
  }
  pending_registrations {
    uuid id PK
    uuid otp_challenge_id FK
    text full_name
    text mobile_number
    text region
    boolean consent_accepted
    timestamptz consent_accepted_at
    text pin_hash
    text device_fingerprint
    text device_name
    boolean is_existing_user_shadow
    text status
    uuid created_user_id FK
    timestamptz expires_at
    timestamptz completed_at
    timestamptz created_at
  }
  accounts {
    uuid id PK
    uuid user_id FK
    text account_number UK
    text account_name
    text account_type
    text status
    text currency
    bigint cached_posted_pesewas
    bigint cached_available_pesewas
    timestamptz frozen_at
    text freeze_reason
  }
  ledger_journals {
    uuid id PK
    uuid transaction_id FK
    uuid reverses_journal_id FK
    text idempotency_ref UK
    text journal_type
    text description
    timestamptz created_at
  }
  ledger_entries {
    uuid id PK
    uuid journal_id FK
    uuid account_id FK
    uuid reverses_entry_id FK
    text entry_type
    bigint signed_amount_pesewas
    text currency
    text description
    timestamptz created_at
  }
  holds {
    uuid id PK
    uuid account_id FK
    uuid transaction_id FK
    bigint amount_pesewas
    text currency
    text status
    timestamptz created_at
    timestamptz released_at
  }
  fee_limit_configs {
    uuid id PK
    int version UK
    boolean is_active
    bigint transfer_fee_tier1_pesewas
    bigint transfer_tier1_max_pesewas
    bigint transfer_fee_tier2_pesewas
    bigint bill_fee_pesewas
    bigint airtime_fee_pesewas
    bigint per_tx_limit_pesewas
    bigint daily_limit_pesewas
    timestamptz effective_from
  }
  quotes {
    uuid id PK
    uuid user_id FK
    uuid account_id FK
    int config_version
    text kind
    jsonb payload
    bigint amount_pesewas
    bigint fee_pesewas
    bigint total_pesewas
    text currency
    timestamptz expires_at
    timestamptz consumed_at
  }
  transactions {
    uuid id PK
    text reference UK
    uuid user_id FK
    uuid account_id FK
    uuid quote_id FK
    text idempotency_key
    text kind
    text type_label
    text direction
    text counterparty_name
    text internal_status
    text reversal_status
    boolean money_deducted
    bigint amount_pesewas
    bigint fee_pesewas
    bigint total_pesewas
    text currency
    text provider_ref
    jsonb extra_data
    text failure_reason
    timestamptz created_at
    timestamptz updated_at
  }
  idempotency_keys {
    uuid id PK
    uuid user_id FK
    text scope
    text key
    text state
    text request_hash
    int response_status
    jsonb response_body
    uuid transaction_id FK
    timestamptz created_at
  }
  outbox_events {
    uuid id PK
    text aggregate_type
    uuid aggregate_id
    text event_type
    jsonb payload
    timestamptz published_at
    timestamptz created_at
  }
  jobs {
    uuid id PK
    text job_type
    text dedupe_key UK
    jsonb payload
    text status
    int attempts
    int max_attempts
    timestamptz run_after
    timestamptz locked_at
    text last_error
    timestamptz created_at
  }
  webhook_receipts {
    uuid id PK
    text provider_event_id UK
    text signature
    timestamptz received_at
    jsonb payload
  }
  staff_users {
    uuid id PK
    text email UK
    text full_name
    text role
    text password_hash
    boolean is_active
    timestamptz created_at
  }
  staff_sessions {
    uuid id PK
    uuid staff_user_id FK
    text refresh_token_hash UK
    timestamptz expires_at
    timestamptz revoked_at
  }
  maker_checker_requests {
    uuid id PK
    text request_type
    uuid target_transaction_id FK
    uuid target_account_id FK
    bigint amount_pesewas
    text reason
    text status
    uuid maker_staff_id FK
    uuid checker_staff_id FK
    text checker_note
    timestamptz created_at
    timestamptz decided_at
  }
  reconciliation_runs {
    uuid id PK
    date run_date
    text status
    int provider_count
    int ledger_count
    int mismatch_count
    timestamptz started_at
    timestamptz completed_at
  }
  reconciliation_mismatches {
    uuid id PK
    uuid run_id FK
    text reference
    text provider_ref
    text mismatch_type
    bigint ledger_amount_pesewas
    bigint provider_amount_pesewas
    jsonb details
  }
  ops_escalations {
    uuid id PK
    uuid transaction_id FK
    text reason
    text status
    uuid assigned_staff_id FK
    text resolution_note
    timestamptz created_at
    timestamptz resolved_at
  }
  audit_log {
    uuid id PK
    text actor_type
    uuid actor_id
    text action
    text resource_type
    text resource_id
    jsonb details
    text request_id
    timestamptz created_at
  }
```

---

## 4. Key State Machines

### Transaction Internal Status vs. External API Status
- Allowed `internal_status` transitions (enforced in `payments/state_machine.py`):
  - `CREATED` -> `PROCESSING` | `FAILED`
  - `PROCESSING` -> `SUCCESSFUL` | `FAILED`
  - `SUCCESSFUL` -> *(terminal)*
  - `FAILED` -> *(terminal)*
- API mapping:
  - `CREATED` / `PROCESSING` -> API `status = "PENDING"`
  - `SUCCESSFUL` -> API `status = "SUCCESSFUL"`
  - `FAILED` -> API `status = "FAILED"`
- Allowed `reversal_status` transitions:
  - `NONE` -> `IN_PROGRESS` (only when `internal_status == 'FAILED'` and `money_deducted == True`, or via approved maker-checker reversal)
  - `IN_PROGRESS` -> `COMPLETED`
  - `COMPLETED` -> *(terminal)*

### Idempotency Key States (`idempotency_keys.state`)
- `IN_PROGRESS` -> `COMPLETED` (normal confirm flow)
- `VOID` (atomically inserted when `GET /v1/transactions/by-idempotency/{key}` finds no record; any subsequent `POST /v1/transactions/confirm` with that key MUST be rejected with `409 IDEMPOTENCY_KEY_VOIDED` and move zero money).

### Maker-Checker Request States
- `PENDING_APPROVAL` -> `APPROVED` (only if `checker_staff_id != maker_staff_id` and role in `{operations, supervisor}`, enforced both in service AND DB check constraint `CHECK (checker_staff_id IS NULL OR checker_staff_id <> maker_staff_id)`) | `REJECTED` | `EXECUTED`.

### Atomic Registration Verification & Anti-Enumeration Shadow Flow
1. `POST /v1/auth/register` validates inputs, rejects weak PINs, records `consent_accepted_at = now()`, hashes the PIN immediately with `Argon2id(pin + PIN_PEPPER)` (never storing plaintext PIN), and creates an `otp_challenges` row (`max_attempts = 5`, `expires_at = now() + 5m`) plus a `pending_registrations` row (`status = 'PENDING'`).
2. If `mobile_number` already exists in `users`, `is_existing_user_shadow` is set to `true` and the exact same `202` response shape (`registration_challenge_id`, `otp_required: true`) is returned without leaking registration status.
3. `POST /v1/auth/register/verify` locks the `pending_registrations` row (`FOR UPDATE`):
   - If `status == 'COMPLETED'`, it returns the already-created user/session outcome idempotently (or rejects replay if a different challenge/state applies) without creating a second account or a second `GH₵ 1,000.00` credit.
   - If `is_existing_user_shadow` is `true` (or `UNIQUE(users.mobile_number)` would conflict), verification rejects without creating a duplicate account or opening credit.
   - Otherwise, it verifies the OTP (checking `expires_at` and incrementing `attempts` atomically against `max_attempts`), inserts the user with `consent_accepted_at`, creates the `Everyday Account`, calls `LedgerService` with `idempotency_ref = "opening-credit:<user_id>"` (DB-unique constraint prevents a second `GH₵ 1,000.00` credit even under concurrent/retried requests), marks `status = 'COMPLETED'`, trusts the device, and issues tokens.
