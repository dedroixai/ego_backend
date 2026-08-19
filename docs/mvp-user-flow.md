# EGO Backend — End-to-End MVP User Flow (Task 13, Step 2)

Documents the full worker+business journey the task asks for: new user →
Firebase auth → Worker profile → browse jobs → job details → apply → view
own application → Business auth → Business profile → create job → view
job → view applications → accept/reject → Worker sees updated status.

## Why this is verified via dependency override, not a literal `curl` walkthrough

`docs/mvp-backend-audit.md` section 12 documents the one architecture
blocker that governs how this had to be verified: `users` has no
`firebase_uid` column, so `get_current_user` currently raises `501` for
every request past Firebase token verification, for *any* real Firebase
token, valid or not. This is a database-schema gap this task is not
authorized to fix silently (STOP-and-report, not silently change the
schema).

Firebase token verification **itself** (`get_current_firebase_user`,
independent of that gap) was verified live against a running instance:

```
$ curl -H "Authorization: Bearer invalid.jwt.token" http://127.0.0.1:8099/api/v1/users/me
{"detail":"Invalid authentication token."}          401

$ curl -H "Authorization: Bearer eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxIn0.abc" http://127.0.0.1:8099/api/v1/users/me
{"detail":"Invalid authentication token."}          401

$ curl http://127.0.0.1:8099/api/v1/users/me
{"detail":"Missing Authorization header."}           401
```

The rest of the journey (everything past "who is this user") was run as a
real, live sequence of HTTP requests against the actual FastAPI app
(`httpx.AsyncClient` + `ASGITransport` - a real ASGI request/response
cycle, not a unit test calling functions directly) and a real disposable
local Postgres database (never Supabase), with only `get_current_user`
replaced by a direct return of a pre-seeded `User` row - the exact same
technique the existing automated test suite
(`backend/tests/test_applications_api.py`, `test_jobs_api.py`) already
uses for every authenticated-route test, because it's the only way to
exercise these routes until the schema gap above is resolved. This is
strictly more rigorous than a plain pytest run: it is one continuous
session (one worker, one business, one job, one application) trading real
HTTP requests in the documented order, asserting the whole way through,
producing the transcript below.

## Verified transcript (real HTTP calls, real Postgres, real app instance)

```
=== Worker: POST /api/v1/workers/me (create profile) ===
201 {"user_id": "...", "name": "Jane Doe", "skills": ["plumbing"],
     "rating": "0.00", "service_locations": ["Mumbai"], "verified_badge": false, ...}

=== Worker: GET /api/v1/workers/me (read own profile) ===
200 {... same profile, rating "0.00" - see note below ...}

=== Business: POST /api/v1/businesses/me (create profile) ===
201 {"user_id": "...", "account_type": "business",
     "business_name": "Acme Plumbing Co", "rating": "0.00", ...}

=== Business: POST /api/v1/jobs (create job, starts as draft) ===
201 {"job_id": "...", "title": "Fix leaking pipe", "status": "draft", ...}

=== Business: PATCH /api/v1/jobs/{id} (publish draft -> open) ===
200 {..., "status": "open"}

=== Public: GET /api/v1/jobs (browse open jobs, no auth) ===
200 ["Fix leaking pipe"]

=== Public: GET /api/v1/jobs/{id} (job detail, no auth) ===
200 {full job body, status "open"}

=== Worker: POST /api/v1/jobs/{id}/applications (apply) ===
201 {"match_id": "...", "status": "pending", "worker_id": "<the worker>", ...}

=== Worker: GET /api/v1/applications/me (view own applications) ===
200 [{"match_id": "...", "status": "pending", ...}]   (length 1)

=== Worker: GET /api/v1/applications/{application_id} (view single application) ===
200 {"status": "pending", ...}

=== Business: GET /api/v1/jobs/{id}/applications (view applicants) ===
200 [{"match_id": "...", "status": "pending", ...}]   (length 1)

=== Business: PATCH /api/v1/applications/{application_id} (accept) ===
200 {"status": "accepted", ...}

=== Worker: GET /api/v1/applications/{application_id} (sees status=accepted) ===
200 {"status": "accepted", ...}

=== FULL JOURNEY COMPLETED SUCCESSFULLY ===
```

Every step's HTTP status code and response body were asserted
programmatically (the script raises on any mismatch) - this is not a
hand-transcribed happy-path narrative, it's the actual output of a script
that would fail loudly if any step misbehaved.

### Finding made and fixed during this run: `rating` formatting inconsistency

The first run of this transcript showed `"rating": "0"` immediately after
`POST /api/v1/workers/me` but `"rating": "0.00"` on the following
`GET /api/v1/workers/me` for the exact same, unmodified row - a real API
response-consistency bug. Root cause: `Worker.rating`/`HiringParty.rating`
(`app/models/worker.py`, `app/models/business.py`) had a Python-side ORM
default of `Decimal("0")`, applied in-memory before the row round-trips
through Postgres; a fresh `SELECT` of the same `Numeric(3, 2)` column
always yields scale-2 (`Decimal("0.00")`). **Fixed** by changing both
defaults to `Decimal("0.00")` so the very first response already matches
every subsequent one - this is a Python-side ORM default, not a schema
change, so no migration was needed. Re-run after the fix (transcript
above) confirms `"0.00"` in both places now.

## Coverage this transcript does NOT include (out of scope, by design)

- **Withdraw an application** (`DELETE /applications/{id}`) - not part of
  the task's specified happy-path journey, but separately covered by
  `test_worker_can_withdraw_application` in
  `backend/tests/test_applications_api.py`.
- **Reject an application** - same idea; covered by
  `test_invalid_review_transition_rejected` and the accept-path test above
  standing in for the twin "reject" case (identical code path, different
  literal string - see `app/services/job_match_service.py`'s
  `_BUSINESS_TRANSITIONS`).
- **Every negative/authorization-failure path** (wrong owner, wrong role,
  double-apply, invalid transition, etc.) - deliberately not re-run here
  since Step 3 (`docs/mvp-backend-audit.md` section 2) and the automated
  suite already cover these exhaustively; this document's job is the
  *happy path*, not the full authorization matrix.
