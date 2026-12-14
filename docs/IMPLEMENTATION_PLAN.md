# Nova Bank — Implementation Plan & Gap List (Phase 0)

This plan covers Phases 1–7 from clean setup to verified full-stack delivery, grounded in the prototype source inspected in `index.html`, `styles.css`, `app.js`, and `tests.js`.

---

## 1. Gap List & Discrepancies Found in Phase 0

### A. Missing Reference Artifacts & Repo Setup
1. **`reference/` folder does not exist yet:** The coded prototype (`index.html`, `styles.css`, `app.js`, `manifest.webmanifest`, `sw.js`, `tests.js`, `assets/`) is currently in the workspace root.
2. **Missing `reference/proposal.pdf` (or `.pptx`):** Authority #2 (scope & journeys) is not in the workspace.
3. **Missing `reference/nova-bank-ui-recreation-prompt.md` and `reference/nova-bank-refinement-completion-report.md`:** Authority #4 documents are not in the workspace.
4. **Missing light/dark prototype screenshots:** Not in the workspace (we can capture screenshots directly from the local prototype before Phase 4 if you don't have separate ones).
5. **No Git repository initialized:** `C:\Users\HP\Desktop\HCI` has no `.git` directory or remote URL yet, so commit & push cannot run until initialized/configured.

### B. Conflicts Between Prototype and Build Prompt (See `docs/DECISIONS.md`)
| # | Item in Prototype | Prompt Requirement | Resolution |
| --- | --- | --- | --- |
| 1 | Pending tx does **not** reduce balance until 2nd refresh (`app.js:3444`) | Sec 7.5 (Authority #1): Pending places a **hold** reducing Available Balance immediately | **Authority #1 wins:** Active hold reduces Available Balance; Alex's seeded posted balance is GH₵ 4,979.50 minus GH₵ 152.00 hold = GH₵ 4,827.50 Available |
| 2 | `Nova Flex Loan` offer & sheet (`app.js:945-1025`) | Sec 3: **Out of scope: loans** | **Confirm:** Omit unless proposal requires it |
| 3 | `Nova Virtual Card` strip & sheet (`app.js:854-943`) | Sec 3: **Out of scope: cards** | **Confirm:** Omit card management; keep historical `QuickMart Online` debit for Journey 4 |
| 4 | `Mobile Money` / `To MoMo` (`app.js:2347, 2514`) | Sec 3: **Out of scope: mobile money wallets** | **Confirm:** Omit MoMo channel; bank transfers only |
| 5 | `Request money` QR tab on Receive (`app.js:2208-2274`) | Sec 3: **Out of scope: QR payments** | **Confirm:** Omit QR tab; keep Account Details + 8s reveal + copy/share |
| 6 | `Nova Savings Vault` (14.5% p.a.) & Auto-Save Round-Ups (`app.js:1027-1117, 1958`) | Sec 3 & 10: Everyday Account only; investments out of scope | **Confirm:** Omit Savings Vault & round-ups |
| 7 | `Data Bundles` tab in Airtime; `Money in/out` bar & `.txt` statement in History | Sec 3: Lists `Airtime`, excludes `spending analytics` | **Confirm:** Keep or trim Data Bundles & History summary/export |
| 8 | PIN-only single-user sign-in & hardcoded recovery code `482913` | Sec 8 & 10: Multi-user isolation, device binding, server OTP in dev inbox only | **Authority #1 wins:** Mobile + PIN on unbound device, PIN-only on bound device (+ Switch account), server-generated OTP in dev inbox |

### C. Technical Gaps Between Prototype and Real Product
- No server persistence, no PostgreSQL database, no double-entry ledger, no row locking, no idempotency keys, no background worker.
- No Argon2id hashing, no JWT/refresh token rotation, no server-side revocation, no rate limiting, no object-level access control, no audit log.
- No server-side quote calculation or account-reveal authorization endpoint.
- No Flutter client, no bundled `IBM Plex Sans` font assets, no `flutter_secure_storage`, no `local_auth`, no offline/loading/error screen states, no session inactivity warning dialog.

---

## 2. Phase-by-Phase Execution Plan

### Phase 1 — Project Setup, Database, Migrations, Seed & CI
- Organize repo layout: `app/`, `backend/`, `docs/`, `reference/` (read-only), `docker-compose.yml`, `README.md`, `AGENTS.md`, `.github/workflows/ci.yml`.
- Check and pin latest stable Python (FastAPI, Pydantic v2, SQLAlchemy 2, Alembic, psycopg, argon2-cffi, PyJWT, pytest, ruff, mypy) and Flutter/Dart (flutter_riverpod, go_router, dio, flutter_secure_storage, local_auth, connectivity_plus, uuid) package versions.
- Create PostgreSQL schema via Alembic covering all 20+ tables (`users`, `credentials`, `devices`, `sessions`, `otp_challenges`, `accounts`, `quotes`, `ledger_entries`, `transactions`, `holds`, `idempotency_keys`, `recipients`, `banks`, `billers`, `bill_customers`, `networks`, `alerts`, `dispute_reports`, `dispute_events`, `audit_log`, `jobs`).
- Implement deterministic seed script (`Alex Mensah`, Everyday Account `•••• 4756`, Available Balance `GH₵ 4,827.50`, 3 banks, 2 saved recipients + 1 lookupable recipient, 9 billers across 4 categories, 3 bill customers, 2 networks, 4 transactions, 2 alerts, demo PIN `1234` Argon2id-hashed) and one-command demo reset (`scripts/reset_demo.py`).
- Configure Docker Compose (`db`, `api`, `worker`) so a clean clone starts with `docker compose up --build`.
- Set up GitHub Actions CI for backend lint/typecheck/tests and Flutter analyze/tests.
- Write `docs/reviews/phase-1.md`.

### Phase 2 — Authentication, Sessions & Security Controls
- Implement `auth` module (`router.py`, `service.py`, `repository.py`):
  - Registration (name, mobile, region, consent, double-entered PIN) creating isolated user + Everyday Account with `GH₵ 1,000.00` ledger opening credit.
  - Login with Argon2id PIN verification, sliding-window rate limiting, 3-attempt lockout (`LOCKED`), device registration & new-device OTP challenge.
  - Dev-only OTP inbox (`GET /v1/dev/otp-inbox`, returns 404 when `DEV_TOOLS_ENABLED=false`).
  - Short-lived JWT access tokens + rotating single-use refresh tokens (family revocation on reuse), server-side revocation on logout / PIN change / PIN reset, inactivity keepalive endpoint.
  - Authorised account number reveal endpoint (`POST /v1/accounts/{id}/reveal`) with audit logging.
- Write comprehensive pytest security suite: Argon2id verification, lockout after 3 wrong PINs, OTP verification & expiry, refresh rotation & reuse attack revocation, cross-user IDOR tests failing on accounts/transactions/alerts/recipients/disputes, dev endpoints disabled when flag off.
- Write `docs/reviews/phase-2.md`.

### Phase 3 — Double-Entry Ledger, Transaction Engine & Background Worker
- Implement `ledger` module (sole writer of `ledger_entries` and `holds`):
  - Atomic `SELECT ... FOR UPDATE` on account row.
  - Double-entry journals balancing to zero across user accounts and system clearing/fee/funding accounts.
  - Hold creation (`ACTIVE`), settlement (`CAPTURED` + debit journal), and release (`RELEASED`).
- Implement `payments` module + simulated `providers` adapters (`BankAdapter`, `BillerAdapter`, `TelecomAdapter`):
  - Server-calculated quotes (`POST /v1/quotes`) with tiered transfer fees (`GH₵ 1.00` <= `GH₵ 500`, `GH₵ 2.50` > `GH₵ 500`), flat bill fee (`GH₵ 2.00`), free airtime (`GH₵ 0.00`).
  - Confirmation (`POST /v1/transactions/confirm`) with mandatory `Idempotency-Key`, PIN re-verification, atomic hold/debit, explicit `status`, `money_deducted`, `reversal_status`.
  - Weak-connection recovery (`GET /v1/transactions/by-idempotency/{key}`) and pending status refresh (`POST /v1/transactions/{id}/refresh`).
  - Dev scenario switch (`auto`, `success`, `weak_connection`, `network_down`, `reversal`) gated by `DEV_TOOLS_ENABLED=true`.
- Implement `disputes` module (alerts, dismiss, dispute creation, 3-step timeline events) and `worker` process (`SKIP LOCKED` polling on `jobs` for pending settlement checks, `FAILED (deducted)` reversals, notifications).
- Write pytest concurrency & money-safety suite proving: zero double-spend under parallel requests, zero duplicate debit on idempotent retry, double-entry sum == 0 across all states, hold reduces available balance and releases/settles cleanly, automatic reversal completes on `failed_deducted`.
- Write `docs/reviews/phase-3.md`.

### Phase 4 — Flutter Design System & Component Gallery
- Bundle `IBM Plex Sans` (400, 500, 600) and `nova-bank-logo.png` in `app/assets/`.
- Translate every token from `styles.css` into `app/lib/core/theme/` (`NovaColors`, `NovaTypography`, `NovaRadii`, `NovaGlassTokens`, light & dark `ThemeData`, `ReduceTransparency`, `ReduceMotion`, 3 text scales `1.0` / `1.15` / `1.30`).
- Build reusable `core/widgets/`: ambient orange blobs backdrop, selective glass containers (`NovaHeroCard`, `NovaQuickTile`, `NovaGlassPanel`, `NovaGlassDialog`, `NovaGlassSheet`), solid cards/rows, `StatusChip` (icon + word + colour), `NoticeBanner`, 3x4 `NovaNumericKeypad`, `PinDots`, `NovaSwitchRow`, `NovaButton` (48px primary/secondary/danger/text), `WhyLine`, and resilient `AsyncStateView` (loading skeleton, empty, error, offline).
- Build a dev-only Component Gallery screen verifying light/dark, reduce transparency, and text scales against the prototype, plus widget tests checking 44px+ hit targets, contrast, and semantics.
- Write `docs/reviews/phase-4.md` with light & dark screenshots.

### Phase 5 — Four Core Journeys End-to-End (Android + Web vs. Live Backend)
- Implement Riverpod controllers, repositories, Dio client (timeouts, safe-read retries only, offline detector, JWT refresh interceptor), `flutter_secure_storage`, `local_auth`, app-switcher balance masking, and inactivity timeout dialog.
- Build and verify sequentially against the real Docker Compose backend:
  1. **Journey 1:** Welcome (1s logo slide-in) -> Sign In (PIN / biometric / device OTP / lockout) -> Home (balance hide/show, recent 4, alerts).
  2. **Journey 2:** Send Money -> Choose Bank -> Lookup -> Amount -> Review (server quote) -> PIN Confirm (with `Idempotency-Key`) -> Processing -> Transfer Successful -> Receipt & Save Recipient.
  3. **Journey 3:** Weak connection / Pending payment (drop before PIN vs. drop after PIN -> Pending with hold -> idempotent recovery -> worker settlement; plus `FAILED (deducted)` reversal with no "Try again" button).
  4. **Journey 4:** Unfamiliar debit alert -> Alert Detail -> Transaction Detail -> Report Transaction -> Report Received -> Request Status 3-step timeline.
- Run `flutter_test` and `integration_test` for all four journeys.
- Write `docs/reviews/phase-5.md`.

### Phase 6 — Remaining In-Scope Screens
- Build and connect all remaining in-scope screens to the live backend:
  - Create Account (3 steps, isolated GH₵ 1,000.00 new user), Reset PIN (3 steps via OTP inbox).
  - Receive Money (masked details, 8s authorised reveal, copy/share).
  - Transfers hub (saved recipients search, recent transfers repeat).
  - Pay Bills (category -> provider search -> meter/customer lookup -> amount -> review -> PIN -> result).
  - Airtime (network, phone, amount, review -> PIN -> result).
  - History (search, type/status glass filter sheet, grouped list), Transaction Detail, Receipt (download/share).
  - Alerts list, Profile, Your Information (8s reveal), Settings (privacy toggles, change PIN), Display & Text (theme, 3 scales, reduce transparency, reduce motion), Help Centre (FAQs, support requests), Sign Out confirmation dialog.
  - Dev-only Presenter/Demo Sheet (when `DEV_TOOLS_ENABLED=true`: scenario switch, OTP inbox viewer, reset demo).
- Verify every screen is reachable and backed by server state.
- Write `docs/reviews/phase-6.md`.

### Phase 7 — Accessibility Audit, Offline Hardening, Final Docs & Verification
- Complete WCAG 2.2 AA audit across every screen: 44px+ touch targets, 4.5:1+ contrast in light/dark & reduce transparency, 130% text scale overflow checks, reduce motion, screen reader semantic labels, icon+word+colour status badges.
- Verify offline, loading, empty, and error states on every data-loading screen.
- Run full security & quality verification loop (backend ruff/mypy/pytest, Flutter analyze/tests/integration tests, web build, Android APK build).
- Finalize `docs/ARCHITECTURE.md` (matched to final code), `docs/HCI_TRACEABILITY.md`, `docs/DECISIONS.md`, `README.md` with exact run commands, and `docs/reviews/phase-7.md`.

---

## 3. Environment Verified in Phase 0

| Tool | Version Detected |
| --- | --- |
| Python | `3.14.6` |
| Flutter / Dart | `Flutter 3.44.8 (stable)` / `Dart 3.12.2` |
| Docker / Compose | `Docker 29.10.1` / `Docker Compose v5.8.1` |
| Git | `C:\Git\cmd\git.exe` (repo not yet initialized) |
| Node.js | Available (`node tests.js` -> 6/6 prototype tests pass) |
