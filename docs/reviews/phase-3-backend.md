# Phase 3 Review — Identity, Sessions, Customers, Accounts, Audit & Security

**Date:** 2026-12-20
**Branch:** `main`
**Scope:** Backend-only Phase 3. `app/` and `reference/` left completely untouched (`git status -s app reference` is empty).

---

## 1. What Was Built

### Dependencies & Shared Core
- Added `PyJWT==2.15.1` to `backend/requirements.in` and regenerated hash-pinned lock files (`backend/requirements.lock`, `backend/requirements-dev.lock`, `simulator/requirements.lock`) inside `python:3.12-slim` via `backend/scripts/lock.sh`.
- Added `backend/app/core/dependencies.py` exposing `DbSession` and `AppSettings` so module routers never import `sqlalchemy` or read global state directly.
- Stored runtime `cfg` on `app.state.settings` inside `backend/app/main.py` so `create_app(custom_settings)` works cleanly in tests (e.g., verifying `DEV_TOOLS_ENABLED=false` disables OTP inbox endpoints without mutating process environment variables).

### `audit` Module (`backend/app/modules/audit/`)
- Implemented `schemas.py` (`ActorType`, `AuditEntryDTO`), `repository.py` (`insert`), and `service.py` (`AuditService.record()`).
- Automatically sanitizes all `details` keys/values via `app.core.logging.redact_value` and attaches `request_id_var` before inserting into append-only `audit_log`.

### `customers` Module (`backend/app/modules/customers/`)
- Implemented `schemas.py`, `repository.py`, `service.py`, and `router.py`.
- Endpoints (Bearer-protected):
  - `GET /v1/me` — returns customer profile, consent timestamp, and preferences.
  - `PATCH /v1/me/settings` — updates allowed preferences and records `CUSTOMER_SETTINGS_UPDATED` in `audit_log`.

### `accounts` Module (`backend/app/modules/accounts/`)
- Extended `schemas.py` (`AccountPublicResponse`, `AccountRevealResponse`), `repository.py` (`list_by_user_id`, `get_by_id_for_user`), `service.py`, and `router.py`.
- Endpoints (Bearer-protected, owner-checked returning `404` for other users' accounts):
  - `GET /v1/accounts` — masked account number (`•••• XXXX`) plus live posted/holds/available balances from `LedgerService` (lazy service import to avoid circular dependency).
  - `GET /v1/accounts/{account_id}` — single masked account detail.
  - `POST /v1/accounts/{account_id}/reveal` — returns full `account_number` with `mask_after_seconds: 8` and records `ACCOUNT_NUMBER_REVEALED` (masked only) in `audit_log`.

### `identity` Module (`backend/app/modules/identity/`)
- `crypto.py`:
  - Argon2id (`Type.ID`, `time_cost=2`, `memory_cost=19456`, `parallelism=1`) + `PIN_PEPPER` for PIN and OTP hashing (`hash_pin`, `verify_pin`, `dummy_verify_pin`, `hash_otp`, `verify_otp`).
  - `normalize_mobile_number()` normalizing `+233XXXXXXXXX`, `233XXXXXXXXX`, and `0XXXXXXXXX`.
  - `validate_pin_strength()` rejecting repeated digits, repeating pairs, sequential ascending/descending runs, common patterns, and years `1950`–`2035` with `422 WEAK_PIN_REJECTED`.
  - CSPRNG 6-digit OTPs, opaque refresh tokens stored strictly as SHA-256 hex digests, and PyJWT HS256 access (`typ="access"`) and single-use PIN reset (`typ="pin_reset"`) tokens.
- `service.py` (`IdentityService`):
  - **Independent-session rate limiter** (`rate_limit_events`, insert-commit-then-count so failed requests still count; returns `429 RATE_LIMITED`).
  - **Atomic, race-safe 3-try PIN verifier** using an independent session + `SELECT ... FOR UPDATE` on `credentials`, committing each failed attempt before returning `401` / `423 ACCOUNT_LOCKED` (15-minute lockout).
  - **Two-step registration (`DEC-005`):**
    - Hashes PIN immediately with Argon2id + pepper (plaintext PIN never persisted).
    - Requires `consent_accepted=true` and persists UTC `consent_accepted_at`.
    - OTP expires in 300s (`410 OTP_EXPIRED`), max 5 attempts (`429 OTP_ATTEMPTS_EXCEEDED`), rate-limited.
    - Existing mobile numbers return the exact same `202` payload shape via a shadow row (`is_existing_user_shadow=true`, no OTP exposed in dev inbox) and never create a second user/account.
    - Retrying `POST /v1/auth/register/verify` (sequentially or concurrently) locks `pending_registrations` and uses unique ledger `idempotency_ref="opening-credit:<user_id>"` so at most one user, one Everyday Account, and one `GH₵ 1,000.00` (`100_000` pesewas) welcome credit from `SYS-FUNDING` are ever created.
  - **Sign-in & device binding:** uniform timing/message on missing mobile (`401 INVALID_CREDENTIALS`); new or revoked devices require OTP binding (`202` + `POST /v1/auth/verify-code`).
  - **Sessions & refresh rotation:** single-use refresh rotation within `token_family_id`; replaying a revoked refresh token revokes the entire family and records `REFRESH_TOKEN_REUSE_DETECTED`; enforces `session_inactivity_timeout_seconds`.
  - **Sign-out, PIN reset (anti-enumeration, single-use reset token, clears lockout, revokes all sessions), PIN change (revokes other sessions), device list & revoke.**
  - **Dev OTP inbox:** `GET /v1/auth/dev/otp-inbox` and alias `GET /v1/dev/otp-inbox` (in `providers/router.py`), returning `404` when `DEV_TOOLS_ENABLED=false`.
- `dependencies.py`: `get_current_principal` / `CurrentPrincipal` Bearer auth dependency.
- `router.py`: all `/v1/auth/*` endpoints matching `docs/API_CONTRACT_DRAFT.md`.

### Tests (`backend/tests/test_identity_and_security.py`)
Added tests against live PostgreSQL running as least-privilege `novabank_app`, covering:
- Registration welcome credit + Argon2id hash storage (no plaintext PIN) + UTC `consent_accepted_at`.
- Weak PIN rejections (`0000`, `1111`, `9999`, `1234`, `4321`, `8901`, `1212`, `1999`, `2024`, `2580`, `12ab`).
- Mandatory consent enforcement.
- Duplicate-mobile anti-enumeration and shadow-row protection (no second account, no OTP leaked in dev inbox).
- Concurrent 5-thread + sequential retries of `POST /v1/auth/register/verify` creating exactly 1 user, 1 account, and 1 `opening-credit` journal (`100_000` pesewas).
- OTP expiry (`410`) and max attempts (`429`).
- Sequential 3-try PIN lockout and **10-thread parallel** 3-try lockout race-safety (`2 x 401`, `8 x 423`, `failed_attempts == 3`).
- New-device OTP binding flow.
- Refresh token rotation & reuse detection revoking the entire token family + writing `REFRESH_TOKEN_REUSE_DETECTED` audit entries.
- Session revocation on sign-out, PIN change (other sessions revoked), and PIN reset (single-use reset token, clears lockout).
- Session inactivity expiry (`401 SESSION_EXPIRED`).
- Rate limiting (`429 RATE_LIMITED`) and sign-in anti-enumeration.
- Masked accounts by default, audited reveal (`ACCOUNT_NUMBER_REVEALED`, full number not stored in audit `details`), cross-user IDOR `404` negatives, and settings update.
- `GET /v1/dev/otp-inbox` and `GET /v1/auth/dev/otp-inbox` returning `404` when `DEV_TOOLS_ENABLED=false`.

---

## 2. Commands Run & Real Output

### Lock file regeneration
```text
docker run --rm -v "${PWD}:/repo" -w /repo python:3.12-slim@sha256:5b5fe805d367f8f5a359ded6ab2652b7f9a206453ee6ee789c0045ba6ec15016 sh -c "tr -d '\r' < /repo/backend/scripts/lock.sh | sh"
Lock files regenerated.
(Command exited with code 0)
```

### Static checks, boundary check, and dependency audit
```text
docker compose exec -T api ruff check .
All checks passed!
RUFF_EXIT=0

docker compose exec -T api mypy app scripts tests
Success: no issues found in 110 source files
MYPY_EXIT=0

docker compose exec -T api python scripts/check_boundaries.py
Boundary check passed (/app/app/modules).
BOUND_EXIT=0

docker compose exec -T api pip-audit -r requirements.lock
No known vulnerabilities found
AUDIT_EXIT=0
```

### Demo reset & pytest with coverage
```text
docker compose exec -T api python -m scripts.reset_demo
Nova Bank demo reset complete: {'created_alex': True, 'alex_posted_pesewas': 497950, 'alex_available_pesewas': 482750, 'global_net_sum': 0}
RESET_EXIT=0

docker compose exec -T api pytest -v --cov=app.modules.identity --cov=app.modules.customers --cov=app.modules.accounts --cov=app.modules.audit --cov-report=term-missing
Name                                   Stmts   Miss  Cover   Missing
--------------------------------------------------------------------
app/modules/accounts/__init__.py           0      0   100%
app/modules/accounts/models.py            21      0   100%
app/modules/accounts/repository.py        35      2    94%   38, 82
app/modules/accounts/router.py            16      0   100%
app/modules/accounts/schemas.py           34      0   100%
app/modules/accounts/service.py           51      1    98%   135
app/modules/audit/__init__.py              0      0   100%
app/modules/audit/models.py               18      0   100%
app/modules/audit/repository.py           10      0   100%
app/modules/audit/router.py                2      0   100%
app/modules/audit/schemas.py              16      0   100%
app/modules/audit/service.py              20      1    95%   50
app/modules/customers/__init__.py          0      0   100%
app/modules/customers/models.py           18      0   100%
app/modules/customers/repository.py       23      0   100%
app/modules/customers/router.py           12      0   100%
app/modules/customers/schemas.py          41      0   100%
app/modules/customers/service.py          43      4    91%   65-66, 99, 112
app/modules/identity/__init__.py           0      0   100%
app/modules/identity/crypto.py           106     16    85%   63, 66, 187-195, 203, 215-216, 255-263, 271, 279-280
app/modules/identity/dependencies.py      13      1    92%   20
app/modules/identity/models.py            74      0   100%
app/modules/identity/repository.py        96      8    92%   22, 176-184, 228
app/modules/identity/router.py            52      1    98%   178
app/modules/identity/schemas.py           90      0   100%
app/modules/identity/service.py          353     38    89%   130-131, 153-154, 246, 271, 355, 443, 451-453, 466, 514, 564-566, 676, 708, 745, 782-784, 793-795, 823, 831, 886, 940, 1000-1013, 1051-1053
--------------------------------------------------------------------
TOTAL                                   1144     72    94%
======================== 62 passed, 1 warning in 28.17s ========================
PYTEST_EXIT=0
```

### Container health & Alex Mensah sign-in smoke check
```text
docker compose ps
novabank-api         hci-api        Up (healthy)   0.0.0.0:8000->8000/tcp
novabank-db          postgres:16    Up (healthy)   0.0.0.0:5432->5432/tcp
novabank-simulator   ...            Up (healthy)   0.0.0.0:8010->8010/tcp
novabank-worker      hci-worker     Up (healthy)   8000/tcp

ALEX_SIGNIN: 202 {'otp_required': True, 'challenge_id': '450fabfd-2a92-400b-83ae-3199b630fcd7', 'purpose': 'DEVICE_BIND', 'expires_in_seconds': 300}
APP_REF_CHECK_EXIT=0   (git status -s app reference returned empty)
```

---

## 3. Initial Verification Issues Found & Resolved
- `ruff` reported `S105` on `TokenPairResponse.token_type: Literal["bearer"] = "bearer"` (added `# noqa: S105`) and unused `Settings` import in `test_identity_and_security.py` (removed).
- `mypy` reported `req_id` narrowing in `audit/service.py` (typed as `str | None`) and `Any` return in `test_identity_and_security.py` (wrapped `int(r.status_code)`).
- `test_refresh_rotation_and_reuse_revokes_entire_family` failed once because both the replayed old refresh token AND the subsequently tested revoked new refresh token correctly logged `REFRESH_TOKEN_REUSE_DETECTED`; updated test assertion to `len(audit_rows) >= 1` and verified `REFRESH_TOKEN_REUSED` error code on both calls.

---

## 4. Not Built Yet (Deferred to Later Phases)
- Recipients, banks directory, billers, networks, payment quotes/confirm, outbox/worker, provider simulator callbacks, webhooks, and history/receipts (**Phase 4**).
- Alerts, disputes, backoffice staff auth/RBAC, maker-checker, reconciliation, and audit-log listing API (**Phase 5**).
- Reminder from `DEC-005`: the paused Flutter app will need an OTP verification screen during registration that does not exist in `reference/prototype/`.

---

## 5. Known Risks & Open Items
- **GitHub Actions CI billing lock (external):** Prior workflow runs failed before starting any job with `"The job was not started because your account is locked due to a billing issue."` All checks above were verified locally inside Docker containers.
- **Missing reference documents (`DEC-006`):** Only `reference/prototype/` is present in `reference/`; the Group 8 proposal and reference prompt/report files were not found on disk.
- **Non-blocking warning:** `StarletteDeprecationWarning: Using httpx with starlette.testclient is deprecated; install httpx2 instead.` (1 warning during pytest).
- **Rate-limit cleanup:** `rate_limit_events` rows are inserted during auth requests; periodic pruning can be added with the Phase 4 worker job scheduler.
- **Note on claims:** This review reports what was implemented and verified by the tests listed above; it does not claim the system is fully secure or compliant.
