# Phase 0 Review — Backend-Only Plan, Data Model, API Contract Draft & Questions

## 1. What Was Built / Produced
No new application code was written in Phase 0. The following backend-only planning and specification deliverables were produced and updated:

- `AGENTS.md` — Updated standing rules codifying Sections 2, 5, 6, 7, and 13 of the backend build prompt.
- `docs/IMPLEMENTATION_PLAN.md` — Complete 13-module modular monolith architecture, import-boundary plan, 4-service Docker Compose topology (`db`, `api`, `worker`, `simulator`), paused `app/` boundary (`DEC-002`), registration OTP safeguards (`DEC-005`), and Phase 0–6 roadmap.
- `docs/DATA_MODEL.md` — Full PostgreSQL schema draft across all 13 modules (including `pending_registrations`, `users.consent_accepted_at`, `otp_challenges.max_attempts`, `ledger_journals.idempotency_ref`), PostgreSQL triggers for append-only `ledger_entries`/`audit_log` and `DEFERRABLE INITIALLY DEFERRED` zero-sum journal checks, deterministic row locking, ER diagram, and canonical state machines.
- `docs/API_CONTRACT_DRAFT.md` — Full `/v1` OpenAPI-ready API contract draft covering RFC 9457 Problem Details, stable error codes, cursor pagination, customer auth (with anti-enumeration, retry-safe registration OTP safeguards), accounts/recipients/payments/history/safety, back-office RBAC & maker-checker & reconciliation, HMAC-signed provider webhooks with replay protection, operations (`/health`, `/ready`, `/metrics`), and dev-only endpoints.
- `docs/DECISIONS.md` — Recorded conflict and decision register (`DEC-001` through `DEC-006`), including leaving `app/` untouched/paused (`DEC-002`), the 6 registration OTP conditions + future Flutter OTP screen note (`DEC-005`), and the missing reference docs/proposal open risk (`DEC-006`).

## 2. Commands Run & Real Output

### Git Remote, Tagging `9e2f62a` as `fullapp-phase1`, and Pushing Existing Commits
```powershell
git remote add origin https://github.com/shadrac-45/Mobile-app.git
git tag fullapp-phase1 9e2f62a
git push -u origin main
git push origin fullapp-phase1
git remote -v
git tag -l
git ls-remote origin
```
Output:
```text
To https://github.com/shadrac-45/Mobile-app.git
 * [new branch]      main -> main
branch 'main' set up to track 'origin/main'.
To https://github.com/shadrac-45/Mobile-app.git
 * [new tag]         fullapp-phase1 -> fullapp-phase1
---REMOTE---
origin	https://github.com/shadrac-45/Mobile-app.git (fetch)
origin	https://github.com/shadrac-45/Mobile-app.git (push)
---TAG---
fullapp-phase1
---LS-REMOTE---
17db7d78c00f741bff4eb0307a88eadb415fc551	HEAD
17db7d78c00f741bff4eb0307a88eadb415fc551	refs/heads/main
9e2f62abdd326729c3d4ed31a8f79a5370e047cb	refs/tags/fullapp-phase1
```

### Reference Directory Inspection
```powershell
Get-ChildItem -Recurse -Force "reference" | Select-Object FullName, Length, Mode | Format-Table -AutoSize
```
Output:
```text
FullName                                                              Length Mode
--------                                                              ------ ----
C:\Users\HP\Desktop\HCI\reference\prototype                                  d-----
C:\Users\HP\Desktop\HCI\reference\prototype\assets                           d-----
C:\Users\HP\Desktop\HCI\reference\prototype\app.js                    201179 -a----
C:\Users\HP\Desktop\HCI\reference\prototype\index.html                9647   -a----
C:\Users\HP\Desktop\HCI\reference\prototype\manifest.webmanifest      699    -a----
C:\Users\HP\Desktop\HCI\reference\prototype\styles.css                48325  -a----
C:\Users\HP\Desktop\HCI\reference\prototype\sw.js                     1208   -a----
C:\Users\HP\Desktop\HCI\reference\prototype\tests.js                  5556   -a----
C:\Users\HP\Desktop\HCI\reference\prototype\assets\icon-192.png       13725  -a----
C:\Users\HP\Desktop\HCI\reference\prototype\assets\icon-512.png       50579  -a----
C:\Users\HP\Desktop\HCI\reference\prototype\assets\nova-bank-logo.png 112186 -a----
```

## 3. Test Results
No application code was modified in Phase 0.

## 4. What Is Missing
- Phase 1–6 backend implementation (`13` modules, PostgreSQL triggers, transactional outbox, standalone `simulator` container, Hypothesis property tests, Locust load tests, `openapi.json`, `docs/THREAT_MODEL.md`, `docs/RUNBOOK.md`, `docs/ARCHITECTURE.md` final sync).
- Reference documents (`nova-bank-ui-recreation-prompt.md`, `nova-bank-refinement-completion-report.md`, and `proposal.pdf`/`.pptx`) were **not found** inside `C:\Users\HP\Desktop\HCI\reference\` during inspection.

## 5. Known Risks
1. **Missing `reference/` documents & proposal (`Authority #2` & `#4`) — OPEN RISK:** `Get-ChildItem -Recurse -Force "reference"` shows only `reference/prototype/`. Neither `proposal.pdf`/`.pptx` nor `nova-bank-ui-recreation-prompt.md` / `nova-bank-refinement-completion-report.md` were found on disk. Proceeding assumes no contradictions beyond `reference/prototype/` and the backend build prompt until those files are placed in `reference/` and reviewed.
2. **Paused `app/` folder in repo:** `app/` from `fullapp-phase1` remains in the repository untouched and paused (`DEC-002`) and must stay excluded from backend CI and Phase 1–6 backend changes.
3. **Database trigger & SQLAlchemy test isolation:** Because `ledger_entries` and `audit_log` are append-only via DB triggers, `reset_demo.py` and test cleanup will use `TRUNCATE TABLE ... CASCADE` rather than `DELETE` statements.
4. **Load test target (50 users, p95 < 300ms reads / < 800ms confirm):** Argon2id PIN verification on `confirm` is intentionally CPU-bound; we will benchmark Argon2id cost parameters against 50 concurrent users in Phase 6 while keeping OWASP-aligned parameters.
