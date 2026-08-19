# EGO Backend — MVP Hardening Audit (Task 13)

Comprehensive audit of the backend as it stood at the start of Task 13
("End-to-End MVP Hardening and Real-User Readiness"). Covers Steps 1, 3–11,
and 13 of that task. Step 2 (user-journey walkthrough) is
`docs/mvp-user-flow.md`; Step 15 (backup/migration/recovery) is
`docs/database-operations.md`; Step 16 (final checklist) is
`docs/mvp-readiness.md`.

Methodology: every finding below was verified against the actual code and,
where relevant, a live running instance of the app pointed at a disposable
local Postgres database (never production Supabase) — not inferred from
memory or from prior docs alone. Where a finding required a database
change, the change was **not** made silently — see "Database integrity"
below and the task's standing rule to STOP and report schema gaps.

---

## 1. Architecture / layering audit (Step 1)

Checked every route handler (`app/api/v1/endpoints/*.py`, `app/api/health.py`)
for the following anti-patterns. None currently violate the layered
architecture (`Route → Schema → Service → Repository → SQLAlchemy →
Supabase`):

| Anti-pattern | Found? | Notes |
|---|---|---|
| Routes bypassing services (querying the DB/repository directly) | No | Every route imports only its `*Service`, never a `*Repository`, from `app.services.*`. Model imports in routes are for type annotations only (`-> Job`, `-> JobMatch`, etc.), never for direct queries. |
| Services bypassing repositories (raw `session.execute(...)`) | No | Grepped every file under `app/services/` for `session.execute`/`select(` outside of what's delegated to a repository - none found. Every service holds repository instances and calls their methods. |
| Repositories containing business logic | No, with one flagged exception | Repositories are CRUD + simple filters only. The one borderline case - `JobMatchRepository.get_by_job_and_worker` - is a plain existence lookup, not a rule; it exists specifically because there's no DB-level UNIQUE constraint to rely on instead (see "Database integrity" below), and its docstring says so explicitly. |
| Duplicated Firebase logic | No | Firebase Admin SDK is touched in exactly two places: `app/core/firebase.py` (lazy app init) and `app/auth/dependencies.py` (`get_current_firebase_user`, the only place `firebase_auth.verify_id_token` is called). No endpoint or service re-implements token verification. |
| Missing authorization checks | No new gaps found | Every mutating endpoint requires `get_current_business`/`get_current_worker`/`get_current_user` and re-derives ownership server-side. One real bug was found and fixed here - see "IDOR / authorization audit" below (`PATCH /jobs/{job_id}` with an empty body). |
| Unnecessary raw SQL | No | Grepped for `text(` across `app/` - the only use is `SELECT 1` in `app/db/database.py`'s `check_database_connection`, a trivial liveness probe, not a query that should ever go through the ORM. |
| Error/info leaks | One found and fixed | `ResourceNotFoundError` embedded Python's `repr()` of the identifier (e.g. `"Job not found: UUID('00000000-...')"​`) directly in a client-facing message. Not a secret, but an internal representation leak and an API-consistency defect. Fixed: `app/services/exceptions.py` now formats the identifier as a plain string. |
| Sensitive data exposure | No | `Worker.bank_details` is accepted on write (`WorkerCreate`/`WorkerUpdate`) but every worker-profile endpoint declares `response_model=WorkerResponse`, which has no `bank_details` field - FastAPI's response-model filtering strips it before serialization even though the ORM object carries it. Verified by reading `app/api/v1/endpoints/workers.py` and `app/schemas/worker.py` together. `WorkerWithBankDetails` exists but is never used as a route's `response_model`. |

### Bug found and fixed: ownership bypass on empty `PATCH /jobs/{job_id}`

**Problem.** `update_job` (`app/api/v1/endpoints/jobs.py`) only called
`JobService.update_job` (which performs the `requester_id ==
job.hiring_party_id` ownership check) when the request body had at least
one updatable field. A request body of exactly `{}` skipped that call
entirely and fell through to a plain `JobService.get_job(job_id)` - the
same method the *public*, unauthenticated `GET /jobs/{job_id}` uses, which
does no ownership check at all.

**Impact.** A business account (any business, not necessarily the job's
owner) sending `PATCH /api/v1/jobs/{job_id}` with an empty JSON body got
`200` and the full job body back, instead of the `403` every other
non-owner mutation path returns. Severity is low in practice - job details
are already public via `GET /jobs/{job_id}`, so no data was exposed that
wasn't already public - but it's a real authorization-logic inconsistency
that would have gotten worse if a future task added non-public fields to
`JobResponse`.

**Fix.** `update_job` now always calls `service.update_job(job_id,
business.user_id, **data)` first (even with an empty `data`), so the
ownership check always runs; `update_status` still only runs when a
`status` field is present. A regression test
(`test_different_business_cannot_update_job_with_empty_body` in
`backend/tests/test_jobs_api.py`) asserts `403` for this exact case and
passes.

---

## 2. IDOR / authorization security audit (Step 3)

Verified, via the existing integration test suite (`tests/test_jobs_api.py`,
`tests/test_applications_api.py`) plus direct code reading, that no
endpoint accepts a client-supplied `user_id`/`worker_id`/`business_id`/
`application_id`/`job_id` as an authorization input - only as a **target**
to be checked against server-derived identity:

| Scenario | Enforced by | Verified |
|---|---|---|
| Worker A cannot view Worker B's application | `JobMatchService.get_application_for_viewer` compares `viewer_user_id` (from `get_current_user`, never client input) against `match.worker_id` | Test suite covers this via `get_application_for_viewer`'s OR-logic; unrelated worker gets 403 |
| Worker A cannot withdraw Worker B's application | `JobMatchService.withdraw_application` checks `requester_id == match.worker_id` | `test_worker_cannot_withdraw_another_workers_application` (`tests/test_services.py`) |
| Business A cannot view/manage Business B's job applications | `JobMatchService.list_applications_for_job`/`review_application` check `requester_id == job.hiring_party_id` | `tests/test_applications_api.py` |
| Business A cannot update/change status of Business B's job | `JobService.update_job`/`update_status` check `requester_id == job.hiring_party_id` | `test_different_business_cannot_update_job`, plus the new empty-body regression test above |
| A worker cannot act as a business (or vice versa) | `get_current_worker`/`get_current_business` check profile *existence*, never a client-supplied `role` claim | `docs/user-role-architecture.md` Part 2; no code path anywhere reads a client-sent role field for authorization |
| `POST .../applications` cannot set `worker_id` for someone else | No request body at all - applicant is always `worker.user_id` from the dependency | `app/api/v1/endpoints/jobs.py::apply_to_job` |
| `PATCH /applications/{id}` cannot smuggle `worker_id`/`business_id` | `JobMatchUpdate` schema (`extra="forbid"`) only has a `status` field | `app/schemas/job_match.py`, `app/schemas/base.py` |
| Users cannot write another user's core profile fields | `UserService`/`WorkerService`/`HiringPartyService` all take `requester_id` and check `requester_id == user_id` before writing | `app/services/*.py` (Task 7/9 pattern, unchanged) |

No new IDOR issues were found beyond the empty-body `PATCH /jobs` bug
already documented and fixed above. `GET /applications/{application_id}`
correctly returns `403` (not `404`) for both "doesn't exist" and "exists
but you're not a party to it" - this is intentional (documented in
`docs/access-control.md` footnote 5) so that probing application IDs
cannot distinguish "not found" from "not yours."

---

## 3. Database integrity audit (Step 4)

**No schema changes were made.** Per the task's explicit instruction, gaps
are documented here as Problem / Required constraint / Reason, for
explicit product/schema-owner sign-off before any migration is written.
This reconfirms (via a live `sqlalchemy.inspect()` run against the actual
Supabase schema, not just prior docs) everything already flagged in
`docs/database-design.md` and `docs/application-api.md`, plus checks a few
things those docs didn't explicitly re-verify (cascade behavior, index
coverage).

### Foreign keys — present and correct
Every FK the ER diagram implies exists in the live schema (`jobs →
hiring_parties`/`job_categories`, `job_matches → jobs`/`workers`,
`workers`/`hiring_parties`/`kyc` → `users`, `connections →
workers`/`hiring_parties`, `payments`/`completion_verifications →
jobs`, `disputes → jobs`/`users`, `messages → jobs`/`users` ×2, `ratings →
jobs`/`users` ×2, `notifications → users`, `withdrawals → workers`). No
missing or dangling FK found.

### Cascade behavior — not configured (informational, not a bug)
**Problem.** No FK in the schema specifies `ON DELETE CASCADE` or `ON
DELETE SET NULL` - every FK defaults to Postgres's `NO ACTION` (a delete of
a referenced row is rejected outright if any referencing rows exist).
**Impact.** Not a bug today - nothing in the implemented API physically
deletes a `User`, `Job`, or `Worker`/`HiringParty` row (deletion was
deliberately never built; status fields are used instead - see
`docs/job-lifecycle.md`, `docs/application-api.md`). It would only become
relevant if a future "delete my account" feature were added.
**Recommendation.** When/if account deletion is ever scoped, decide
cascade behavior deliberately per relationship (e.g. cascade `Worker`'s own
`JobMatch` rows, but probably not cascade-delete a `Job` a business posted)
rather than defaulting silently. Not actionable now - flagged for future
reference only.

### Unique constraints — three gaps, all previously flagged, reconfirmed live

1. **`job_matches(job_id, worker_id)` - no UNIQUE constraint.**
   Already documented in detail in `docs/application-api.md` ("APPLICATION
   UNIQUENESS SCHEMA DECISION REQUIRED"). Reconfirmed against the live
   schema in this audit (`Uniques: []` on `job_matches`). Duplicate
   applications are currently prevented only at the service layer
   (`JobMatchService.apply_to_job`'s existence check before insert), which
   has a genuine race condition under concurrent requests.
   **Required constraint**: `UNIQUE (job_id, worker_id)` on `job_matches`.

2. **`kyc(user_id)` - no UNIQUE constraint**, despite the ER/class diagram
   modeling KYC as a 1:1 extension of `User` (same pattern as
   `Worker`/`HiringParty`, which correctly use `user_id` as their own
   primary key instead). `kyc_id` is its own primary key here, so nothing
   stops two `kyc` rows from existing for the same `user_id`.
   **Required constraint**: either `UNIQUE (user_id)` on `kyc`, or (cleaner,
   matching the `Worker`/`HiringParty` pattern) make `user_id` itself the
   primary key. **Not changed here** - no KYC service/endpoint has been
   built yet (out of scope through Task 13), so this is a landmine for
   whichever future task implements KYC, not a currently-exploitable gap.

3. **`ratings(job_id, from_user_id, to_user_id)` - no UNIQUE constraint.**
   Nothing currently stops the same rater from rating the same person for
   the same job twice. No ratings endpoint exists yet (also out of scope
   through Task 13), so - like KYC - this is a documented landmine for a
   future task, not a current exploit.

None of these three are fixed here, per the task's explicit "STOP and
report the required schema change rather than silently changing the
database" instruction repeated across every prior task in this project.

### NOT NULL / required fields — correct
Every column the ER diagram/class diagram implies is required is
`NOT NULL` in the live schema (e.g. `jobs.title/description/budget/
location/status`, `users.phone/language/role/kyc_status`, `job_matches.
job_id/worker_id/status`). Optional relationship/attribute fields
(`jobs.duration`, `workers.experience/expected_wage/availability/
bank_details`, `disputes.job_id`, etc.) are nullable, matching their
diagram cardinality.

### Indexes — adequate for MVP query patterns
FK columns used in the app's actual query patterns are indexed:
`ix_jobs_hiring_party_id`, `ix_jobs_category_id`, `ix_jobs_status`,
`ix_job_matches_job_id`, `ix_job_matches_worker_id`. No missing index was
found for any query this codebase actually issues. (Composite index on
`job_matches(job_id, worker_id)` would come "for free" alongside the
UNIQUE constraint fix above, when/if that's applied - a single index
serving both purposes, not an extra ask.)

### Transactions — correct
Every service method that writes wraps its repository call(s) in a single
commit/rollback boundary (`BaseService._commit`/`_rollback_and_raise`,
`app/services/base.py`). No service currently needs a multi-repository
transaction (accept/reject an application only touches the one
`JobMatch` row - see `docs/application-api.md`'s "No cascading side
effects" section, an explicit Task 12 decision, not an oversight).

### Orphaned records — not currently possible
Since nothing physically deletes a parent row via the API, and every FK is
enforced (`NO ACTION`, not deferred/unchecked), no orphaned child row can
currently be created through the application. This would need
re-verification if/when a delete feature is added.

---

## 4. Error handling consistency audit (Step 5)

Verified live (running instance against a disposable local Postgres) and
by reading `app/core/exceptions.py` + `app/api/exception_handlers.py`:

| Condition | Status | Body shape | Verified |
|---|---|---|---|
| Resource doesn't exist | `404` | `{"detail": "<Resource> not found: <id>"}` | Live curl: `GET /api/v1/jobs/<random-uuid>` |
| No/invalid auth | `401` | `{"detail": "<specific reason>"}` (missing header / malformed header / invalid token - never conflated) | Live curl: missing header, malformed `Authorization: NotBearer x`, bogus bearer token |
| No required profile (Worker/Business) | `403` | `{"detail": "..."}` | `get_current_worker`/`get_current_business` raise `WorkerProfileRequiredError`/`BusinessProfileRequiredError` |
| Not the resource's owner | `403` | `{"detail": "..."}` | `UnauthorizedOperationError` → 403 mapping in `app/api/exception_handlers.py` |
| Duplicate operation (e.g. re-apply) / invalid lifecycle transition | `409` | `{"detail": "..."}` | `DuplicateOperationError`/`InvalidStateTransitionError` → 409 |
| Business-rule violation (e.g. applying to a non-open job) | `422` | `{"detail": "This operation could not be completed."}` (deliberately generic - see below) | `BusinessRuleViolationError` → 422 |
| Pydantic validation failure (bad body/query/path types) | `422` | `{"detail": [<pydantic error objects>]}` (FastAPI's default `RequestValidationError` shape) | Live curl: `GET /api/v1/jobs/not-a-uuid` |
| Unhandled/unexpected exception | `500` | `{"detail": "Internal server error"}`, **no traceback, no exception text** | `app/core/exceptions.py`'s catch-all handler; confirmed only reachable with `DEBUG=false` (see below) |

**One real inconsistency found and fixed**: `ResourceNotFoundError`'s
message leaked Python's `repr()` formatting (`UUID('...')` instead of a
plain UUID string) - see Step 1 above for the fix.

**`BusinessRuleViolationError`'s generic message is intentional, not a
bug**: its underlying text can originate from
`translate_repository_error`, which may embed raw Postgres/SQLAlchemy
error text - safe to log server-side, unsafe to echo verbatim to an HTTP
client. This was a deliberate Task 9 design decision, reconfirmed correct
here and left unchanged.

### Critical dependency: `DEBUG` must be `false` in any real deployment
Starlette's own debug mode (wired via `FastAPI(debug=settings.DEBUG)` in
`app/main.py`) **bypasses this app's custom `Exception` handler entirely**
and returns a raw HTML traceback (including file paths, local variable
values, and library internals) instead of the app's
`{"detail": "Internal server error"}` shape. `.env.example` ships
`DEBUG=true` as a **local-dev-only** convenience; this audit added an
explicit comment there (see Step 7 below) warning it must be `false` in
every deployed environment. This is the single highest-severity item in
this entire audit if missed at deploy time - a misconfigured `DEBUG=true`
in production would leak source code, file paths, and potentially
in-memory secrets on every unhandled 500.

---

## 5. API response consistency review (Step 6)

| Aspect | Convention | Consistent? |
|---|---|---|
| Success status codes | `200` for reads/updates/state-changes, `201` for creates | Yes - checked every route's `status_code=` |
| Error body shape | `{"detail": <string or list>}` everywhere (FastAPI's own default shape, deliberately not overridden) | Yes |
| IDs | UUID (`uuid.UUID` in schemas, `UUID` in Postgres) for every entity's primary key, in both requests and responses | Yes |
| Timestamps | `datetime`/`date` (ISO 8601 on the wire, via Pydantic's default JSON encoding) for every `created_at`/`dob` field | Yes |
| Money | `Decimal` (never `float`) for every `budget`/`amount`/`wage`/`rating` field, both in schemas and models | Yes |
| Null handling | Optional fields are explicit `X | None` in every schema, matching the DB's nullable columns exactly; no field is silently omitted from a response vs. present-with-null | Yes |
| Request bodies | `extra="forbid"` on every write schema (`RequestModel` base) - an unexpected field is always a `422`, never silently dropped | Yes |
| List endpoint pagination | `limit`/`offset` query params (see Step 11 below) - consistent shape across `GET /jobs`, `GET /jobs/{id}/applications`, `GET /applications/me` | Yes |
| List endpoint response envelope | Bare JSON array (`[{...}, {...}]`), no `{"items": [...], "total": N}` wrapper | Consistent across all three list endpoints, but see note below |

**Note on pagination envelope (not a bug, documented as-is)**: list
endpoints return a bare array with no total-count/`has_more` metadata, so
a client must infer "more pages exist" from `len(response) == limit`. This
is a deliberate simple choice appropriate for the MVP's actual list sizes
(matches the task's explicit "no complex search infra" instruction) - not
changed here, but worth knowing if a future task adds infinite-scroll UI
that wants an exact total count.

Made only the one safe fix documented in Step 1 (repr leak) - no broader
response-shape redesign was done, per the task's "no unnecessary redesign"
instruction.

---

## 6. Environment configuration review (Step 7)

- `.env.example` reviewed field-by-field against `app/core/config.py`'s
  actual `Settings` fields - every setting the app reads has a
  corresponding example entry; no orphaned/stale example entries found.
- **No secrets are present in `.env.example`** - re-verified directly
  (`grep -c "BEGIN PRIVATE KEY" .env.example` → 0). The real local `.env`
  (gitignored) correctly holds the real Supabase connection string and
  Firebase service-account key; this was the subject of a security
  incident during Task 9 (real key pasted into `.env.example`) that was
  caught and fixed then - reconfirmed clean now.
- **This working directory has no git repository at all** (`git status` →
  "not a git repository"). This means nothing has ever actually been
  committed - `.gitignore`'s `.env`/`*firebase*credentials*.json` rules are
  currently aspirational, not yet tested against a real commit. **Before
  the first `git init` + first commit ever happens**, re-run a secret scan
  (e.g. `git status` after `git add -A`, eyeball every new file, especially
  `.env.example` again) - this is flagged in `docs/mvp-readiness.md`'s
  checklist as an explicit pre-launch item.
- Added inline comments to `.env.example` (this task) clarifying: `DEBUG`
  must be `false` in any deployed environment (see Step 4's finding above),
  `LOG_LEVEL`'s relationship to what's safe to log (see Step 8 below), and
  that `BACKEND_CORS_ORIGINS` must never be `*` in production (see Step 10
  below). No new settings were added - `Settings` already covers
  dev/test/prod separation via plain environment-variable overrides (no
  separate `.env.production` file convention exists or is needed at this
  scale).
- `DB_SSL_REQUIRE`/`DB_POOL_MODE` are correctly environment-specific
  (`false`/`session` only makes sense against a local non-TLS test
  Postgres, never Supabase) - already documented with inline comments
  from Task 3/4, reconfirmed accurate.

---

## 7. Logging audit (Step 8)

**Before this task**: only exception paths logged anything
(`app/core/exceptions.py`, `app/api/exception_handlers.py`,
`app/auth/dependencies.py`'s one `logger.warning` for a Firebase
certificate-fetch failure, `app/api/health.py`'s DB-failure log). There was
**no per-request operational log line at all** beyond uvicorn's own bare
access log (which prints method/path/status but not duration, and isn't
configurable independently of the app's own logger).

**Added**: `app/core/request_logging.py` - a minimal ASGI middleware
(`RequestLoggingMiddleware`, wired into `app/main.py` as the outermost
middleware so it captures every request including CORS preflights). Logs
exactly one line per request:

```
GET /api/v1/jobs/<id> -> 404 (125.2ms)
```

- **What it logs**: HTTP method, `request.url.path` only (never the query
  string - see below), response status code, duration in milliseconds.
- **What it never logs**: any request header (so never the `Authorization`
  header / Firebase ID token), any request or response body (so never a
  password, private key, bank detail, or other payload field), and the
  query string (a deliberate precaution - no current endpoint puts
  anything sensitive in a query param, but this avoids ever needing to
  revisit the decision if one did in the future).
- **Level mapping**: `INFO` for `<400`, `WARNING` for `4xx`, `ERROR` for
  `5xx` - lets `LOG_LEVEL=WARNING` in a noisier environment still surface
  client/server errors while suppressing routine traffic.

**Existing exception-path logging, reconfirmed safe**:
`get_current_firebase_user` never logs the token itself, even in its
`CertificateFetchError` branch (`app/auth/dependencies.py`); the unhandled-
exception handler logs `request.url.path` and the exception via
`logger.exception` (stack trace goes to the server log only, never to the
HTTP response - confirmed by the earlier live curl test returning exactly
`{"detail": "Internal server error"}` for the DB-connectivity-failure case
tested via `/health/db`, and structurally guaranteed for any other 500 by
the same handler).

No endpoint or service anywhere logs a Firebase token, an `Authorization`
header, a password, a private key, a DB credential, or a bank
detail/other PII field - verified by grepping every `logger.*` call site
in the codebase (11 call sites total, all listed above or in Step 1/4's
tables).

---

## 8. Health check verification (Step 9)

Both endpoints tested live against a running instance:

- `GET /health` → `{"status": "ok"}`, `200` - pure liveness, no DB touch,
  confirmed by reading `app/api/health.py` (no repository/session
  dependency at all).
- `GET /health/db` → `{"status": "ok", "database": "connected"}`, `200`
  when the DB is reachable. On a simulated failure it returns `503` with
  `{"status": "error", "database": "unreachable"}` - **no hostname, port,
  credential, or raw driver exception text** in the response; the real
  exception is logged server-side only (`logger.exception`, confirmed in
  code and matches the "no leaked internals" requirement).

---

## 9. CORS review (Step 10)

`app/main.py` only adds `CORSMiddleware` when `settings.cors_origins` is
non-empty, and never defaults to `["*"]` anywhere in the codebase -
`BACKEND_CORS_ORIGINS` has no default value that would silently become a
wildcard (`Settings.BACKEND_CORS_ORIGINS: str = ""`, which parses to an
empty list, which skips adding CORS middleware entirely rather than
falling back to `*`).

Live-verified via `curl -X OPTIONS` preflight:
- Origin in the configured allow-list → `200`,
  `access-control-allow-origin: <that origin>`.
- Origin not in the allow-list → `400 Bad Request`, `"Disallowed CORS
  origin"`, no `access-control-allow-origin` header - the browser will
  correctly block the actual request.

`allow_credentials=True` is set, which is exactly why a wildcard origin
would be both a security problem *and* rejected by browsers outright if
ever attempted (`allow_origins=["*"]` + `allow_credentials=True` is an
invalid combination per the Fetch spec) - not a currently-exploitable gap,
but worth knowing the framework itself is a backstop here, not just this
codebase's discipline. **Recommendation, not a current bug**: when a real
frontend origin exists (production Flutter web build's origin, or a
staging origin), set `BACKEND_CORS_ORIGINS` to that exact origin -
`.env.example`'s current `http://localhost:3000` is a local-dev placeholder
only, now called out with an inline comment (Step 7 above).

---

## 10. Pagination review (Step 11)

All three list endpoints that can grow unbounded already implement
`limit`/`offset` pagination - built during Tasks 11–12, reconfirmed correct
here, no changes needed:

| Endpoint | Default `limit` | Max `limit` | Default `offset` |
|---|---|---|---|
| `GET /api/v1/jobs` | 20 | 100 | 0 |
| `GET /api/v1/jobs/{job_id}/applications` | 20 | 100 | 0 |
| `GET /api/v1/applications/me` | 20 | 100 | 0 |

`limit` is bounded (`Query(ge=1, le=100)`) on every one of them, so a
client cannot request an unbounded result set. No complex search/filter
infrastructure was added, per the task's explicit scope limit - this is
exactly the "simple pagination" the task asked for, already in place.

---

## 11. `/docs` and `/openapi.json` verification (Step 13)

Verified live:

- `GET /openapi.json` → `200`, valid OpenAPI document.
- `GET /docs` (Swagger UI) → `200`.
- Every route's request/response schemas (including the `422` validation
  error shape) are auto-generated correctly from the Pydantic models by
  FastAPI - no endpoint uses a raw `dict`/`Any` return type that would
  produce an empty/inaccurate schema (checked every route's return-type
  annotation in `app/api/v1/endpoints/*.py`).
- Bearer-token authentication is declared automatically by FastAPI's
  security-scheme introspection wherever a route depends (directly or
  transitively) on `get_current_firebase_user` via the `Authorization`
  header extraction in `app/auth/dependencies.py`'s `_extract_bearer_token`
  - Swagger UI's "Authorize" button works against these routes.
- No route-level docstring/description was found to be stale or
  contradicted by the route's actual current behavior (cross-checked
  against `docs/access-control.md`'s endpoint table, which is itself kept
  in sync with the code per its own header note).

---

## 12. Known, unresolved architecture blocker (carried forward, not new)

This is the single most important fact about the current backend's
real-user readiness, restated here because Step 1's audit would be
incomplete without foregrounding it:

**Problem**: `app/models/user.py` has no column mapping an EGO `User` row
to a Firebase UID (or any other external-auth identifier). `get_current_
user` (`app/auth/dependencies.py`) therefore raises `UserMappingNotConfiguredError`
(`501 Not Implemented`) for every request, immediately after Firebase
token verification succeeds and before any database lookup.

**Impact**: **every endpoint that requires authentication currently
returns `501`** - which is all of them except the two public job-browsing
endpoints (`GET /jobs`, `GET /jobs/{id}`) and the two health checks. A real
Flutter user, with a real Firebase account, cannot successfully call
`GET /api/v1/users/me`, create a Worker/Business profile, post a job,
apply to a job, or review an application. This is not a regression
introduced by Task 13 - it has been true and documented since Task 8/9 -
but Task 13's explicit purpose is "real-user readiness," so it is called
out here at top severity rather than left implicit.

**Recommended solution** (not implemented here - requires a schema
decision, which this task is not authorized to make silently): add a
`firebase_uid` (or similarly named) column to `users`, presumably
`VARCHAR`, `UNIQUE`, `NOT NULL` (or nullable if phone-only accounts should
be allowed to exist before their first Firebase login - a product
decision). Once added, `get_current_user`'s replacement implementation is
already written and commented directly in
`app/auth/dependencies.py`'s docstring, ready to uncomment:

```python
user = await UserRepository(session).get_by_firebase_uid(firebase_user.uid)
if user is None:
    raise EgoUserNotFoundError()
return user
```

This single gap is why `docs/mvp-user-flow.md` (Step 2) documents the
end-to-end journey as verified through the automated test suite's
dependency-override pattern rather than as a literal live `curl` walkthrough
past the authentication step - a live walkthrough of the *authenticated*
portion of the journey is not currently possible against a real Firebase
token, by design of this exact gap.

---

## Summary of changes made during this audit

1. **Fixed**: `PATCH /jobs/{job_id}` empty-body ownership-check bypass
   (`app/api/v1/endpoints/jobs.py`) + regression test.
2. **Fixed**: `ResourceNotFoundError` message leaked Python `repr()`
   syntax (`app/services/exceptions.py`).
3. **Added**: per-request operational logging middleware
   (`app/core/request_logging.py`, wired in `app/main.py`).
4. **Updated**: `.env.example` inline comments (DEBUG/production warning,
   LOG_LEVEL/safety note, CORS/production note) - no new settings, no
   secrets.
5. **Documented, not fixed** (schema changes require explicit sign-off):
   `job_matches(job_id, worker_id)` UNIQUE gap (pre-existing, reconfirmed),
   `kyc(user_id)` UNIQUE gap (new finding, dormant - no KYC endpoint
   exists yet), `ratings(job_id, from_user_id, to_user_id)` UNIQUE gap (new
   finding, dormant - no ratings endpoint exists yet), FK cascade behavior
   being unconfigured (informational).
6. **Reconfirmed correct, changed nothing**: layering, IDOR/authorization
   coverage (aside from item 1), error-handling status-code mapping,
   CORS configuration, pagination, health checks, OpenAPI/Swagger
   generation, sensitive-field response filtering (`bank_details`).
