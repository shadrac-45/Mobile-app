# Phase B1.1 — Part A Review (`NB-UI-1.0`: `TRF-13`, `AIR-01`)

## 1. Summary

Completed **Phase B1.1 — Part A** only: replaced the three fictional banks with the 23 Bank of Ghana licensed bank names (text only, alphabetical, searchable), seeded the 6 exact mock recipient accounts (requiring both bank and 10-digit account number to match), replaced the two fictional airtime networks with `MTN`, `Telecel`, and `AT` (`Formerly AirtelTigo`) in exact order from a single backend list, updated the Flutter transfer, bank chooser, and airtime screens, renamed user-visible `"Nova Bank"` strings to `"Ember Bank"`, added automated backend and Flutter tests, updated `docs/openapi.json`, and created `docs/TRACEABILITY.csv`.

Part B (backdrop, 5-layer glass, floating dock, `phosphor_flutter`, contrast script, before/after screenshots, profile frame times) has **not** been started. `reference/` is untouched.

## 2. Scope & Requirement IDs

- **`TRF-13`** (`NB-UI-1.0` §2): 23 real Ghanaian banks (Bank of Ghana register) displayed alphabetically and searchable by display name, official name, and search words; text only (no logos, icons, or brand colours); honesty note `"Bank names are real. Every account in this demo is simulated."`; 6 exact mock accounts matching only when bank and 10-digit account number both match.
- **`TRF-02` / `TRF-03`** (`NB-UI-1.0` §2.4): `"Check recipient"` disabled until bank chosen and 10 digits entered (with reason line); `"Account found"` and `"We could not find this account"` / `"No money has been deducted."` with `"Edit recipient details"` and `"Get help"`; example hint `Example for the demo: GCB Bank, 1000200030`.
- **`AIR-01`** (`NB-UI-1.0` §3): `MTN`, `Telecel`, and `AT` (helper `"Formerly AirtelTigo"`) in exact order from one list (`GET /v1/networks`); text only (no logos or network colours); 10-digit phone number starting with `0` without checking prefix against network.
- User-visible `"Nova Bank"` -> `"Ember Bank"` text rename only (technical identifiers kept untouched and listed in Section 6).

## 3. Changes Made

### Migration (existing applied migration `20261214_0001` untouched)
- Added [20261220_0002_banks_networks_metadata.py](file:///c:/Users/HP/Desktop/HCI/backend/alembic/versions/20261220_0002_banks_networks_metadata.py):
  - `banks`: added nullable `official_name` (`VARCHAR(160)`) and `search_terms` (`VARCHAR(160)`).
  - `networks`: added nullable `helper_text` (`VARCHAR(120)`) and `sort_order` (`INTEGER`, `NOT NULL`, server default `0`).

### Backend
- Recipients ([models.py](file:///c:/Users/HP/Desktop/HCI/backend/app/modules/recipients/models.py), [schemas.py](file:///c:/Users/HP/Desktop/HCI/backend/app/modules/recipients/schemas.py), [repository.py](file:///c:/Users/HP/Desktop/HCI/backend/app/modules/recipients/repository.py), [service.py](file:///c:/Users/HP/Desktop/HCI/backend/app/modules/recipients/service.py), [router.py](file:///c:/Users/HP/Desktop/HCI/backend/app/modules/recipients/router.py)): expose `official_name` and `search_terms`, sort alphabetically by `Bank.name ASC`, and support optional `GET /v1/banks?q=` filtering across `name`, `official_name`, and `search_terms`.
- Billing / Networks ([models.py](file:///c:/Users/HP/Desktop/HCI/backend/app/modules/billing/models.py), [schemas.py](file:///c:/Users/HP/Desktop/HCI/backend/app/modules/billing/schemas.py), [repository.py](file:///c:/Users/HP/Desktop/HCI/backend/app/modules/billing/repository.py), [service.py](file:///c:/Users/HP/Desktop/HCI/backend/app/modules/billing/service.py)): expose `helper_text` and `sort_order`, ordered by `Network.sort_order ASC, Network.name ASC`.
- User-visible `"Nova Bank"` -> `"Ember Bank"` in [config.py](file:///c:/Users/HP/Desktop/HCI/backend/app/core/config.py) (`app_name = "Ember Bank API"`), [disputes/service.py](file:///c:/Users/HP/Desktop/HCI/backend/app/modules/disputes/service.py), and [identity/service.py](file:///c:/Users/HP/Desktop/HCI/backend/app/modules/identity/service.py).
- Re-exported [docs/openapi.json](file:///c:/Users/HP/Desktop/HCI/docs/openapi.json) (59 paths, `"title": "Ember Bank API"`, includes `official_name`, `search_terms`, `helper_text`, `sort_order`).

### Seed & Scripts
- Updated [seed.py](file:///c:/Users/HP/Desktop/HCI/backend/scripts/seed.py):
  - All 23 Bank of Ghana licensed banks in alphabetical order with exact display names, official names (including `Societe General Ghana Plc` as specified in `NB-UI-1.0` §2.2), and search terms.
  - All 6 exact mock recipient accounts: `GCB` `1000200030` (`Kofi Boateng`), `ECO` `2000300040` (`Ama Serwaa`), `FID` `3000400050` (`Kwame Mensah`), `SBG` `4000500060` (`Akosua Frimpong`), `ABSA` `5000600070` (`Yaw Owusu`), `CAL` `6000700080` (`Efua Quansah`).
  - 3 airtime networks in exact order: `MTN` (`None`, `1`), `Telecel` (`None`, `2`), `AT` (`"Formerly AirtelTigo"`, `3`).
  - Idempotent upsert for banks and networks.
  - `SYSTEM_ACCOUNTS` display names -> `"Ember Bank ..."`, `"NovaTV Cable"` -> `"EmberTV Cable"`, Alex's saved recipients -> `GCB` & `ECO`, `tx_kofi` bank -> `"GCB Bank"`.
  - Updated print strings in `seed.py` and [reset_demo.py](file:///c:/Users/HP/Desktop/HCI/backend/scripts/reset_demo.py) to `"Ember Bank"`.

### Flutter App (`app/`)
- Added [choose_bank_screen.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/payments/choose_bank_screen.dart): honesty banner at top (`"Bank names are real. Every account in this demo is simulated."`), search matching `name`, `official_name`, and `search_terms`, alphabetical text-only rows (zero `Image`, zero `Icon`, zero bank brand colours).
- Updated [transfer_screen.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/payments/transfer_screen.dart): replaced dropdown with tappable `Choose bank` picker, added `helperText: 'Example for the demo: GCB Bank, 1000200030'`, digits-only 10-digit field, disabled-until-valid `'Check recipient'` button with reason line, `'Account found'` summary with `'Edit recipient details'`, and `'We could not find this account'` / `'No money has been deducted.'` with `'Edit recipient details'` and `'Get help'` dialog.
- Updated [airtime_screen.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/payments/airtime_screen.dart): text-only selectable list for `MTN`, `Telecel`, `AT` in API order with `'Formerly AirtelTigo'` helper text (zero logos or network colours), 10-digit phone starting with `0` validation without prefix checking against network, quick amounts `GH₵ 5`, `10`, `20`, `50`, fee-free note, `'Review Purchase'`.
- Renamed user-visible `"Nova Bank"` -> `"Ember Bank"` in [AndroidManifest.xml](file:///c:/Users/HP/Desktop/HCI/app/android/app/src/main/AndroidManifest.xml), [app.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/app.dart), [api_client.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/core/network/api_client.dart), [auth_controller.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/auth/auth_controller.dart), [register_screen.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/auth/register_screen.dart), [sign_in_screen.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/auth/sign_in_screen.dart), [home_screen.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/home/home_screen.dart), [receive_money_screen.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/home/receive_money_screen.dart), and [settings_screen.dart](file:///c:/Users/HP/Desktop/HCI/app/lib/features/settings/settings_screen.dart).

### Tests & Traceability
- Created [test_trf13_and_air01.py](file:///c:/Users/HP/Desktop/HCI/backend/tests/test_trf13_and_air01.py) (5 tests).
- Updated [test_payments_and_webhooks.py](file:///c:/Users/HP/Desktop/HCI/backend/tests/test_payments_and_webhooks.py), [test_history_disputes_and_backoffice.py](file:///c:/Users/HP/Desktop/HCI/backend/tests/test_history_disputes_and_backoffice.py), [test_observability_and_errors.py](file:///c:/Users/HP/Desktop/HCI/backend/tests/test_observability_and_errors.py), and [prepare_loadtest.py](file:///c:/Users/HP/Desktop/HCI/backend/loadtests/prepare_loadtest.py).
- Created [choose_bank_and_airtime_test.dart](file:///c:/Users/HP/Desktop/HCI/app/test/choose_bank_and_airtime_test.dart) (2 widget tests verifying honesty line, alphabetical sorting, search matching, zero icons/images inside bank rows and network options, exact `MTN`/`Telecel`/`AT` ordering, and `'Formerly AirtelTigo'` helper text).
- Created [docs/TRACEABILITY.csv](file:///c:/Users/HP/Desktop/HCI/docs/TRACEABILITY.csv).

## 4. Commands Run & Real Output

### Docker Compose & Container Health
```
docker compose up -d --build api worker
# All 4 containers healthy:
NAMES                  STATUS
novabank-worker        Up 3 minutes (healthy)
novabank-api           Up 3 minutes (healthy)
novabank-simulator     Up 8 hours (healthy)
novabank-db            Up 9 hours (healthy)
```

### Alembic Round-Trip & Demo Reset
```
INFO  [alembic.runtime.migration] Running downgrade 20261220_0002 -> 20261214_0001, Add metadata columns for banks (official_name, search_terms) and networks (helper_text, sort_order).
INFO  [alembic.runtime.migration] Running upgrade 20261214_0001 -> 20261220_0002, Add metadata columns for banks (official_name, search_terms) and networks (helper_text, sort_order).
...
Ember Bank demo reset complete: {'created_alex': True, 'alex_posted_pesewas': 497950, 'alex_available_pesewas': 482750, 'global_net_sum': 0}
```

### Backend Static Checks, Tests & Audit
```
ruff check .
All checks passed!

mypy app scripts tests
Success: no issues found in 121 source files

python scripts/check_boundaries.py
Boundary check passed (/app/app/modules).

pytest -v
103 passed, 1 warning in 42.38s

pip-audit -r requirements.lock
No known vulnerabilities found
```

### OpenAPI Export
```
docker compose cp api:/app/openapi.json docs/openapi.json
 novabank-api Copied novabank-api:/app/openapi.json to docs/openapi.json
# Line 354: "official_name"
# Line 365: "search_terms"
# Line 1568: "helper_text"
# Line 1588: "sort_order"
# Line 2853: "title": "Ember Bank API"
```

### Flutter Analyze & Tests
```
flutter analyze
No issues found! (ran in 21.7s)

flutter test
00:08 +5: All tests passed!
```

### `reference/` Integrity Check
```
git status -s reference
(empty output — reference/ is untouched)
```

## 5. Test Results

| Suite | Result |
| --- | --- |
| Backend `pytest -v` | `103 passed, 1 warning in 42.38s` (includes all 5 new `test_TRF_13_*` / `test_AIR_01_*` tests) |
| Backend `ruff check .` | `All checks passed!` |
| Backend `mypy app scripts tests` | `Success: no issues found in 121 source files` |
| Backend `check_boundaries.py` | `Boundary check passed (/app/app/modules)` |
| Backend `pip-audit -r requirements.lock` | `No known vulnerabilities found` |
| Flutter `flutter analyze` | `No issues found!` |
| Flutter `flutter test` | `5/5 passed` (`money_formatter_test.dart`, `widget_test.dart`, `choose_bank_and_airtime_test.dart`) |

New `TRF-13` and `AIR-01` tests passed:
- `test_TRF_13_all_six_mock_accounts_found_with_own_bank`
- `test_TRF_13_each_mock_account_not_found_with_wrong_bank`
- `test_TRF_13_unknown_ten_digit_number_not_found_with_any_bank`
- `test_TRF_13_banks_list_alphabetical_all_23_and_search`
- `test_AIR_01_networks_exact_order_and_helper_text`
- `TRF-13: ChooseBankScreen shows honesty line, 23 banks text-only, and searches properly`
- `AIR-01: AirtimeScreen renders MTN, Telecel, AT in order with helper text and no logos`

## 6. Untouched `nova` Technical Identifiers (Awaiting Owner Decision)

Per `NB-UI-1.0` §9 and Part A item 6, only user-visible strings were renamed. The following technical identifiers still say `nova` and were left untouched:

- **Docker containers / DB / roles:** `novabank-api`, `novabank-worker`, `novabank-simulator`, `novabank-db`, database `novabank`, roles `novabank_app` and `novabank_owner`, dev passwords in `backend/app/core/config.py`, `backend/alembic/env.py`, `backend/scripts/backup_restore_test.sh`.
- **Backend package & telemetry:** `backend/pyproject.toml` (`name = "nova-bank-backend"`), `ERROR_TYPE_BASE = "https://novabank.demo/errors/"` (`backend/app/core/errors.py`), Prometheus metrics `novabank_http_requests_total` and `novabank_http_request_duration_seconds` (`backend/app/core/metrics.py`), logger names `novabank.*`, demo email domain `@novabank.demo` (`backend/app/modules/customers/service.py`, `backend/scripts/seed.py`, `backend/loadtests/prepare_loadtest.py`).
- **Historical migration description:** `backend/alembic/versions/20261214_0001_initial_schema.py` (never edited because it is already applied).
- **Flutter package & Android ID:** `app/pubspec.yaml` (`name: nova_bank`, description), `app/android/app/build.gradle.kts` (`namespace` and `applicationId = "edu.gctu.group8.nova_bank"`), `app/android/app/src/main/kotlin/edu/gctu/group8/nova_bank/MainActivity.kt`, `app/web/index.html` and `app/web/manifest.json` (`nova_bank`), `app/lib/core/storage/token_storage.dart` key prefixes (`nova_*`).
- **Internal Dart identifiers & logo asset:** `NovaColors`, `NovaBankApp`, `NovaTheme`, `nova_theme.dart`, and `app/assets/images/nova-bank-logo.png` (flagged in `UI-04`).
- **Internal test/seed strings:** `backend/app/core/metrics.py` help string `"Total HTTP requests handled by Nova Bank API."`, `backend/app/modules/providers/client.py` docstring, `backend/tests/__init__.py` docstring, `backend/loadtests/locustfile.py` docstring, `app/README.md`.

## 7. Open Items (`NB-UI-1.0` §10)

- **`UI-01`:** Is the third airtime network label `"AT"` with helper `"Formerly AirtelTigo"` right, or should it read `"AirtelTigo"`?
- **`UI-02`:** Does the lecturer accept real bank and network names as text labels with mock accounts?
- **`UI-03` (§2.5 proposal):** Making transfers to `Efua Quansah` end Pending and `Yaw Owusu` end Failed in auto mode was **NOT implemented**, because it is not approved in writing.
- **`UI-04`:** The logo asset (`app/assets/images/nova-bank-logo.png`) still says `Nova Bank`. A re-lettered `Ember Bank` logo is needed.
- **`UI-05`:** Re-check the 23-bank list against the Bank of Ghana register before final submission.

## 8. What Is Missing / Deferred to Part B

- All Part B items (`VIS-01`–`VIS-08`, `UX-01`, `UX-02`, `UX-13`): multi-orb backdrop, 5-layer + noise `Glass` widget (levels 1/2/3), floating glass level 2 dock capsule using `phosphor_flutter`, `Reduce transparency` and `Reduce motion` solid/still fallbacks, before/after contrast measurements in `docs/evidence/`, before/after screenshots in `docs/screenshots/`, and profile frame time measurements.
- **Device APK rebuild:** The connected Android phone (`NIC LX1`) still has the previous APK installed; wait until after Part A approval (or Part B completion) before rebuilding/installing the new APK.
- `docs/SPEC.md` (v1.1) is not yet checked into `docs/` (only the pasted `NB-UI-1.0` specification was provided in chat).

## 9. Known Risks

- **GitHub Actions CI billing lock:** Prior runs failed before starting due to an account billing lock; all checks above were verified locally inside Docker and on Windows Flutter SDK.
- **Rate limit in `test_TRF_13_unknown_ten_digit_number_not_found_with_any_bank`:** Tests 5 representative banks per single user to stay under the `20/min` `recipient_lookup` rate limit.
- **Old bank names in `docs/DECISIONS.md` / prior phase review files:** Historical review files (`phase-0` through `phase-6`) document earlier builds as written and were not retroactively altered.
- **Unverified visual/accessibility metrics:** Contrast ratios, tap target audits, and frame times are scheduled for Part B and are not claimed here.
