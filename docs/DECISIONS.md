# Decisions & Conflicts Log (`docs/DECISIONS.md`)

All conflicts and assumptions are recorded here under the **Order of Authority** (Section 2):
1. Money-safety and security rules in the backend build specification
2. Group 8's proposal in `reference/` *(not yet present in workspace)*
3. Prototype behaviour and data in `reference/prototype/`
4. The two reference documents (`nova-bank-ui-recreation-prompt.md`, `nova-bank-refinement-completion-report.md`) *(not yet present in workspace)*

---

## DEC-001: Pending Transaction Hold & Seeded Available Balance
- **Status:** Accepted (Authority #1 supersedes Prototype)
- **Conflict:** Prototype (`reference/prototype/app.js:3444`) does not reduce balance on Pending; Section 5.5 & Section 6 require `available_balance = ledger_balance - active_holds`.
- **Decision:** Alex Mensah's seeded Everyday Account (`1029384756`) has ledger-derived posted balance `497_950` pesewas (`GH₵ 4,979.50`) minus `15_200` pesewas (`GH₵ 152.00`) active hold for pending `Volta Power Co.` (`NB-TXN-88241`), yielding **Available Balance = `482_750` pesewas (`GH₵ 4,827.50`)** with global ledger sum = `0`.

## DEC-002: Scope Transition to Backend-Only Specification & Paused `app/`
- **Status:** Accepted
- **Context:** An earlier turn scaffolded a Flutter `app/` folder and an initial 6-module `backend/` skeleton from the full-stack prompt. The current brief explicitly specifies **backend only** ("Do not build any mobile or web user interface. Generated API documentation is enough.") with **13 modules**, PostgreSQL triggers, transactional outbox, back office, maker-checker, reconciliation, standalone `simulator` container, Hypothesis, and Locust.
- **Decision:** Do **not** delete `app/`. Leave `app/` untouched and paused, excluded from all backend work, CI workflows, and backend phase reviews. Restructure `backend/` into the 13 modules plus `simulator/` in Phase 1, reusing valid existing code and setup where correct (keep `reference/prototype/` untouched as read-only reference).

## DEC-003: Prototype Extras vs. Backend Scope
- **Status:** Accepted (Following Backend Spec Sections 5–10)
- **Conflict:** `reference/prototype/app.js` contains demo UI sheets for Nova Flex Loan, Nova Virtual Card, Mobile Money (`To MoMo`), QR Request Money, Savings Vault, and Data Bundles. None of those appear in the backend brief (Sections 5, 8, 9, 10), which specifies Everyday Account, Transfers (bank), Payments (bills), Purchases (airtime), History, Safety/Disputes, and Back Office.
- **Decision:** Implement strictly the domain specified in Sections 4–10 (no loans, virtual cards, MoMo wallets, QR payments, or savings vaults). Keep the seeded `QuickMart Online` (`GH₵ 320.00`) unfamiliar debit for Journey 4.

## DEC-004: PIN Security (Argon2id + Pepper, Weak PIN Rejection, Demo Seed Exception)
- **Status:** Accepted (Authority #1)
- **Decision:**
  - All PINs hashed via `Argon2id(pin + PIN_PEPPER)` where `PIN_PEPPER` is loaded from env vars outside PostgreSQL.
  - New accounts, PIN changes, and PIN resets reject obvious PINs (`0000`..`9999` repeating, `1234`, `4321`, `0123`, `2345`, `3456`, `4567`, `5678`, `6789`, `9876`, `1122`, `2580`, `1990`..`2029`).
  - Alex Mensah's demo PIN `1234` is permitted **only** by the demo seed script when `DEV_TOOLS_ENABLED=true` / non-production.

## DEC-005: Registration OTP Ordering & Safeguards
- **Status:** Accepted with Mandatory Conditions
- **Context:** Section 7 states: *"Registration: name, mobile number, region, consent, one-time code, 4-digit PIN."*
- **Decision:** Two-step registration flow (`POST /v1/auth/register` -> `POST /v1/auth/register/verify`) with the following mandatory safeguards:
  1. **No plaintext PIN storage:** Never store the PIN in plain text while the OTP is pending; compute and store only the peppered Argon2id hash (`Argon2id(pin + PIN_PEPPER)`) on `pending_registrations`.
  2. **OTP lifecycle & rate limits:** OTPs expire (e.g., 5 minutes), enforce a strict maximum number of attempts (e.g., 5), and are rate-limited on both issue and verify endpoints.
  3. **Anti-enumeration for existing numbers:** An already-registered mobile number receives the exact same `202` API response shape and never results in a second user or second account.
  4. **Retry-safe verification (no double account / no double credit):** Retrying `POST /v1/auth/register/verify` must never create a second account or a second `GH₵ 1,000.00` opening credit — enforced via row-locked `pending_registrations.status`, `UNIQUE(users.mobile_number)`, and a unique opening-credit journal key `opening-credit:<user_id>` in `ledger_journals`.
  5. **Consent timestamp:** Record when consent was given (`consent_accepted_at` UTC `TIMESTAMPTZ`) on both `pending_registrations` and `users`.
  6. **Future client impact:** Note that **the future Flutter app will need a registration OTP verification screen that the original prototype in `reference/prototype/` does not have.**

## DEC-006: Reference Documents, Proposal & Flutter App Refinement
- **Status:** Partially Resolved (Proposal still missing)
- **Observation:**
  - Git remote `origin` (`https://github.com/shadrac-45/Mobile-app.git`) is configured, commit `9e2f62a` is tagged `fullapp-phase1`, and existing commits (`main` and `fullapp-phase1`) are pushed.
  - `reference/nova-bank-refinement-completion-report.md` was supplied by the user and reconciled with the Flutter app (`app/`): Welcome screen with sage `#DBE3DC` background and logo slide-in, sign-out to Welcome, 4 independent quick-action tiles including Receive Money (with 8s auto-remask), lighter Home recent rows with semantic colour + icon + screen-reader labels, Transfer/Payment/Purchase terminology, Cancel confirmation dialogs, disabled-until-valid buttons with helper text, dynamic bill reference labels (`Meter number` vs `Customer reference`), background balance hide, and Text size / Reduce transparency / Reduce motion toggles.
  - Group 8's `proposal.pdf`/`.pptx` and `nova-bank-ui-recreation-prompt.md` remain absent from `reference/`.
  - Note: The report mentions a group rename discussion ("Nova Bank" -> "Ember Bank"); the user chose to keep **Nova Bank** branding for now.

## DEC-007: Phase B1.1 Part B — `phosphor_flutter` Compatibility, Saturation Boost & Contrast Opacity
- **Status:** Accepted / Documented
- **Findings:**
  1. **`phosphor_flutter 2.1.0` compiler incompatibility on Flutter 3.44.8 / Dart 3.12.2:** `2.1.0` is the latest release on pub.dev, and it fails compilation with: `phosphor_icon_data.dart:5:32: Error: The class 'IconData' can't be extended outside of its library because it's a final class.` Removed `phosphor_flutter` from `app/pubspec.yaml` (zero new packages added) and used one built-in Material Icons family on `EmberFloatingDock` (`Icons.home_outlined`/`home_rounded`, `Icons.swap_horiz_outlined`/`swap_horiz_rounded`, `Icons.history_outlined`/`history_rounded`, `Icons.account_circle_outlined`/`account_circle_rounded`) and `TransfersTabScreen`.
  2. **Saturation boost (`VIS-02`):** Implemented via `ui.ImageFilter.compose(outer: ui.ImageFilter.blur(sigmaX: sigma, sigmaY: sigma), inner: ui.ColorFilter.matrix(_saturationMatrix(sat)))` in `app/lib/core/widgets/ember_glass.dart`. Verified rendering cleanly in Flutter `3.44.8` tests and screenshot captures.
  3. **Contrast-driven glass adjustments (`VIS-03`):** Raised Level 1 light fill from `62%->34%` to `78%->62%` (dark `72%->60%`), Level 2 light fill from `72%->48%` to `84%->72%` (dark `80%->68%`), deepened Level 3 gradient to `#A33409`/`#8C2D0D`/`#6E240B` (`90–95%`), softened Level 3 top-left glare from `0.24` to `0.10`, deepened `lightInk2` to `#44403C`, added dark-mode semantic inks (`#86EFAC`, `#93C5FD`, `#FCA5A5`), and switched `TextButton`/`OutlinedButton` light foreground and bell badge background to `NovaColors.brandInk` (`#9A3412`).
  4. **Outer-only glass shadow:** Replaced `BoxShadow` on outer `DecoratedBox` with `_OuterOnlyShadowPainter` (`PathFillType.evenOdd` clipping out the glass `RRect`) so no sharp rectangular shadow box shows through translucent glass surfaces.

## DEC-008: OS Biometric Authentication & Client-Side Multi-Step Onboarding
- **Status:** Accepted / Implemented
- **Context:** Added native biometric authentication (`local_auth 3.0.3`, no new dependencies added) and a 10-stage guided customer onboarding flow for the HCI demonstration without altering `backend/` or violating Act 843 data minimisation.
- **Decisions:**
  1. **Biometric auth architecture (Phase 1):**
     - Switched Android `MainActivity` to `FlutterFragmentActivity` and added `USE_BIOMETRIC` / `USE_FINGERPRINT` permissions.
     - Delegated all biometric checks strictly to the OS via `local_auth 3.0.3` (`biometricOnly: true`, `sensitiveTransaction: true`, `persistAcrossBackgrounding: true`). The app never stores biometric templates or raw PINs.
     - Stored only encrypted account binding metadata (`userId`, `fullName`, `mobileNumber`, rotating `refreshToken`) in `FlutterSecureStorage`.
     - Enabling biometrics requires a live OS biometric check first. Biometric sign-in calls the OS prompt BEFORE `/v1/auth/refresh`, checks `profile.id == config.userId` (clearing binding on mismatch), and rotates the stored refresh token.
     - `restoreSession()` does not bypass the lock screen when biometric login is enabled. `signOut(allDevices: false)` preserves the encrypted binding for biometric re-entry while clearing active session tokens (`allDevices: true` clears the binding).
     - `HomeScreen` presents a one-time optional enable dialog after normal sign-in; `SettingsScreen` provides a Security card with toggle, status, and disabled fallback on unsupported/unenrolled devices.
  2. **Multi-step onboarding vs. Act 843 data minimisation (Phase 2):**
     - Replaced `/register` with the 10-stage `OnboardingFlowScreen` (Welcome → Personal Info → Contact & Simulated OTPs → Simulated Identity/Ghana Card → Employment & Financial Profile → Security Setup → Account Preferences → Unchecked Terms & Consent → Final Review with per-section Edit → Account Creation Success).
     - All simulated KYC items (Ghana Card / document capture / selfie capture / verification status), simulated OTP codes (`482910` email / `739204` phone), login password, security questions/answers, employment profile, and simulated account type labels remain strictly client-side with clear demonstration disclaimers.
     - `POST /v1/auth/register` continues to receive **only** minimal required fields (`full_name`, `mobile_number`, `region`, `consent_accepted`, `pin`, `device_fingerprint`, `device_name`) and creates the server-side Everyday Account upon OTP verification (opening balance changed to `GH₵ 0.00` by DEC-009).


## DEC-009: New Accounts Open With a Zero Balance
- **Status:** Accepted (owner instruction, 22 December 2026)
- **Change:** `POST /v1/auth/register/verify` no longer posts the `GH₵ 1,000.00` `opening-credit:<user_id>` journal. A new Everyday Account starts at `0` pesewas posted and available. This supersedes the GH₵ 1,000.00 wording in DEC-005, `API_CONTRACT_DRAFT.md`, `DATA_MODEL.md` and earlier phase reviews.
- **Unchanged safeguards:** retrying verify still creates exactly one user and one account (row-locked `pending_registrations`, `UNIQUE(users.mobile_number)`). With no credit there is nothing to double-post.
- **Seeded demo customer:** Alex Mensah keeps his seeded balance (`GH₵ 4,827.50` available); only newly registered accounts are affected. Existing registered accounts keep the balance they already have (the ledger is append-only).
- **Tests:** identity tests now assert `0` balance and `0` opening-credit journals. Payment and history tests that move money fund their test user explicitly through `LedgerService` (`test-funding:<account_id>`) before transacting.

## DEC-010: Login Connectivity Repair, Error Classification & Future-Feature Foundations
- **Status:** Accepted / Implemented (25 December 2026)
- **Root causes of login "server error / unable to connect":**
  1. Single-transport URL coupling: `AppConfig.apiBaseUrl` defaulted to `http://10.0.2.2:8000` (Android emulator only), while physical-device release builds baked `http://127.0.0.1:8000` (which hits the phone's own loopback whenever USB `adb reverse` disconnects) and cached custom URLs had no automatic fallback.
  2. `ApiClient._mapError` misclassified any HTTP response whose body was not already decoded as `Map<String, dynamic>` (e.g., raw `String` Problem Details or non-JSON `500`/`503` bodies) as `NETWORK_ERROR` (`"Unable to connect to the Ember Bank server"`).
  3. `docker-compose.yml` defaulted `DEV_TOOLS_ENABLED` to `false` in local development, disabling `/v1/dev/otp-inbox` during new-device `DEVICE_BIND` login challenges, and `entrypoint.sh` did not run idempotent `scripts.seed` on fresh non-production volumes.
  4. Flutter's `:integration_test` Android plugin used dynamic `+` Maven selectors (`androidx.test:runner:1.2+`, `rules:1.2+`, `espresso-core:3.3+`), causing `assembleRelease` to fail whenever external Maven metadata hosts were unreachable.
- **Decisions & Architectural Foundations (Migration `20261225_0003`):**
  1. **Resilient API connectivity & distinct error mapping:** `ApiClient` auto-discovers reachable `/health` endpoints across configured Wi-Fi LAN, USB (`127.0.0.1:8000`), and emulator (`10.0.2.2:8000`) candidates on TCP connect failures only (never retrying HTTP responses), and `_mapError` strictly separates HTTP auth/lockout/validation/503/500 responses from network timeouts and unreachable-host errors.
  2. **Database unavailable & container hardening:** Added `OperationalError` / `InterfaceError` handlers returning `503 SERVICE_UNAVAILABLE` Problem Details without leaking DSNs, structured logging on unhandled 500s, `Cache-Control: no-store` on `/v1/*`, `STAFF_SIGN_IN_FAILED` audit entries, automatic worker pruning of expired `rate_limit_events`, non-root `appuser` (`uid 10001`) in `backend/Dockerfile` and `simulator/Dockerfile`, `restart: unless-stopped`, and pinned AndroidX test versions (`1.2.0` / `3.3.0`) + `android:allowBackup="false"`.
  3. **Exact `DEVICE_BIND` & per-device biometric status (Phase 3A):** Linked `otp_challenges.device_id` so `verify_code` trusts the exact requesting device even when prior revoked devices exist, and added `devices.biometric_enabled` / `biometric_enrolled_at` (`PATCH /v1/auth/devices/current/biometric`) while keeping biometric templates strictly on the mobile OS.
  4. **Act 843 data-minimised onboarding foundation (Phase 3B):** Added `customer_onboarding_profiles` (`GET/PUT /v1/me/onboarding` with `extra="forbid"`) storing simulated verification states and preferences only — never national ID numbers, document scans, passwords, or security-question answers (`AGENTS.md` Section 4.1).
  5. **Virtual cards, notifications & analytics foundations (Phase 3C–3E):** Added `virtual_cards` table foundation with integer-pesewa limit constraints (deferred full card endpoints/UI per `DEC-003` until approved), `alerts.category`/`severity` + `NotificationsService.create_alert()`, and `transactions.spending_category` + composite index `ix_transactions_acct_status_dir_created`.

## DEC-011: Complete Project Rename from Nova Bank to Ember Bank
- **Status:** Accepted / Implemented (`2026-12-25`) — Renamed the repository, packages, containers, database, database roles, Android application ID (`edu.gctu.group8.ember_bank`), storage keys, metrics, error URLs, and reference prototype completely from Nova Bank to Ember Bank (preserving historical outputs in `docs/reviews/`, `docs/evidence/`, and earlier decisions above).
