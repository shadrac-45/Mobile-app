# AGENTS.md — Standing Engineering Rules for Ember Bank Backend

These standing rules govern all backend engineering work on **Ember Bank** (Group 8, GCTU HCI). They codify Sections 2, 5, 6, 7, and 13 of the backend build specification.

---

## 1. Sources of Truth & Authority (Section 2)

When sources disagree, follow this strict order and record every conflict and assumption in `docs/DECISIONS.md`:

1. **Money-safety and security rules** in the backend build specification (and this file)
2. **Group 8's proposal** in `reference/`
3. **The prototype's behaviour and data** in `reference/prototype/`
4. **The two reference documents** (`ember-bank-ui-recreation-prompt.md`, `ember-bank-refinement-completion-report.md`)

If the proposal contradicts this brief, **stop and ask**.
Ember Bank is fictional. Use demo money and made-up data only; never connect to real banks, mobile money networks, billers, or SMS providers.

---

## 2. Money Rules (Section 5)

1. **Integer minor units only:** Store and compute all money as integer **pesewas** (`BIGINT`) with an explicit currency code (`GHS`). Never use floating-point arithmetic anywhere.
2. **Double-entry ledger:** Every journal's signed entries (`CREDIT` positive, `DEBIT` negative, or matched debit/credit totals) MUST sum to zero. Include system accounts for **fees**, **billers**, **external settlement**, and **suspense**.
3. **Database-enforced append-only ledger:** `ledger_entries` (and `audit_log`) are strictly append-only, enforced in PostgreSQL via triggers/permissions rejecting `UPDATE` and `DELETE` — not only in Python code. Corrections are new reversing entries referencing the original entry/journal.
4. **Database-level balanced-journal check:** A PostgreSQL `DEFERRABLE INITIALLY DEFERRED` constraint trigger rejects any transaction commit where any modified `journal_id` has a non-zero net sum.
5. **Available balance formula:** `available_balance = ledger_posted_balance - sum(active_holds)`.
6. **Deadlock-free account locking:** Lock account rows (`SELECT ... FOR UPDATE`) before checking balances, placing holds, or posting entries — **always ordered by `account.id ASC`** to prevent deadlocks.
7. **Server-calculated versioned fees and limits:**
   - Transfers: `100` pesewas (`GH₵ 1.00`) up to `50_000` pesewas (`GH₵ 500.00`), `250` pesewas (`GH₵ 2.50`) above.
   - Bills: `200` pesewas (`GH₵ 2.00`).
   - Airtime: `0` pesewas (free).
   - Default limits: `500_000` pesewas (`GH₵ 5,000.00`) per transaction and `1_000_000` pesewas (`GH₵ 10,000.00`) per UTC day, stored in versioned configuration with stable error codes.
8. **Timestamps:** Store all timestamps in UTC (`TIMESTAMPTZ`).
9. **Module boundary:** Only the `ledger` service writes money movements. Modules communicate exclusively via services, never querying each other's tables; enforce this with an import check in CI.

---

## 3. Transaction Lifecycle Rules (Section 6)

1. **Quote -> Confirm flow:** Quotes expire after a few minutes (`expires_at`). Confirmation requires a valid quote, server-verified PIN, and an `Idempotency-Key` header.
2. **Strict per-customer idempotency:** `(user_id, scope, key)` is unique. Same key + same request hash returns the original result. Same key + different request body is rejected (`409 Conflict`).
3. **Canonical state machine:**
   - Internal states: `CREATED -> PROCESSING -> SUCCESSFUL | FAILED`.
   - Reversal state: `NONE -> IN_PROGRESS -> COMPLETED`.
   - External API status: `PENDING` (for `CREATED`/`PROCESSING`), `SUCCESSFUL`, or `FAILED`, always paired with `money_deducted` (`bool`) and `reversal_status`.
   - Define allowed state transitions in one central module and reject all illegal transitions.
4. **No DB transaction across provider HTTP calls:** Place the hold and commit (`PROCESSING` + transactional outbox event) **before** calling the external provider simulator. Never hold a database transaction or row lock open during network I/O.
5. **A timeout is not a failure:** Keep the transaction `PENDING` (internal `PROCESSING`), retain the hold, and poll/query the provider until the outcome is definitively known. Escalate transactions stuck beyond a configured age to the operations review queue.
6. **Void-on-missing idempotency lookup:** When the client queries status by `Idempotency-Key` and the server has never seen that key, atomically persist a `VOID` idempotency record in the same step before replying "not received" so a delayed original request with that key can never execute later.
7. **Failed after debit:** Keep the original debit entry, enqueue a reversal job, post balancing reversal entries referencing the original journal, and expose `reversal_status` (`IN_PROGRESS` -> `COMPLETED`).
8. **Idempotent async handlers:** Every worker job handler and webhook handler must be safe to execute multiple times (duplicates and out-of-order deliveries).
9. **Terminology:** Use **Transfer** (to a person), **Payment** (bills and services), and **Purchase** (airtime) consistently in types, enums, and messages.

---

## 4. Identity & Security Rules (Section 7)

1. **Registration:** Collect only name, mobile number, region, consent, OTP verification, and 4-digit PIN (Ghana Data Protection Act, 2012, Act 843 data minimisation; no national ID numbers).
2. **PIN hashing & validation:** Hash PINs with **Argon2id + server-side pepper** (environment variable outside DB). Never log or return PINs. Reject weak/obvious PINs (`0000`, `1111`..`9999`, `1234`, `4321`, etc.) for newly registered accounts (demo seed PIN `1234` for Alex Mensah is permitted in demo mode only).
3. **Atomic, race-safe 3-try lockout:** Lock after 3 consecutive wrong PIN attempts. Lock the `credentials` row (`FOR UPDATE`) and commit failed-attempt increments independently so failed requests and concurrent guesses cannot bypass the counter.
4. **Device binding & sessions:** Require OTP on new devices and PIN reset; short-lived access tokens + rotating refresh tokens with reuse detection (revoke token family on reuse); server-side session revocation on sign-out/PIN change/PIN reset; inactivity expiry.
5. **Per-transaction PIN verification:** Every money movement verifies the customer's PIN on the server.
6. **Rate limiting & anti-enumeration:** Rate-limit sign-in, OTP requests/verifications, PIN checks, and recipient name lookups. Do not reveal whether a mobile number is registered on auth/reset endpoints.
7. **Masked account numbers & audited reveal:** Mask account numbers by default (`•••• 4756`); revealing the full number is a separate authorised endpoint recorded in the append-only `audit_log`.
8. **Object-level authorisation:** Enforce user ownership on every resource; maintain automated cross-user negative tests.
9. **Signed webhooks with replay protection:** Verify provider webhook HMAC-SHA256 signatures, reject stale timestamps, and deduplicate webhook event IDs.
10. **Production safety & log redaction:** Secrets come strictly from environment variables; never commit `.env`. Redact PINs, OTPs, tokens, and full account numbers from structured logs. Refuse to start when `APP_ENV=production` and `DEV_TOOLS_ENABLED=true` or scenario switch is enabled.

---

## 5. Working Discipline (Section 13)

- Work strictly phase-by-phase (`Phase 0` through `Phase 6`) and **stop after each phase for approval**.
- End every phase with `docs/reviews/phase-N.md`: what was built, commands run with real output, test results, what is missing, and known risks. Commit and push (once remote is configured).
- Never claim something works without running it and pasting real output.
- Never weaken or delete a test to make it pass.
- Do not present placeholders as finished work.
- Do not call the system "secure" or "compliant"; report only what was built and what was verified by tests.
