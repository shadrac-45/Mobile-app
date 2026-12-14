# AGENTS.md — Standing Engineering Rules for Nova Bank

These standing rules govern all work on **Nova Bank** (Group 8, GCTU HCI mobile banking product). They incorporate Sections 2, 7, 8, and 9 of the project specification plus phase-gating discipline.

---

## 1. Order of Authority (Section 2)

When sources disagree, follow this strict precedence and record every conflict and resolution in `docs/DECISIONS.md`:

1. **Security and money-safety rules** in the build specification (and this file)
2. **Group 8's proposal** in `reference/` (scope and journeys)
3. **The prototype source code and screenshots** in `reference/` (look, wording, behaviour)
4. **The two reference documents** (`nova-bank-ui-recreation-prompt.md` and `nova-bank-refinement-completion-report.md`)
5. **Engineering judgement**

If the proposal asks for something not covered here or contradicts these rules, **stop and ask**.

**Brand boundary:** Nova Bank is fictional. Fidelity Bank Ghana is only a domain reference for typical Ghanaian retail banking tasks. Never use its name, logo, colours, wording, or screen designs.

---

## 2. Transaction & Money-Safety Rules (Section 7)

1. **Integer minor units only:** Store and calculate all money in integer **pesewas** (`1 GH₵ = 100 pesewas`). Never use floating-point arithmetic for balances, fees, totals, or ledger entries.
2. **Double-entry immutable ledger:** Every money movement writes balanced debit and credit entries (including fees) in a single atomic database transaction. Ledger entries are **never edited or deleted**; reversals are new balancing entries. Only the `ledger` backend module writes money movements.
3. **Concurrency lock:** Lock the customer account row (`SELECT ... FOR UPDATE`) before checking available funds, placing holds, or posting debits so concurrent requests cannot double-spend.
4. **Server-calculated fees and totals:** The server computes fees and totals. It never trusts amounts or fees calculated by the client app.
5. **Quote -> Review -> PIN Confirm flow:**
   - Create a server-side quote.
   - User reviews the quote (fees never hidden).
   - User confirms with their 4-digit PIN; the confirmation request carries a client-generated `Idempotency-Key` created before sending.
6. **Idempotency:** Repeating a confirmation request with the same `Idempotency-Key` returns the original result and never moves money twice.
7. **Explicit statuses and money-state clarity:**
   - Statuses: `PENDING`, `SUCCESSFUL`, `FAILED`.
   - Every result explicitly reports whether money was deducted (`money_deducted`) and reversal state (`NONE`, `IN_PROGRESS`, `COMPLETED`).
8. **Pending holds:** A `PENDING` transaction places an active hold for the full total so `available_balance = posted_balance - active_holds` drops immediately until settled or released.
9. **Weak connection / network drop handling:**
   - If the connection drops **after** the PIN is sent, the app shows **Pending** (never Failed or Successful) and queries the server by the same `Idempotency-Key` / reference. Only if the server explicitly confirms it never received the request may the app show "no money has been deducted".
   - If the connection is down **before** sending, show clearly that nothing was sent and no money left the account.
10. **Failed, deducted reversal:** Posts the debit, enqueues a reversal job, and the background worker posts the reversal entries. **Never show a "Try again" button** in the `FAILED (deducted)` state.
11. **Consistent terminology:**
    - **Transfer** — sending money to a person
    - **Payment** — paying bills and services
    - **Purchase** — buying airtime
12. **Timestamps:** Store all timestamps in UTC.

---

## 3. Authentication, Authorization & Security Rules (Section 8)

1. **Registration:** Collect only name, mobile number, region, consent, and a 4-digit PIN entered twice (data minimisation in the spirit of Ghana's Data Protection Act, 2012, Act 843). Never collect national ID numbers. Use fictional demo data only.
2. **PIN security:** Hash PINs with **Argon2id**. Never log, cache in plain storage, or return PINs in API responses.
3. **Compensating controls for 4-digit PIN:**
   - Bind sessions to a registered device (`devices` table).
   - Require a simulated one-time code (OTP) on new devices and for PIN reset.
   - Expose simulated OTPs **only** via a development-only inbox endpoint/UI when the dev flag is enabled.
   - Enforce rate limiting on auth/OTP/PIN endpoints.
   - Lock sign-in after **3 consecutive wrong PIN attempts** (requiring PIN reset or lockout clearance).
4. **Tokens & sessions:**
   - Short-lived access tokens + rotating refresh tokens (single-use rotation with reuse detection).
   - Server-side revocation on sign out, PIN change, and PIN reset.
   - Store tokens in `flutter_secure_storage` only; never cache balances or PINs in plain storage.
   - Biometrics (`local_auth`) unlock the stored token on device; **every money movement still requires the 4-digit PIN verified by the server**.
   - Session inactivity timeout with a warning dialog and an explicit action to stay signed in.
5. **Sensitive data masking:**
   - Mask account numbers by default (`•••• 4756`).
   - Revealing a full account number requires a separate authorised API request, is audit-logged, and auto re-masks after **8 seconds**.
   - Hide the balance automatically when the app enters the background / app switcher.
6. **Strict object-level authorization (IDOR prevention):**
   - Users can read and mutate **only** their own accounts, transactions, alerts, recipients, and dispute reports.
   - Maintain automated negative tests proving cross-user access attempts always fail (`403`/`404`).
7. **Secrets & validation:**
   - Validate all inputs server-side (Pydantic) with strict schemas.
   - Keep secrets in environment variables; never commit `.env` files.
   - Never claim the system is "secure" or "compliant"; report only what was implemented and what was verified by tests.

---

## 4. User Interface & Accessibility Rules (Section 9)

1. **Reproduce the prototype — do not redesign it:**
   - Derive Flutter theme tokens directly from the prototype's CSS (`styles.css`): orange (`#C2410C` light / `#FB923C` dark) and white, warm stone neutrals, light and dark themes, supplied Nova Bank logo with 1s slide-in animation.
   - Bundle `IBM Plex Sans` (400, 500, 600) with tabular numerals (`FontFeature.tabularFigures()`).
   - Preserve the prototype's screen copy and tone.
2. **Selective glassmorphism only:**
   - Apply glass blur/translucent styling **only** to: the balance hero card (and PIN paying summary box), quick-action tiles, alert panel, info panels, dialogs, and bottom sheets.
   - Keep forms, lists, receipts, inputs, keypads, and primary buttons solid for legibility.
3. **Accessibility (WCAG 2.2 AA baseline):**
   - Status is **always** icon + word + colour together (never colour alone).
   - Touch targets at least **44 logical pixels** (primary buttons 48px).
   - Text contrast at least **4.5:1**.
   - Support 3 text sizes (`100%`, `115%`, `130%`), **Reduce Transparency** (replaces glass with solid surfaces and hides ambient blobs), **Reduce Motion** (disables logo slide-in and transitions), and semantic labels for screen readers.
4. **Resilient UI states:** Every screen that loads server data must implement **loading**, **empty**, **error**, and **offline** states in the same visual design system.

---

## 5. Engineering & Verification Discipline

- Work in phases (`Phase 0` through `Phase 7`) and **stop after each phase for approval**.
- Never claim something works without running it and pasting real output into `docs/reviews/phase-N.md`.
- Never fake server-owned data or rules with hardcoded client values.
- Never delete or weaken a test to make it pass.
- Leave no placeholders or TODOs presented as finished work.
- Architecture boundaries: backend routers handle HTTP only, services hold business rules, repositories handle DB access; Flutter widgets hold no business rules.
