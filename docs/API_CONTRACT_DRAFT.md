# Ember Bank Backend — API Contract Draft (Phase 0)

All customer and staff endpoints are versioned under `/v1`, documented via FastAPI OpenAPI (`openapi.json`), and return `X-Request-ID` on every response.

---

## 1. Cross-Cutting Conventions

### RFC 9457 Problem Details (`Content-Type: application/problem+json`)
Every `4xx`/`5xx` error returns:
```json
{
  "type": "https://emberbank.demo/errors/insufficient-funds",
  "title": "Insufficient available balance",
  "status": 422,
  "detail": "That is more than your available balance once the fee is added.",
  "instance": "/v1/transactions/confirm",
  "code": "INSUFFICIENT_FUNDS",
  "request_id": "2c8d0f62-7638-4db3-a5a2-24f0c5fb32cb"
}
```

### Stable Machine Error Codes (Selected)
- `VALIDATION_ERROR` (422)
- `INVALID_CREDENTIALS` (401) — uniform message; never leaks phone registration status
- `ACCOUNT_LOCKED` (423) — 3 consecutive wrong PIN attempts
- `WEAK_PIN_REJECTED` (422) — obvious PIN rejected during registration/change/reset
- `OTP_REQUIRED` (202 / structured challenge) | `OTP_INVALID` (401) | `OTP_EXPIRED` (410)
- `SESSION_EXPIRED` (401) | `REFRESH_TOKEN_REUSED` (401)
- `RATE_LIMITED` (429)
- `FORBIDDEN` (403) | `NOT_FOUND` (404)
- `ACCOUNT_FROZEN` (403)
- `QUOTE_EXPIRED` (410) | `QUOTE_ALREADY_USED` (409)
- `IDEMPOTENCY_KEY_REQUIRED` (400) | `IDEMPOTENCY_KEY_CONFLICT` (409) | `IDEMPOTENCY_KEY_VOIDED` (409)
- `INSUFFICIENT_FUNDS` (422) | `PER_TX_LIMIT_EXCEEDED` (422) | `DAILY_LIMIT_EXCEEDED` (422)
- `INVALID_STATE_TRANSITION` (409)
- `MAKER_CHECKER_SELF_APPROVAL_FORBIDDEN` (403)
- `WEBHOOK_SIGNATURE_INVALID` (401) | `WEBHOOK_REPLAY_DETECTED` (200 idempotent ack / 409)

### Cursor Pagination Format
List endpoints accept `?limit=20&cursor=<opaque_base64>` (default `20`, max `100`) and return:
```json
{
  "items": [],
  "next_cursor": "eyJjcmVhdGVkX2F0IjoiMjAyNi0xMi0xNFQwMDowMDowMFoiLCJpZCI6Ii4uLiJ9",
  "has_more": true
}
```

### Money Representation
Always integer pesewas + currency code:
```json
{
  "amount_pesewas": 20000,
  "fee_pesewas": 100,
  "total_pesewas": 20100,
  "currency": "GHS"
}
```

---

## 2. Customer Auth & Identity (`/v1/auth`)

| Method & Path | Auth | Request / Key Fields | Response |
| --- | --- | --- | --- |
| `POST /v1/auth/register` | Public (rate-limited) | `full_name`, `mobile_number`, `region`, `consent_accepted` (must be `true`; server timestamps `consent_accepted_at` in UTC), `pin` (weak PINs rejected; stored only as peppered Argon2id hash — never plaintext), `device_fingerprint`, `device_name` | `202` `{ registration_challenge_id, otp_required: true, expires_in_seconds }` — identical response even if mobile is already registered (anti-enumeration; never creates a second account) |
| `POST /v1/auth/register/verify` | Public (rate-limited) | `challenge_id`, `otp_code` (optional `Idempotency-Key`) | `201` (or idempotent `200` on safe retry) Verifies OTP (expiry `410 OTP_EXPIRED`, limited attempts `423`/`429 OTP_ATTEMPTS_EXCEEDED`), creates user + single Everyday Account (`GH₵ 1,000.00` via unique ledger journal `opening-credit:<user_id>`), trusts device, returns `{ access_token, refresh_token, expires_in, user }`. Retrying verify never creates a second account or second GH₵ 1,000.00 credit. |
| `POST /v1/auth/sign-in` | Public (rate-limited) | `mobile_number`, `pin`, `device_fingerprint`, `device_name` | `200` tokens (trusted device) OR `202` `{ otp_required: true, challenge_id }` (new device) OR `401` / `423` (locked after 3 wrong tries) |
| `POST /v1/auth/verify-code` | Public (rate-limited) | `challenge_id`, `otp_code` | `200` Trusts device & returns tokens (for `DEVICE_BIND`) or `reset_token` (for `PIN_RESET`) |
| `POST /v1/auth/refresh` | Refresh token | `refresh_token` | `200` Rotated `{ access_token, refresh_token, expires_in }`; reuse revokes entire token family |
| `POST /v1/auth/sign-out` | Bearer | `{ all_devices?: false }` | `204` Revokes session(s) server-side |
| `POST /v1/auth/pin/reset/request` | Public (rate-limited) | `mobile_number` | `202` Uniform response (anti-enumeration); creates OTP challenge if user exists |
| `POST /v1/auth/pin/reset/confirm` | Reset token | `reset_token`, `new_pin` (weak PINs rejected) | `200` Updates Argon2id+pepper hash, clears lockout, revokes all sessions |
| `POST /v1/auth/pin/change` | Bearer | `current_pin`, `new_pin` | `200` Updates hash, revokes other sessions |
| `GET /v1/auth/devices` | Bearer | — | `200` List bound devices |
| `DELETE /v1/auth/devices/{device_id}` | Bearer | — | `204` Revokes device & its sessions |

---

## 3. Customer Profile & Accounts (`/v1/me`, `/v1/accounts`)

| Method & Path | Auth | Purpose |
| --- | --- | --- |
| `GET /v1/me` | Bearer | Profile (`full_name`, `mobile_number`, `email`, `region`, `preferences`) |
| `PATCH /v1/me/settings` | Bearer | Update user settings/preferences (`theme`, `text_scale`, `reduce_transparency`, `reduce_motion`, `hide_balance_on_signin`, `alerts_enabled`) |
| `GET /v1/accounts` | Bearer | List customer's accounts with masked number (`•••• 4756`), `status` (`ACTIVE`/`FROZEN`), `posted_balance_pesewas`, `available_balance_pesewas`, `active_holds_pesewas`, `currency` |
| `GET /v1/accounts/{account_id}` | Bearer | Single account details (owner-checked; masked number) |
| `POST /v1/accounts/{account_id}/reveal` | Bearer | Separate audited request returning full `account_number` and `mask_after_seconds: 8` |

---

## 4. Directory & Recipients (`/v1/banks`, `/v1/recipients`, `/v1/billers`, `/v1/networks`)

| Method & Path | Auth | Purpose |
| --- | --- | --- |
| `GET /v1/banks` | Bearer | List fictional banks (`Accra Trust Bank`, `GoldCoast Commercial Bank`, `Savannah Rural Bank`) |
| `POST /v1/recipients/lookup` | Bearer (rate-limited) | Body `{ bank_id, account_number }` -> returns `{ found, recipient_name, account_masked, bank_name }` |
| `GET /v1/recipients` | Bearer | Cursor-paginated saved recipients (supports `?q=`) |
| `POST /v1/recipients` | Bearer | Save verified recipient (`bank_id`, `account_number`, `recipient_name`) |
| `DELETE /v1/recipients/{recipient_id}` | Bearer | Delete customer's saved recipient |
| `GET /v1/billers` | Bearer | List billers (filterable by `?category=` and `?q=`) |
| `POST /v1/billers/{biller_id}/lookup` | Bearer (rate-limited) | Body `{ customer_ref }` -> returns `{ found, customer_name, ref_masked }` |
| `GET /v1/networks` | Bearer | List telecom networks (`AirtelEmber`, `GoldTel Mobile`) |

---

## 5. Payments & Transaction Lifecycle (`/v1/payments`, `/v1/transactions`)

| Method & Path | Auth / Headers | Request / Purpose | Response |
| --- | --- | --- | --- |
| `POST /v1/payments/quotes` | Bearer | `kind` (`transfer` \| `payment` \| `purchase`), `account_id`, `amount_pesewas`, plus kind-specific target (`bank_id`+`account_number`+`note` OR `biller_id`+`customer_ref`+`option` OR `network_id`+`phone_number`). Enforces limits & available balance check. | `201` `{ quote_id, kind, amount_pesewas, fee_pesewas, total_pesewas, currency, config_version, expires_at, summary }` |
| `POST /v1/payments/confirm` | Bearer + **`Idempotency-Key`** | `{ quote_id, pin }`. Locks credential row for PIN verify, checks idempotency (replay/conflict/void), locks account row, checks balance & daily/tx limits, places active hold + commits `PROCESSING` + outbox event, calls provider simulator **outside** DB transaction, settles/fails/keeps pending. | `200` `{ transaction_id, reference, kind, status: "PENDING"\|"SUCCESSFUL"\|"FAILED", money_deducted, reversal_status, amount_pesewas, fee_pesewas, total_pesewas, currency, failure_reason }` |
| `GET /v1/transactions/by-idempotency/{key}` | Bearer | Looks up `(user_id, "payment_confirm", key)`. **If never seen:** inserts `VOID` record atomically and returns `{ found: false, voided: true, money_deducted: false, message: "Request was not received; no money has been deducted." }`. If seen, returns canonical transaction status. | `200` |
| `GET /v1/transactions` | Bearer | Cursor-paginated history with `?q=`, `?type=`, `?status=`, `?limit=`, `?cursor=` | `200` `{ items, next_cursor, has_more }` |
| `GET /v1/transactions/{transaction_id}` | Bearer | Transaction detail & status (owner-checked) | `200` |
| `GET /v1/transactions/{transaction_id}/receipt` | Bearer | Structured receipt payload (masked numbers, fee breakdown, PIN authorisation note) | `200` |
| `POST /v1/transactions/{transaction_id}/refresh` | Bearer | Triggers/polls status check for a `PENDING` transaction (idempotent) | `200` |

---

## 6. Safety: Alerts & Disputes (`/v1/alerts`, `/v1/disputes`)

| Method & Path | Auth | Purpose |
| --- | --- | --- |
| `GET /v1/alerts` | Bearer | Cursor-paginated customer alerts (supports `?include_resolved=false`) |
| `POST /v1/alerts/mark-read` | Bearer | Mark customer alerts read |
| `POST /v1/alerts/{alert_id}/recognise` | Bearer | "I recognise this" — resolves unfamiliar-debit alert & writes audit entry |
| `POST /v1/disputes` | Bearer | Body `{ transaction_id?, reason }` -> creates `dispute_reports` (`NB-RPT-xxxxx`) + initial `dispute_events` (`RECEIVED`, `UNDER_REVIEW`), resolves linked alert |
| `GET /v1/disputes` | Bearer | Cursor-paginated customer dispute reports |
| `GET /v1/disputes/{dispute_id}` | Bearer | Dispute detail with ordered timeline (`events`) |

---

## 7. Back Office API (`/v1/backoffice`)

Separate staff authentication (`Authorization: Bearer <staff_jwt>`) with roles: `support`, `operations`, `supervisor`. Every mutation writes to append-only `audit_log`.

| Method & Path | Allowed Roles | Purpose |
| --- | --- | --- |
| `POST /v1/backoffice/auth/sign-in` | Public (rate-limited) | Staff email + password sign-in |
| `POST /v1/backoffice/auth/refresh` / `sign-out` | Staff | Staff session rotation & revocation |
| `GET /v1/backoffice/customers` | `support`, `operations`, `supervisor` | Search customers (masked account numbers, cursor-paginated) |
| `POST /v1/backoffice/accounts/{account_id}/freeze` | `operations`, `supervisor` | Freeze account with mandatory reason |
| `POST /v1/backoffice/accounts/{account_id}/unfreeze` | `supervisor` | Unfreeze account with mandatory reason |
| `GET /v1/backoffice/disputes` | `support`, `operations`, `supervisor` | List dispute queue |
| `PATCH /v1/backoffice/disputes/{dispute_id}` | `support`, `operations`, `supervisor` | Update stage (`RECEIVED` / `UNDER_REVIEW` / `RESOLVED`) + add staff note event |
| `GET /v1/backoffice/escalations` | `operations`, `supervisor` | List stuck `PENDING` transactions escalated by worker |
| `POST /v1/backoffice/maker-checker` | `support`, `operations`, `supervisor` | Request manual reversal or ledger adjustment (`PENDING_APPROVAL`) |
| `GET /v1/backoffice/maker-checker` | `operations`, `supervisor` | List pending/historical maker-checker requests |
| `POST /v1/backoffice/maker-checker/{id}/approve` | `operations`, `supervisor` (**must differ from maker**) | Approve & atomically execute reversing/adjustment journal via `LedgerService` |
| `POST /v1/backoffice/maker-checker/{id}/reject` | `operations`, `supervisor` (**must differ from maker**) | Reject request with note |
| `POST /v1/backoffice/reconciliation/run` | `operations`, `supervisor` | Trigger daily reconciliation comparing Provider Simulator records against Ledger |
| `GET /v1/backoffice/reconciliation/runs` / `/{run_id}` | `operations`, `supervisor` | Inspect reconciliation summary & every mismatch |
| `GET /v1/backoffice/audit-log` | `supervisor` | Cursor-paginated append-only audit trail |

---

## 8. Provider Webhooks, Operations & Dev-Only Endpoints

| Method & Path | Auth | Purpose |
| --- | --- | --- |
| `POST /v1/webhooks/provider` | `X-Provider-Signature` (HMAC-SHA256) + `X-Provider-Timestamp` + `X-Provider-Event-Id` | Signed async settlement/failure/failed-after-debit callback with timestamp window check & replay deduplication (`webhook_receipts`); safe on duplicate & out-of-order delivery |
| `GET /health` | Public | Process liveness check |
| `GET /ready` | Public | Readiness check (PostgreSQL + migrations + simulator reachability) |
| `GET /metrics` | Public / internal | Request counts, latency histograms, ledger/job/outbox counters |
| `GET /v1/dev/otp-inbox` | Dev-only (`DEV_TOOLS_ENABLED=true`) | View simulated OTPs (returns `404` when disabled; server refuses to start in `production` if enabled) |
| `POST /v1/dev/scenario` | Dev-only | Switch demo scenario (`auto`, `success`, `weak_connection`, `network_down`, `reversal`) |
| `POST /v1/dev/reset` | Dev-only | Trigger demo baseline reset |
