# Nova Bank — System Architecture (Phase 0 Draft)

> **Status:** Phase 0 Draft (no application code written yet). Will be kept synchronized with implementation across Phases 1–7.

---

## 1. Purpose & Context

**Nova Bank** is a fictional retail mobile banking product built by Group 8 (GCTU HCI course). It turns the Group 8 HTML/CSS/JS prototype into a persistent full-stack product:
- **Mobile & Web Client:** Flutter (Android-first + Web build for classroom projection)
- **Backend:** Python FastAPI modular monolith + PostgreSQL background worker
- **Storage:** PostgreSQL with SQLAlchemy 2 and Alembic migrations

All funds are simulated demo money (`GH₵`, stored in integer **pesewas**). External banking rails, biller switches, telecom gateways, and SMS providers are simulated behind clean provider adapter interfaces.

---

## 2. Scope

### Core End-to-End Journeys
1. **Sign in and check balance** (PIN + device binding/OTP, biometric unlock, masked balance toggle, auto-hide in app switcher, session inactivity timeout)
2. **Send money safely** (bank lookup, server-side quote with transparent fee, review, PIN + `Idempotency-Key`, atomic ledger movement, receipt, save recipient)
3. **Payment left pending on a weak connection** (drop before PIN = nothing sent; drop after PIN = Pending with active balance hold, idempotent status recovery without duplicate spend, background worker settlement/reversal)
4. **Report an unfamiliar debit** (Home alert -> Alert detail -> Transaction detail -> Report reason -> persistent dispute case & 3-step timeline)

### Additional In-Scope Screens
Welcome, Create Account (3 steps), Reset PIN (3 steps), Sign-in Paused (lockout), Home, Receive Money (account details + 8-second authorised reveal), Transfers & Saved Recipients, Pay Bills (category -> provider -> customer ref lookup -> amount -> review), Airtime (purchase -> review), History (search + type/status filter sheet), Transaction Detail, Receipt (view/download/share), Alerts, Request/Report Status, Profile, Your Information, Settings (privacy toggles + change PIN), Display & Text (light/dark, 3 text scales, reduce transparency, reduce motion), Help Centre, Sign Out.

### Out of Scope (Pending Confirmation in `docs/DECISIONS.md`)
Loans, virtual cards, investments/savings vaults, QR payments, mobile money wallets, chatbot, spending analytics, SMS fallback.

---

## 3. Quality Goals

| Goal | Mechanism |
| --- | --- |
| **Financial correctness** | Integer pesewas, immutable double-entry ledger, `SELECT ... FOR UPDATE` account row locking, active holds for `PENDING`, strict idempotency keys |
| **Failure transparency** | Explicit `PENDING` / `SUCCESSFUL` / `FAILED` + `money_deducted` + `reversal_status`; never show "Try again" on `FAILED (deducted)` |
| **Access isolation & PIN protection** | Argon2id PIN hashing, 3-attempt lockout, device binding + OTP, rotating refresh tokens, server-side revocation, strict user-ownership checks on every query |
| **Prototype fidelity & accessibility** | Exact `styles.css` token translation, `IBM Plex Sans`, selective glass only, 44px+ targets, 4.5:1+ contrast, icon+word+colour statuses, 3 text sizes, reduce transparency/motion, semantics |
| **Reproducibility** | Single `docker compose up` stack (`api`, `worker`, `db`), deterministic seed & one-command demo reset, GitHub Actions CI |

---

## 4. Context & Component Diagrams

### System Context

```mermaid
flowchart LR
  User["Customer (Android / Web)"] -->|HTTPS JSON| App["Nova Bank Flutter App"]
  Presenter["Class Presenter (Dev Mode Only)"] -->|Scenario / OTP Inbox| App
  App -->|REST API + JWT + Idempotency-Key| API["Nova Bank FastAPI Backend"]
  API --> DB[("PostgreSQL")]
  Worker["Background Worker"] --> DB
  API --> Sim["Simulated Provider Adapters"]
  Worker --> Sim
```

### Modular Monolith & Client Component Architecture

```mermaid
flowchart TB
  subgraph Client["Flutter App (app/)"]
    UI["Feature Screens + Core Design System"] --> State["Riverpod Controllers & Providers"]
    State --> Repo["Feature Repositories"]
    Repo --> Dio["Dio API Client (Timeouts, Safe-Read Retries, Offline Detector)"]
    Repo --> Secure["flutter_secure_storage + local_auth"]
  end

  Dio -->|HTTPS JSON| MW

  subgraph Server["FastAPI Modular Monolith (backend/)"]
    MW["Middleware: Auth JWT, Rate Limit, Request-ID, Structured Errors"]
    MW --> Auth["auth: router -> service -> repo"]
    MW --> Accounts["accounts: router -> service -> repo"]
    MW --> Payments["payments: router -> service -> repo"]
    MW --> Disputes["disputes: router -> service -> repo"]
    MW --> Dev["dev (flag-gated): scenario switch, OTP inbox, demo reset"]
    Payments --> Ledger["ledger: ONLY writer of ledger_entries & holds"]
    Accounts --> Ledger
    Payments --> Providers["providers: Bank, Biller, Telecom adapters"]
  end

  Auth --> DB[("PostgreSQL")]
  Accounts --> DB
  Payments --> DB
  Ledger --> DB
  Disputes --> DB

  subgraph BgWorker["Worker Process (backend/worker)"]
    Poller["Job Runner (SKIP LOCKED on jobs table)"]
  end

  Poller --> DB
  Poller --> Ledger
  Poller --> Providers
```

### Strict Layering Rules
- **Routers (`router.py`)**: HTTP parsing, schema validation, auth dependencies, status codes. Never query SQLAlchemy directly.
- **Services (`service.py`)**: Business rules, ownership checks, transaction boundaries, calling `LedgerService` and `ProviderAdapter`.
- **Repositories (`repository.py`)**: Parameterized SQLAlchemy 2 queries only.
- **Ledger (`ledger/service.py`)**: Sole writer to `ledger_entries` and `holds`. Every posting asserts `sum(debits) == sum(credits)`.

---

## 5. Database ER Diagram (PostgreSQL)

All monetary columns use `BIGINT` (`*_pesewas`). All timestamps use `TIMESTAMPTZ` in UTC.

```mermaid
erDiagram
  users ||--|| credentials : has
  users ||--o{ devices : registers
  users ||--o{ sessions : owns
  users ||--o{ otp_challenges : receives
  users ||--o{ accounts : owns
  users ||--o{ recipients : saves
  users ||--o{ alerts : receives
  users ||--o{ dispute_reports : files
  users ||--o{ audit_log : triggers

  devices ||--o{ sessions : binds
  accounts ||--o{ ledger_entries : records
  accounts ||--o{ holds : reserves
  accounts ||--o{ transactions : initiates
  accounts ||--o{ quotes : prices

  transactions ||--o{ ledger_entries : posts
  transactions ||--o| holds : places
  transactions ||--o{ alerts : generates
  transactions ||--o{ dispute_reports : disputed_by

  dispute_reports ||--o{ dispute_events : tracks
  banks ||--o{ recipients : destination_bank
  billers ||--o{ bill_customers : registers

  users {
    uuid id PK
    text full_name
    text mobile_number UK
    text email
    text region
    boolean consent_accepted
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
  }
  sessions {
    uuid id PK
    uuid user_id FK
    uuid device_id FK
    text refresh_token_hash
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
    timestamptz expires_at
    timestamptz consumed_at
  }
  accounts {
    uuid id PK
    uuid user_id FK
    text account_number UK
    text account_name
    text account_type
    text currency
    bigint cached_posted_pesewas
    bigint cached_available_pesewas
    timestamptz created_at
  }
  quotes {
    uuid id PK
    uuid user_id FK
    uuid account_id FK
    text kind
    jsonb payload
    bigint amount_pesewas
    bigint fee_pesewas
    bigint total_pesewas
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
    text direction
    text counterparty_name
    text status
    boolean money_deducted
    text reversal_status
    bigint amount_pesewas
    bigint fee_pesewas
    bigint total_pesewas
    jsonb metadata
    text failure_reason
    timestamptz created_at
    timestamptz updated_at
  }
  ledger_entries {
    uuid id PK
    uuid journal_id
    uuid transaction_id FK
    uuid account_id FK
    text entry_type
    bigint amount_pesewas
    text description
    timestamptz created_at
  }
  holds {
    uuid id PK
    uuid account_id FK
    uuid transaction_id FK
    bigint amount_pesewas
    text status
    timestamptz created_at
    timestamptz released_at
  }
  idempotency_keys {
    uuid id PK
    uuid user_id FK
    text scope
    text key
    text request_hash
    int response_status
    jsonb response_body
    uuid transaction_id
    timestamptz created_at
  }
  recipients {
    uuid id PK
    uuid user_id FK
    uuid bank_id FK
    text account_number
    text recipient_name
    timestamptz created_at
  }
  banks {
    uuid id PK
    text code UK
    text name UK
  }
  billers {
    uuid id PK
    text code UK
    text category
    text name
    text description
    jsonb options
  }
  bill_customers {
    uuid id PK
    uuid biller_id FK
    text customer_ref
    text customer_name
  }
  networks {
    uuid id PK
    text code UK
    text name UK
  }
  alerts {
    uuid id PK
    uuid user_id FK
    uuid transaction_id FK
    text kind
    text title
    text subtitle
    boolean unread
    boolean resolved
    timestamptz created_at
  }
  dispute_reports {
    uuid id PK
    text reference UK
    uuid user_id FK
    uuid transaction_id FK
    text reason
    text status
    timestamptz created_at
    timestamptz updated_at
  }
  dispute_events {
    uuid id PK
    uuid dispute_id FK
    text stage
    text description
    timestamptz created_at
  }
  audit_log {
    uuid id PK
    uuid user_id FK
    text action
    text resource_type
    text resource_id
    jsonb details
    text request_id
    timestamptz created_at
  }
  jobs {
    uuid id PK
    text job_type
    jsonb payload
    text status
    int attempts
    timestamptz run_after
    timestamptz locked_at
    text last_error
    timestamptz created_at
  }
```

### System Accounts for Double-Entry Integrity
To guarantee every `journal_id` in `ledger_entries` balances (`SUM(DEBIT) == SUM(CREDIT)`), the seed creates internal system accounts (`user_id = NULL`, `account_type = 'SYSTEM'`):
- `SYS-FUNDING`: Demo funding source (opening balances, payroll credits)
- `SYS-CLEARING`: External transfer / biller / telecom settlement clearing account
- `SYS-FEE-REVENUE`: Nova Bank fee income account

---

## 6. REST API Surface (`/v1`)

| Group | Method & Path | Purpose |
| --- | --- | --- |
| **Health** | `GET /health` | Liveness + DB connectivity check |
| **Auth** | `POST /v1/auth/register` | Create user, Argon2id PIN, bind device, create Everyday Account with GH₵ 1,000.00 ledger credit |
| | `POST /v1/auth/login` | Validate mobile + PIN (3-try lockout); if device untrusted, issue `otp_required` challenge |
| | `POST /v1/auth/verify-device-otp` | Verify new-device OTP, trust device, return access + refresh tokens |
| | `POST /v1/auth/refresh` | Rotate refresh token (reuse detection revokes token family) |
| | `POST /v1/auth/logout` | Revoke current session server-side |
| | `POST /v1/auth/pin-reset/request` | Send simulated OTP for PIN reset |
| | `POST /v1/auth/pin-reset/verify` | Verify OTP and issue short-lived reset token |
| | `POST /v1/auth/pin-reset/confirm` | Set new PIN, clear lockout, revoke all active sessions |
| | `POST /v1/auth/pin-change` | Authenticated current PIN -> new PIN + revoke other sessions |
| | `POST /v1/auth/session/keepalive` | Refresh inactivity timestamp ("Stay signed in") |
| **Profile** | `GET /v1/me` | User profile & preferences |
| | `PATCH /v1/me/preferences` | Update theme, text scale, reduce transparency/motion, hide balance on sign-in, alerts toggle |
| **Accounts** | `GET /v1/accounts` | List user's accounts (masked number, posted & available balance from ledger/holds) |
| | `POST /v1/accounts/{id}/reveal` | Authorised full account number reveal (audit-logged; client auto-masks after 8s) |
| **Directory & Recipients** | `GET /v1/banks` | List fictional banks |
| | `POST /v1/recipients/lookup` | Verify bank + 10-digit account number |
| | `GET /v1/recipients` / `POST /v1/recipients` / `DELETE /v1/recipients/{id}` | Manage user's saved recipients |
| | `GET /v1/billers` | List bill categories & providers |
| | `POST /v1/billers/{id}/lookup` | Verify 10-digit meter/customer reference |
| | `GET /v1/networks` | List telecom networks |
| **Payments** | `POST /v1/quotes` | Server calculates authoritative fee & total for transfer / bill / airtime |
| | `POST /v1/transactions/confirm` | Requires `Idempotency-Key` header + `quote_id` + `pin`; executes locked ledger/hold flow |
| | `GET /v1/transactions/by-idempotency/{key}` | Weak-connection recovery lookup by client `Idempotency-Key` (`found: true/false`) |
| | `GET /v1/transactions` | Search & filter history (`q`, `type`, `status`, pagination) |
| | `GET /v1/transactions/{id}` | Transaction detail & receipt data |
| | `POST /v1/transactions/{id}/refresh` | Poll/re-check status of a `PENDING` transaction |
| **Alerts & Disputes** | `GET /v1/alerts` | List active/all alerts |
| | `POST /v1/alerts/{id}/dismiss` | Mark unfamiliar alert as "I recognise this" (`resolved=true`) |
| | `POST /v1/alerts/mark-read` | Clear unread badge |
| | `POST /v1/disputes` | File dispute report for a transaction (or general issue) |
| | `GET /v1/disputes` / `GET /v1/disputes/{id}` | List & inspect dispute timeline (`dispute_events`) |
| **Dev Controls** | `GET /v1/dev/otp-inbox` | View simulated OTPs (only when `DEV_TOOLS_ENABLED=true`) |
| | `POST /v1/dev/scenario` | Set next-payment simulator mode (`auto`, `success`, `weak_connection`, `network_down`, `reversal`) |
| | `POST /v1/dev/reset` | Reset demo state to seeded baseline (dev-flag gated) |

---

## 7. Core Sequence Diagrams

### 7.1 Journey 1 — Sign In & Check Balance

```mermaid
sequenceDiagram
  actor U as Customer
  participant App as Flutter App
  participant API as FastAPI Auth/Accounts
  participant DB as PostgreSQL

  U->>App: Enter 4-digit PIN (or Biometric unlock)
  App->>API: POST /v1/auth/login (mobile, pin, device_fingerprint)
  API->>DB: Load user + credentials + check lock/rate-limit
  API->>API: Verify Argon2id(pin)
  alt Wrong PIN
    API->>DB: Increment failed_attempts (lock if == 3)
    API-->>App: 401 (tries_remaining or account_locked)
  else Valid PIN & New Device
    API->>DB: Insert otp_challenges (hashed code)
    API-->>App: 202 otp_required (challenge_id)
    U->>App: Enter OTP from Dev Inbox
    App->>API: POST /v1/auth/verify-device-otp
    API->>DB: Trust device + create session
    API-->>App: 200 access_token + refresh_token
  else Valid PIN & Trusted Device
    API->>DB: Reset failed_attempts + create session
    API-->>App: 200 access_token + refresh_token
  end
  App->>App: Store tokens in flutter_secure_storage
  App->>API: GET /v1/accounts, GET /v1/alerts, GET /v1/transactions?limit=4
  API->>DB: Compute/read available_balance & masked account
  API-->>App: 200 Home payload
  App-->>U: Render Home (Hero card + quick actions + alerts + recent 4)
```

### 7.2 Journey 2 — Send Money Safely

```mermaid
sequenceDiagram
  actor U as Customer
  participant App as Flutter App
  participant API as FastAPI Payments + Ledger
  participant Prov as Bank Adapter
  participant DB as PostgreSQL

  U->>App: Choose Bank + 10-digit account
  App->>API: POST /v1/recipients/lookup
  API-->>App: 200 Verified recipient name
  U->>App: Enter amount + optional note -> Review Transfer
  App->>API: POST /v1/quotes (kind=transfer, amount_pesewas, destination)
  API->>DB: Validate funds & persist quote (server fee + total)
  API-->>App: 201 quote_id, fee_pesewas, total_pesewas
  U->>App: Review total -> Confirm -> Enter 4-digit PIN
  App->>App: Generate UUID Idempotency-Key BEFORE sending
  App->>API: POST /v1/transactions/confirm (Header: Idempotency-Key, quote_id, pin)
  API->>DB: BEGIN; Check idempotency_keys; Lock account FOR UPDATE
  API->>API: Verify PIN (Argon2id) & check available_balance >= total
  API->>DB: Insert transaction + balanced ledger_entries (debit user, credit clearing + fee)
  API->>Prov: Dispatch transfer
  API->>DB: Save idempotency response + audit_log; COMMIT
  API-->>App: 200 SUCCESSFUL (money_deducted=true, reversal=NONE)
  App-->>U: Transfer Successful + View Receipt / Save Recipient
```

### 7.3 Journey 3 — Pending Payment on Weak Connection & Reversal

```mermaid
sequenceDiagram
  actor U as Customer
  participant App as Flutter App
  participant API as FastAPI Payments
  participant DB as PostgreSQL
  participant Worker as Background Worker

  U->>App: Enter PIN -> Authorise
  App->>App: Generate Idempotency-Key = K1
  App-xAPI: POST /v1/transactions/confirm (Idempotency-Key: K1) [Connection drops after send]
  Note over App: Never show Failed or Successful! Show Pending state.
  App->>API: GET /v1/transactions/by-idempotency/K1 (on reconnect / Refresh status)
  alt Server never received request
    API-->>App: 200 { found: false }
    App-->>U: Confirmed: no money has been deducted
  else Server processed as PENDING (active hold placed)
    API-->>App: 200 { found: true, status: PENDING, money_deducted: false, hold_active: true }
    App-->>U: Show Pending + "Do not repeat" warning
    Worker->>DB: Claim check_pending_tx job (SKIP LOCKED)
    Worker->>DB: Settle hold -> post debit OR release hold -> FAILED
    U->>App: Tap Refresh status
    App->>API: POST /v1/transactions/{id}/refresh
    API-->>App: 200 SUCCESSFUL (or FAILED + reversal status)
  else Server processed as FAILED (deducted)
    API->>DB: Debit posted + enqueue reverse_tx job
    API-->>App: 200 FAILED (money_deducted=true, reversal_status=IN_PROGRESS)
    Note over App: Show reference + Contact Support. NO "Try again" button.
    Worker->>DB: Post balancing reversal ledger_entries; reversal_status=COMPLETED
  end
```

### 7.4 Journey 4 — Report an Unfamiliar Debit

```mermaid
sequenceDiagram
  actor U as Customer
  participant App as Flutter App
  participant API as FastAPI Disputes
  participant DB as PostgreSQL

  U->>App: Tap "Review" on Unfamiliar Debit alert (Home)
  App->>API: GET /v1/transactions/{tx_id}
  API-->>App: 200 Transaction details
  U->>App: Tap "Report this transaction" -> Select reason -> Send report
  App->>API: POST /v1/disputes (transaction_id, reason)
  API->>DB: Verify tx belongs to user; insert dispute_reports + dispute_events (RECEIVED, UNDER_REVIEW); mark alert resolved; audit_log
  API-->>App: 201 Dispute reference NB-RPT-xxxxx
  App-->>U: Report received -> Track request status (3-step timeline)
```

---

## 8. Security Design Summary

- **Password/PIN Storage:** Argon2id (`argon2-cffi`) with explicit time/memory/parallelism cost parameters. PINs are never logged or returned.
- **Session & Token Lifecycle:** 15-minute signed JWT access tokens (`HS256` with env secret); 7-day opaque CSPRNG refresh tokens stored as SHA-256 hashes in `sessions` with single-use rotation and family revocation on reuse.
- **Rate Limiting & Lockout:** Per-IP and per-account sliding-window rate limits on `/v1/auth/*` and `/v1/transactions/confirm`; 3 consecutive wrong PINs lock the account until PIN reset.
- **Object-Level Authorization (IDOR):** Every repository lookup filters by `user_id == current_user.id`. Automated tests verify cross-user reads/writes fail.
- **Client Protections:** `flutter_secure_storage` for tokens only (no cached balances or PINs); `AppLifecycleState` observer hides balances in app switcher; 8-second auto re-mask on revealed account number; inactivity timer with warning dialog & keepalive.
- **Data Minimisation:** Collects only full name, mobile number, region, consent, and PIN (no Ghana Card / national ID numbers).

---

## 9. Error Handling Strategy

- All backend errors return a uniform JSON envelope:
  ```json
  {
    "error": {
      "code": "INSUFFICIENT_FUNDS",
      "message": "That is more than your available balance once the fee is added.",
      "request_id": "req-uuid"
    }
  }
  ```
- Every request receives/propagates an `X-Request-ID` header for log correlation.
- Unhandled server exceptions return generic `500` with `request_id` and never leak stack traces.
- Dio client distinguishes pre-send offline/connect errors ("Nothing was sent") from post-send read/timeout errors on mutations (enters **Pending** verification flow; **never** auto-retries non-idempotent POSTs blindly, and retries safe `GET`s only with backoff).

---

## 10. Deployment & Local Run

- **Docker Compose (`docker-compose.yml`):** `db` (PostgreSQL 16), `api` (FastAPI/Uvicorn), `worker` (Python polling worker).
- **One-command startup:** `docker compose up --build` (runs Alembic migrations + idempotent seed on startup in dev profile, or via `scripts/reset_demo.py`).
- **Flutter targets:** Android emulator/device (`flutter run -d android`) and Chrome Web build for classroom projection (`flutter run -d chrome` / `flutter build web`).
- **CI (`.github/workflows/ci.yml`):** Ruff + mypy + pytest (against Postgres service container) for backend; `flutter analyze` + `flutter test` for Flutter app.

---

## 11. Testing Strategy

- **Backend (`pytest`):**
  - Auth & security tests (Argon2id, 3-try lockout, device OTP, refresh rotation/reuse revocation, cross-user IDOR denial on every resource, dev endpoints blocked when flag off).
  - Ledger & concurrency tests (double-entry zero-sum invariant across all operations, concurrent transfers via two threads/connections proving zero double-spend, idempotent retry proving no duplicate debit, pending hold + settlement + release + failed-deducted reversal).
- **Flutter (`flutter_test` + `integration_test`):**
  - Design-system widget & golden/theme checks (light/dark, reduce transparency, 3 text sizes, 44px hit targets, Semantics).
  - State & offline/weak-connection controller unit tests.
  - End-to-end integration tests for Journeys 1–4 against the live local backend.

---

## 12. Known Limitations (Honest Scope)

- All money, banks, billers, telecom networks, and OTP delivery are simulated; there is no live payment gateway, core banking rail, or SMS integration.
- The development scenario switch and OTP inbox exist strictly for demonstration and testing behind `DEV_TOOLS_ENABLED=true`.
- Local deployment uses Docker Compose and self-signed/local HTTP in development; production deployment would additionally require TLS termination, KMS/HSM secret management, external WAF, and formal security auditing.
