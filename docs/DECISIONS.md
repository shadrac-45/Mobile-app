# Architecture & Scope Decisions Log (`docs/DECISIONS.md`)

All conflicts between sources are resolved according to the **Order of Authority** in `AGENTS.md`:
1. Security and money-safety rules in the build specification
2. Group 8's proposal in `reference/` (currently missing — pending user upload)
3. Prototype source code (`index.html`, `styles.css`, `app.js`, `tests.js`)
4. Reference documents (`nova-bank-ui-recreation-prompt.md`, `nova-bank-refinement-completion-report.md` — currently missing)
5. Engineering judgement

---

## DEC-001: Pending Transaction Hold & Seeded Available Balance
- **Status:** Accepted (Authority #1 supersedes Prototype)
- **Conflict:**
  - Prototype (`app.js:3444`, `3697`) does **not** reduce `balance` when a transaction is `Pending`; it only deducts when the user taps "Refresh status" a second time.
  - Build spec Section 7.5 (Authority #1) requires: *"A pending transaction places a hold, so Available Balance drops by the total until it is settled or released."*
- **Decision:**
  - Every `PENDING` transaction immediately creates an active row in `holds` for `total_pesewas`, reducing `available_balance = posted_balance - sum(active holds)`.
  - On settlement (`SUCCESSFUL`), the hold is marked `CAPTURED`/`RELEASED` and the double-entry debit + fee entries post in the same DB transaction (keeping `available_balance` unchanged while reducing `posted_balance`).
  - On failure without debit (`FAILED`, `money_deducted=false`), the hold is marked `RELEASED` and `available_balance` restores immediately.
  - For demo customer Alex Mensah, to satisfy both Section 6/7 (ledger-derived balance + active hold for seeded `NB-TXN-88241` Volta Power Co. of GH₵ 152.00) and Section 10 (starting Available Balance displayed as `GH₵ 4,827.50`), Alex's seeded ledger posted balance will be `497_950` pesewas (`GH₵ 4,979.50`) with an active hold of `15_200` pesewas (`GH₵ 152.00`), yielding **Available Balance = `482_750` pesewas (`GH₵ 4,827.50`)**.

---

## DEC-002: Out-of-Scope Prototype Features (Loans, Virtual Card, Mobile Money, QR, Savings Vault)
- **Status:** Accepted (Strictly enforcing Prompt Section 3 on full rewrite)
- **Conflict:**
  - Build spec Section 3 explicitly marks as **Out of scope**: *loans, cards, investments, QR payments, mobile money wallets, chatbot, spending analytics, SMS fallback. Do not add features or screens.*
  - However, the prototype in `reference/prototype/` (`app.js` / `styles.css`) includes five interactive additions beyond Section 3:
    1. **Nova Flex Loan** (`app.js:945-1025`, `2079-2083`) — loan calculator & instant credit sheet on Home.
    2. **Nova Virtual Card** (`app.js:854-943`, `2060-2073`, `4252-4255`) — card strip on Home, row in Profile, freeze/limit/toggle sheet.
    3. **Mobile Money Wallets** (`app.js:59`, `144-161`, `2347`, `2514-2517`) — "To MoMo" button on Transfers and "Mobile Money" tab in Send Money.
    4. **QR Payment Request** (`app.js:2208-2274`) — "Request money" tab with stylized QR code on Receive Money.
    5. **Nova Savings Vault & Auto-Save Round-Ups** (`app.js:12-16`, `1027-1117`, `1958-1965`, `2084-2093`, `4370-4375`) — account switcher on Hero Card (`Everyday` / `Savings · 14.5%`), savings offers, and round-up setting.
- **Decision:**
  - Strictly honour Section 3 ("Out of scope") and **omit** Loans, Virtual Card management, Mobile Money wallets, QR Request Money, and Savings Vault / Auto-Save Round-Ups, keeping the rewrite focused on the Everyday Account, bank transfers, bill payments, airtime, receive-money account details, history, alerts, and disputes.
  - Keep the seeded historical unfamiliar debit (`QuickMart Online`, GH₵ 320.00, `Online payment`) required by Journey 4.

---

## DEC-003: Prototype Additions with Ambiguous Scope (Data Bundles, History Summary Bar, `.txt` Statement Download)
- **Status:** Accepted (Following Section 3 strictly; opt-in available before Phase 6)
- **Conflict:**
  - Prompt Section 3 lists `Airtime` and excludes `spending analytics`.
  - Prototype (`app.js:3073-3249`) labels the tile `Airtime & Data` and includes a segmented `Data Bundles` tab (`1.5 GB`, `3.5 GB`, `6 GB`, `15 GB`).
  - Prototype History (`app.js:3727-3736`, `3809-3856`) includes a two-box `Money in` / `Money out` total strip and a `Download account statement (.txt)` button.
- **Decision:**
  - Keep Airtime focused on Airtime purchases (`Purchase` terminology) and History focused on search, filters, grouped list, detail, and receipts (no spending analytics).

---

## DEC-004: Multi-User Sign-In & OTP Development Inbox
- **Status:** Accepted (Authority #1 supersedes Prototype)
- **Conflict:**
  - Prototype Sign-in (`app.js:1533-1586`) assumes a single hardcoded user (PIN-only) and shows recovery code `482913` directly in the UI hint (`app.js:1846`).
  - Build spec Section 8 & 10 require multi-user isolation (Alex Mensah + newly registered users), device binding, OTP on new devices and PIN reset, and simulated OTPs shown **only** in a development inbox.
- **Decision:**
  - On a **new/unbound device** (or after tapping "Use another account"), Sign-in accepts `mobile_number` + `4-digit PIN`, then triggers an OTP challenge if the device is not yet trusted for that user.
  - On a **bound device**, Sign-in displays `"Welcome back, <FirstName>"` with the exact prototype 4-digit PIN pad + biometric unlock (`local_auth`) + a subtle `"Switch account"` action.
  - OTPs are generated server-side using a CSPRNG (`secrets`), stored hashed in `otp_challenges` with expiry and attempt limits, and returned via a dev-only endpoint (`GET /v1/dev/otp-inbox`, active only when `DEV_TOOLS_ENABLED=true`) — never hardcoded in client UI text.

---

## DEC-005: Reference Folder & Repository Layout
- **Status:** Accepted
- **Decision:**
  - Moved the original coded prototype into read-only `reference/prototype/` so the root matches the specified layout: `app/`, `backend/`, `docs/`, `reference/`, `docker-compose.yml`, `README.md`, `AGENTS.md`.
  - Initialized a local Git repository (`git init`) with `.gitignore` excluding `.env`, build artifacts, and virtual environments. Pushing awaits a remote repository URL.
