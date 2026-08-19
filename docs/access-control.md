# EGO Access Control

Every endpoint that actually exists in the project today. No planned/future
endpoints are listed (per Task 10: "Do not invent endpoints that are not
yet implemented"). Kept in sync with `docs/api-contract.md`/`docs/job-api.md`/
`docs/application-api.md` (formal request/response contracts) and the live
OpenAPI schema (`/openapi.json`).

| Endpoint | Authentication | Required profile | Purpose |
|---|---|---|---|
| `GET /health` | Public | None | Liveness check |
| `GET /health/db` | Public | None | Database connectivity check |
| `GET /api/v1/users/me` | Required | None (any authenticated EGO user) | Read your own core profile |
| `PATCH /api/v1/users/me` | Required | None (any authenticated EGO user) | Update your own core profile (`language`, `dob`) |
| `GET /api/v1/workers/me` | Required | None¹ | Read your own Worker profile |
| `POST /api/v1/workers/me` | Required | None¹ | Create your own Worker profile |
| `PATCH /api/v1/workers/me` | Required | None¹ | Update your own Worker profile |
| `GET /api/v1/businesses/me` | Required | None¹ | Read your own Business profile |
| `POST /api/v1/businesses/me` | Required | None¹ | Create your own Business profile |
| `PATCH /api/v1/businesses/me` | Required | None¹ | Update your own Business profile |
| `GET /api/v1/jobs` | **Public** | None | Browse jobs (dashboard listing, defaults to `status=open`) |
| `GET /api/v1/jobs/{job_id}` | **Public** | None | View full job details (any status, direct-ID lookup) |
| `POST /api/v1/jobs` | Required | **Business**² | Create a job (owned by the authenticated business) |
| `PATCH /api/v1/jobs/{job_id}` | Required | **Business**² + ownership³ | Update job fields and/or transition its status |
| `POST /api/v1/jobs/{job_id}/applications` | Required | **Worker**⁴ | Apply to a job (Task 12) |
| `GET /api/v1/jobs/{job_id}/applications` | Required | **Business**² + job ownership³ | View applicants for a job you own |
| `GET /api/v1/applications/me` | Required | **Worker**⁴ | View your own applications |
| `GET /api/v1/applications/{application_id}` | Required | Applicant worker **or** owning business⁵ | View one application |
| `DELETE /api/v1/applications/{application_id}` | Required | **Worker**⁴ + ownership | Withdraw your own application (status-based, not a physical delete) |
| `PATCH /api/v1/applications/{application_id}` | Required | **Business**² + job ownership³ | Accept/reject an application |

¹ **"Required profile: None" is intentional, not an oversight.** These
endpoints are how a user *obtains* or manages their own Worker/Business
profile - gating them on "must already have a Worker profile" would be
circular (`POST /workers/me` is exactly how you get one). Ownership, not
profile-type authorization, is what protects them: the authenticated
`user_id` is always the target `user_id` (`app/services/worker_service.py`/
`business_service.py`, Task 7) - a client can never act on anyone else's
profile. See docs/user-role-architecture.md Part 1-2.

² **Job/Application endpoints use real profile-type authorization** -
`get_current_business` (built in Task 10, first consumed in Task 11). A
Worker-only user (no Business profile) is rejected with `403` before the
request body or any job/application data is even considered.

³ Additionally requires `job.hiring_party_id == business.user_id` -
checked inside the relevant service method (`JobService`, Task 7;
`JobMatchService`, Task 12) - a *different* business (with its own valid
Business profile) still gets `403` if they don't own this specific job.

⁴ **Worker-only application endpoints use `get_current_worker`** (built in
Task 10, first consumed in Task 12 - see docs/access-control.md's
previous revision, which noted it had no consumer yet).
`POST .../applications` additionally checks the job is `status="open"`
(`422` otherwise) and rejects a duplicate application (`409`) - see
docs/application-api.md, including the flagged missing database
constraint for the duplicate check.

⁵ `GET /applications/{application_id}` uses plain `get_current_user` (not
a profile-specific dependency), since either a worker or a business could
legitimately be the viewer depending on the specific application -
`JobMatchService.get_application_for_viewer` decides which. Anyone who is
neither gets `403`.

## No `DELETE /api/v1/jobs/{job_id}`

Deliberately not implemented - see docs/job-lifecycle.md "What was
deliberately NOT built." Nothing in the ER diagram supports deleting a Job
row (it's referenced by several other entities' foreign keys); the
`"closed"` status is the lifecycle's terminal state instead.
`DELETE /api/v1/applications/{application_id}` (Task 12) exists but is
also not a physical delete, for the same reason - see docs/application-api.md.

## Authentication vs. authorization (recap)

| | Question | Mechanism | Failure status |
|---|---|---|---|
| **Authentication** | "Who is this user?" | Firebase ID token verified via Firebase Admin SDK → EGO `User` (`get_current_user`) | `401` |
| **Authorization** | "What can they do?" | Does a `Worker`/`HiringParty` row exist for that user? (`get_current_worker`/`get_current_business`), plus ownership (`user_id`/`hiring_party_id` match) where applicable | `403` |
| **Lifecycle validity** | "Is this state change allowed?" | `JobService`/`JobMatchService`'s transition tables (docs/job-lifecycle.md, docs/application-api.md) | `409` |

The backend never trusts `role="worker"`/`role="business"` sent by
Flutter, nor `worker_id`/`business_id` sent for an application - there is
no code path anywhere that reads a client-supplied role or ownership claim
for authorization purposes. See docs/user-role-architecture.md Part 2,
`docs/authentication.md`, and docs/application-api.md's Security section.

## Current limitation (inherited from Tasks 8-9, unchanged here)

**Every endpoint requiring authentication above currently returns `501`**
past the token-verification step, because `get_current_user` cannot yet
map a Firebase UID to an EGO User (no schema field for it - see
"AUTHENTICATION SCHEMA DECISION REQUIRED" in docs/authentication.md). This
is not new to this task - it now also blocks the Application endpoints
specifically. All the code past that point (ownership checks, profile/job/
application creation, authorization dependencies, lifecycle transitions)
is implemented and tested via dependency override against a real test
database - see docs/user-role-architecture.md, docs/job-api.md,
docs/job-lifecycle.md, and docs/application-api.md.
