# EGO Backend — MVP Readiness Checklist (Task 13, Step 16)

Checked against the actual state of the code and a live-run instance as of
this audit (Task 13). `[x]` = verified true this session. `[ ]` = not yet
true, with a note on why and what's needed. This checklist is a snapshot,
not a guarantee - re-run the relevant audit section
(`docs/mvp-backend-audit.md`) after any further change before trusting it
again.

---

## Backend

- [x] Layered architecture (Route → Schema → Service → Repository →
      SQLAlchemy → Supabase) holds with no violations found
      (`docs/mvp-backend-audit.md` §1).
- [x] No route bypasses its service layer; no service bypasses its
      repository layer; no repository contains business logic beyond
      simple existence lookups.
- [x] Firebase Admin SDK logic exists in exactly one place
      (`app/core/firebase.py` + `app/auth/dependencies.py`), not
      duplicated anywhere.
- [x] No unnecessary raw SQL - the only `text()` use is the health check's
      trivial `SELECT 1`.
- [x] Full automated test suite passes: **157 passed, 0 failed, 0
      skipped** (with `TEST_DATABASE_URL` set to a disposable local
      Postgres container) - see `docs/mvp-backend-audit.md` and the final
      report for this task.
- [x] `/docs` (Swagger UI) and `/openapi.json` both serve correctly and
      accurately reflect every implemented endpoint, including auth
      requirements and error shapes (`docs/mvp-backend-audit.md` §11).
- [ ] **Every authenticated endpoint currently returns `501`** for a real
      Firebase user - `users` has no `firebase_uid` column, so
      `get_current_user` cannot map a verified Firebase identity to an EGO
      `User` row. This is the single highest-priority backend blocker to
      real-user readiness. **Required**: a product/schema decision to add
      a `firebase_uid` (or equivalent) column to `users`, then a reviewed
      migration (see `docs/database-operations.md` §3's note on
      non-empty-table migrations) and uncommenting the already-written
      replacement code in `app/auth/dependencies.py`. See
      `docs/mvp-backend-audit.md` §12 and `docs/mvp-user-flow.md`.

## Security

- [x] IDOR audit: no endpoint accepts a client-supplied
      `user_id`/`worker_id`/`business_id`/`application_id`/`job_id` as an
      authorization input - every ownership check re-derives identity
      server-side (`docs/mvp-backend-audit.md` §2).
- [x] One real authorization bug found **and fixed**: `PATCH
      /jobs/{job_id}` with an empty body bypassed the ownership check.
      Regression test added and passing.
- [x] No client-supplied `role` claim is ever trusted for authorization -
      Worker/Business access is gated on profile *existence*, checked
      server-side.
- [x] Request bodies use `extra="forbid"` everywhere - a client cannot
      smuggle an unexpected field (e.g. `status`, `worker_id`) into a
      write request.
- [x] No endpoint returns a raw SQLAlchemy/Postgres/Firebase exception
      message, stack trace, or credential to a client - verified live via
      the `/health/db` failure path and the `BusinessRuleViolationError`
      message-sanitization design (unchanged from Task 9, reconfirmed).
- [x] Sensitive field (`Worker.bank_details`) is accepted on write but
      correctly excluded from every response schema in actual use
      (`WorkerResponse`, not `WorkerWithBankDetails`) - verified by
      reading every route's `response_model=`.
- [x] No secret is present in `.env.example` (re-verified this session);
      the real `.env` is gitignored.
- [x] `.env.example` now explicitly warns that `DEBUG=true` must never be
      used outside local development (Starlette's debug mode bypasses this
      app's exception handlers and leaks tracebacks - the highest-severity
      single misconfiguration possible here).
- [x] No log line anywhere in the codebase logs a Firebase token,
      `Authorization` header, password, private key, DB credential, or
      bank detail - verified by reading every `logger.*` call site,
      including the new request-logging middleware added this session.
- [ ] **This project has no git repository yet**, so ".env is gitignored"
      is currently untested against a real commit. **Required before the
      first-ever `git init` + commit**: re-run a manual secret scan (`git
      status` after `git add -A`, eyeball every new file) - flagged as a
      pre-launch gate, not assumed safe by default.
- [ ] No rate limiting exists on any endpoint (e.g. login/auth-adjacent
      routes, `POST /jobs/{id}/applications`). Out of scope for Task 13
      (not listed in its 16 steps) but worth flagging before real public
      traffic - not assessed further here.

## Database

- [x] Every FK the ER diagram implies exists in the live Supabase schema;
      no missing or dangling FK found (`docs/mvp-backend-audit.md` §3).
- [x] Every diagram-required field is `NOT NULL`; every optional field is
      nullable, matching cardinality.
- [x] Adequate indexing for every query pattern the app currently issues
      (all FK columns used in filters/joins are indexed).
- [x] Every service method that writes uses a single commit/rollback
      transaction boundary; no partial-write risk found.
- [ ] **`job_matches(job_id, worker_id)` has no UNIQUE constraint** -
      duplicate-application prevention is service-layer-only, with a real
      race condition under concurrent requests. **Required constraint**:
      `UNIQUE (job_id, worker_id)` on `job_matches` - not applied, pending
      explicit sign-off (`docs/mvp-backend-audit.md` §3,
      `docs/application-api.md`).
- [ ] **`kyc(user_id)` has no UNIQUE constraint**, despite modeling a 1:1
      relationship. Currently dormant (no KYC endpoint implemented yet) -
      flagged for whichever future task adds one.
- [ ] **`ratings(job_id, from_user_id, to_user_id)` has no UNIQUE
      constraint**. Currently dormant (no ratings endpoint implemented
      yet) - flagged for whichever future task adds one.
- [ ] FK cascade behavior (`ON DELETE ...`) is unconfigured everywhere
      (defaults to `NO ACTION`). Not currently exploitable (nothing
      physically deletes a parent row), but needs a deliberate decision
      before any future "delete my account" feature.
- [ ] Supabase backup/PITR retention window was never explicitly confirmed
      for this project's actual plan tier (`docs/database-operations.md`
      §1) - needed before "we have backups" can be stated with confidence.

## API

- [x] Consistent status-code mapping across every endpoint: `200`/`201`
      success, `401` auth, `403` authorization, `404` not found, `409`
      conflict/invalid transition, `422` validation/business-rule, `500`
      unhandled (never leaks internals) - verified live
      (`docs/mvp-backend-audit.md` §4).
- [x] Consistent error body shape (`{"detail": ...}`) across every error
      type.
- [x] Consistent ID type (UUID), money type (`Decimal`), timestamp type
      (ISO 8601 `datetime`/`date`), and explicit null-handling across every
      schema.
- [x] One real response-consistency bug found **and fixed**:
      `ResourceNotFoundError` leaked Python `repr()` syntax
      (`UUID('...')`) in 404 messages - now a plain string.
- [x] One real response-consistency bug found **and fixed**:
      `Worker.rating`/`HiringParty.rating` showed `"0"` immediately after
      creation but `"0.00"` on every subsequent read of the same
      unmodified row - Python-side ORM default now matches the DB's
      round-trip formatting.
- [x] Simple `limit`/`offset` pagination (bounded, `le=100`) implemented
      and consistent across all three list endpoints that can grow
      unbounded (`GET /jobs`, `GET /jobs/{id}/applications`, `GET
      /applications/me`).
- [x] CORS correctly configured - never defaults to a wildcard origin,
      rejects disallowed origins with a clean `400`, verified live via
      preflight requests both ways.
- [x] `/docs`/`/openapi.json` accurately reflect the real API surface.
- [ ] List endpoints return a bare array with no total-count/`has_more`
      metadata - a deliberate simple-MVP choice (documented, not a bug),
      but would need revisiting if a future UI needs an exact page count.

## Operations

- [x] `GET /health` and `GET /health/db` both verified live, both return
      correctly-shaped success/failure bodies with no internal detail
      leaked on failure.
- [x] Per-request operational logging added this session
      (`app/core/request_logging.py`) - method/path/status/duration on
      every request, correct severity mapping (`INFO`/`WARNING`/`ERROR` by
      status code), verified to never log headers or bodies.
- [x] Alembic migration workflow (upgrade/downgrade/autogenerate)
      exercised and documented (`docs/database-operations.md` §2) -
      including a real caveat discovered this session (never mix
      Alembic-managed and ORM-`create_all`-managed schema changes against
      the same database).
- [x] Postman collection updated to cover the complete implemented MVP
      flow (Health → Auth → Users → Workers → Businesses → Jobs →
      Applications), including a "how to get a token" explainer since this
      API has no Postman-native login flow. Optional dev/test environment
      files added, no secrets in either.
- [ ] **No git repository exists yet** for this project. Every
      "roll back a bad deploy" recovery step is currently non-actionable
      without one. **Required before real deployment**: `git init`,
      confirm `.gitignore` behaves as intended (Security section above),
      first commit, remote setup.
- [ ] **No CI/CD pipeline, hosting platform, or `Dockerfile` exists yet.**
      The production-migration process (`docs/database-operations.md` §3)
      and deployment-failure recovery process (§4) are documented as
      manual procedures because there's no automated pipeline to
      automate them into yet.
- [ ] Supabase backup/restore was **not** drilled end-to-end (deliberately,
      per this task's instruction not to run destructive tests against
      production) - the plan is documented but unverified in practice.

---

## Overall MVP readiness verdict

**Not yet ready for real end users**, for exactly one reason that
dominates every other finding in this document: **no authenticated
endpoint can currently be used by a real Firebase-authenticated user**
(the `firebase_uid` schema gap). Every other finding in this audit is a
genuine improvement (three real bugs fixed, one new safety feature added,
several gaps documented) but secondary to this one blocker - fixing it is
necessarily the very next piece of work, ahead of any further hardening.

Once that schema decision is made and implemented, the backend is
otherwise in materially better shape than it was at the start of this
task: three real, verified bugs fixed (an authorization bypass, an
internal-representation leak, a response-formatting inconsistency), one
new operational capability added (request logging) with none of the
"never log this" list violated, and every remaining known gap - three
missing UNIQUE constraints, no cascade policy, no git repository, no CI/CD -
is explicitly documented with what's needed to close it, rather than left
implicit or silently worked around.
