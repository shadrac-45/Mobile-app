# Phase 0 Review — Backend-Only Plan, Data Model, API Contract Draft & Questions

## 1. What Was Built / Produced
No new application code was written in this Phase 0 pass. The following backend-only planning and specification deliverables were produced:

- `AGENTS.md` — Updated standing rules codifying Sections 2, 5, 6, 7, and 13 of the backend build prompt.
- `docs/IMPLEMENTATION_PLAN.md` — Complete 13-module modular monolith architecture, import-boundary plan, 4-service Docker Compose topology (`db`, `api`, `worker`, `simulator`), and Phase 0–6 roadmap.
- `docs/DATA_MODEL.md` — Full PostgreSQL schema draft (30+ tables across 13 modules), PostgreSQL triggers for append-only `ledger_entries`/`audit_log` and `DEFERRABLE INITIALLY DEFERRED` zero-sum journal checks, deterministic row locking, ER diagram, and canonical state machines.
- `docs/API_CONTRACT_DRAFT.md` — Full `/v1` OpenAPI-ready API contract draft covering RFC 9457 Problem Details, stable error codes, cursor pagination, customer auth/accounts/recipients/payments/history/safety, back-office RBAC & maker-checker & reconciliation, HMAC-signed provider webhooks with replay protection, operations (`/health`, `/ready`, `/metrics`), and dev-only endpoints.
- `docs/DECISIONS.md` — Updated conflict and assumption register (`DEC-001` through `DEC-006`).

## 2. Commands Run & Real Output
Workspace & reference audit carried forward from verified inspection:
- `reference/prototype/` contains the coded HTML/CSS/JS prototype (`index.html`, `styles.css`, `app.js`, `manifest.webmanifest`, `sw.js`, `tests.js`, `assets/nova-bank-logo.png`).
- `reference/proposal.pdf` (or `.pptx`), `reference/nova-bank-ui-recreation-prompt.md`, and `reference/nova-bank-refinement-completion-report.md` are not currently present in the workspace.
- Verified local toolchain: Python `3.14.6` (Docker containers will pin Python `3.12-slim`), Docker `29.10.1`, Docker Compose `v5.8.1`, Git initialized on branch `main` (commit `9e2f62a`, no remote URL configured).

## 3. Test Results
No application code modified in Phase 0; previous Phase 1 prototype/baseline checks are superseded once Phase 1 of the backend-only architecture begins.

## 4. What Is Missing
- Phase 1–6 backend implementation (`13` modules, PostgreSQL triggers, transactional outbox, standalone `simulator` container, Hypothesis property tests, Locust load tests, `openapi.json`, `docs/THREAT_MODEL.md`, `docs/RUNBOOK.md`, `docs/ARCHITECTURE.md` final sync).
- Git remote URL for pushing phase commits.
- Missing `reference/` documents (`proposal.pdf`/`.pptx`, `nova-bank-ui-recreation-prompt.md`, `nova-bank-refinement-completion-report.md`).

## 5. Known Risks
1. **Leftover full-stack scaffold in repo:** Earlier turn created `app/` (Flutter) and a simpler 6-module `backend/` + 3-service `docker-compose.yml`. Needs explicit confirmation to remove `app/` and replace `backend/` with the 13-module backend-only architecture in Phase 1.
2. **Missing proposal (`Authority #2`):** Proceeding without `reference/proposal.pdf` assumes no contradictions beyond `reference/prototype/` and this backend brief.
3. **Database trigger & SQLAlchemy test isolation:** Because `ledger_entries` and `audit_log` are append-only via DB triggers, `reset_demo.py` and test cleanup will use `TRUNCATE TABLE ... CASCADE` (which is unaffected by `BEFORE UPDATE OR DELETE` row triggers) rather than `DELETE` statements.
4. **Load test target (50 users, p95 < 300ms reads / < 800ms confirm):** Argon2id PIN verification on `confirm` is intentionally CPU-bound (~30–60ms per hash); we will benchmark Argon2id cost parameters against 50 concurrent users in Phase 6 while keeping OWASP-aligned parameters.
