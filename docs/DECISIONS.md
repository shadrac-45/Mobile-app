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

## DEC-002: Scope Transition to Backend-Only Specification
- **Status:** Open — Confirm Before Phase 1
- **Context:** An earlier turn scaffolded a Flutter `app/` folder and an initial 6-module `backend/` skeleton from the full-stack prompt. The current brief explicitly specifies **backend only** ("Do not build any mobile or web user interface. Generated API documentation is enough.") with **13 modules**, PostgreSQL triggers, transactional outbox, back office, maker-checker, reconciliation, standalone `simulator` container, Hypothesis, and Locust.
- **Proposed Resolution:** In Phase 1, remove the Flutter `app/` scaffold (keeping `reference/prototype/` untouched as read-only reference) and replace `backend/` with the clean 13-module backend architecture + `simulator/` container.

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

## DEC-005: Registration OTP Ordering
- **Status:** Open — Confirm Assumption
- **Context:** Section 7 states: *"Registration: name, mobile number, region, consent, one-time code, 4-digit PIN."*
- **Proposed Resolution:** Two-step flow (`POST /v1/auth/register` validates inputs, rejects weak PIN, stores pending registration + sends OTP to dev inbox without disclosing whether the phone already exists; `POST /v1/auth/register/verify` verifies OTP, creates user + `Everyday Account` with `GH₵ 1,000.00` via `LedgerService`, binds device, and issues tokens).

## DEC-006: Missing Reference Documents & Git Remote
- **Status:** Open — Confirm Before Phase 1
- **Observation:** `reference/prototype/` is present, while `proposal.pdf`/`.pptx`, `nova-bank-ui-recreation-prompt.md`, and `nova-bank-refinement-completion-report.md` are absent. Local Git repository exists on `main` (1 commit `9e2f62a`), with no remote configured yet.
