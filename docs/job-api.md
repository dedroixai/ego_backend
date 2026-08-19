# EGO Job Management API

Covers job creation, viewing, updating, and lifecycle management only -
**not** job applications or matching (explicitly out of scope for this
task; see docs/job-lifecycle.md for what a future task would need to
resolve first). Status vocabulary is flagged as provisional - read
docs/job-lifecycle.md's "JOB STATUS VOCABULARY DECISION REQUIRED" before
relying on the specific literals below.

```
Business Mode -> Create Job -> POST /api/v1/jobs -> Business authorization
  -> JobService -> JobRepository -> Supabase PostgreSQL

Dashboard -> Browse Jobs -> GET /api/v1/jobs -> Supabase PostgreSQL (public)

Job Details -> GET /api/v1/jobs/{job_id} -> Supabase PostgreSQL (public)
```

---

## GET /api/v1/jobs

Public job listing - dashboard browsing.

| | |
|---|---|
| **Method / URL** | `GET /api/v1/jobs` |
| **Authentication** | None |
| **Authorization** | None |
| **Query parameters** | `category_id` (UUID, optional), `location` (string, optional, partial/case-insensitive match), `status` (string, optional, **defaults to `"open"`** if omitted - see docs/job-lifecycle.md), `limit` (1-100, default 20), `offset` (≥0, default 0) |
| **Request body** | None |
| **Success status** | `200 OK` |
| **Response body** | `list[JobListResponse]` - lighter shape, drops the free-text `description` |

No search ranking, matching, or recommendation - exactly `WHERE` filters
on indexed columns (`Job.status`/`category_id`/`location`), ordered by
`created_at DESC`, with `LIMIT`/`OFFSET` pagination. See
`app/repositories/job_repository.py`'s `list_public`.

### Example request

```bash
curl "https://api.example.com/api/v1/jobs?category_id=<uuid>&location=Mumbai&limit=10"
```

### Example response (200)

```json
[
  {
    "job_id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
    "hiring_party_id": "9b1deb4d-3b7d-4bad-9bdd-2b0d7b3dcb6d",
    "category_id": "c56a4180-65aa-42ec-a945-5fd21dec0538",
    "title": "Fix leaking pipe",
    "budget": "1500.00",
    "status": "open",
    "location": "Mumbai, Maharashtra",
    "created_at": "2026-08-11T00:00:00Z"
  }
]
```

---

## GET /api/v1/jobs/{job_id}

Public job detail view. Unlike the listing, returns the job **regardless
of status** (a direct-ID lookup, not a discovery surface) - `404` only if
the ID doesn't exist at all.

| | |
|---|---|
| **Method / URL** | `GET /api/v1/jobs/{job_id}` |
| **Authentication** | None |
| **Authorization** | None |
| **Path parameter** | `job_id` (UUID) |
| **Success status** | `200 OK` |
| **Response body** | `JobResponse` - full detail, including `description` |
| **Errors** | `404` if no job with that ID exists |

### Example response (200)

```json
{
  "job_id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
  "hiring_party_id": "9b1deb4d-3b7d-4bad-9bdd-2b0d7b3dcb6d",
  "category_id": "c56a4180-65aa-42ec-a945-5fd21dec0538",
  "title": "Fix leaking pipe",
  "description": "Kitchen sink is leaking, needs urgent repair.",
  "budget": "1500.00",
  "duration": "1 day",
  "status": "draft",
  "location": "Mumbai, Maharashtra",
  "created_at": "2026-08-11T00:00:00Z"
}
```

### Example error (404)

```json
{ "detail": "Job not found: UUID('...')" }
```

---

## POST /api/v1/jobs

Create a job. Business-only.

| | |
|---|---|
| **Method / URL** | `POST /api/v1/jobs` |
| **Authentication** | Required (`Authorization: Bearer <Firebase ID Token>`) |
| **Authorization** | Business profile required (`get_current_business`, Task 10) - a Worker-only user gets `403` before the request body is even considered |
| **Request body** | `JobCreate` - see below |
| **Success status** | `201 Created` |
| **Response body** | `JobResponse` - `status` is always `"draft"`, `hiring_party_id` is always the authenticated business's own `user_id` |

### Request body (`JobCreate`)

```json
{
  "category_id": "c56a4180-65aa-42ec-a945-5fd21dec0538",
  "title": "Fix leaking pipe",
  "description": "Kitchen sink is leaking, needs urgent repair.",
  "budget": "1500.00",
  "location": "Mumbai, Maharashtra",
  "duration": "1 day"
}
```

`duration` optional; everything else required. **No `hiring_party_id`
field exists on this schema at all** - ownership is derived server-side
(`Firebase UID -> EGO User -> Business Profile -> business.user_id`), not
accepted from the client. Attempting to include `hiring_party_id` (or
`status`, or any other field not listed above) in the body is rejected
outright (`422`, `extra_forbidden`) rather than silently ignored.

### Errors

| Status | Cause |
|---|---|
| `401` | Missing/invalid/expired Firebase token |
| `403` | Authenticated user has no Business profile |
| `404` | `category_id` doesn't reference an existing `JobCategory` |
| `422` | Missing/invalid required field, or an extra/forbidden field present |

---

## PATCH /api/v1/jobs/{job_id}

Update a job's content fields and/or transition its status. Owning
business only.

| | |
|---|---|
| **Method / URL** | `PATCH /api/v1/jobs/{job_id}` |
| **Authentication** | Required |
| **Authorization** | Business profile required, **and** the authenticated business must be the job's owner (`job.hiring_party_id == business.user_id`) - checked independently for content-field changes and status changes |
| **Request body** | `JobPatchRequest` - any subset of `category_id`, `title`, `description`, `budget`, `duration`, `location`, `status` |
| **Success status** | `200 OK` |
| **Response body** | `JobResponse` (updated) |

### Example: update content fields

```bash
curl -X PATCH https://api.example.com/api/v1/jobs/<job_id> \
  -H "Authorization: Bearer <Firebase ID Token>" \
  -H "Content-Type: application/json" \
  -d '{"title": "Fix leaking pipe (urgent)"}'
```

### Example: publish a draft job

```bash
curl -X PATCH https://api.example.com/api/v1/jobs/<job_id> \
  -H "Authorization: Bearer <Firebase ID Token>" \
  -H "Content-Type: application/json" \
  -d '{"status": "open"}'
```

Both can be combined in one request body. See docs/job-lifecycle.md for
the full transition table.

### Errors

| Status | Cause |
|---|---|
| `401` | Missing/invalid/expired Firebase token |
| `403` | Authenticated user has no Business profile, **or** has one but doesn't own this job |
| `404` | Job doesn't exist, or `category_id` (if being changed) doesn't reference an existing category |
| `409` | Requested `status` is not a valid transition from the job's current status (docs/job-lifecycle.md) |
| `422` | Invalid field value, or an extra/forbidden field present |

---

## DELETE /api/v1/jobs/{job_id} - not implemented

Deliberately not built. See docs/job-lifecycle.md "What was deliberately
NOT built" for the full reasoning (no diagram/design support for deleting
a Job, and doing so would orphan several other entities' foreign keys).

---

## What every error response never contains

Consistent with every prior task: raw SQLAlchemy/asyncpg exception text,
Firebase Admin SDK internal details, credentials, stack traces (with
`DEBUG=false` - see docs/authentication.md). Business-rule-violation-style
errors that could carry raw DB error text are translated to a fixed,
generic message before reaching the client (`app/api/exception_handlers.py`,
Task 9) - unchanged, still applies to Job endpoints.
