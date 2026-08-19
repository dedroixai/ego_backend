# EGO Job Application API

Connects the Worker and Business sides: a worker applies to a job; the
owning business reviews (accepts/rejects) it. **No matching, AI ranking,
notifications, payments, or chat** - explicitly out of scope for this
task.

## "Application" = `JOB_MATCH`

Task 12's product language calls this "Job Application." The underlying
entity is the same `JOB_MATCH` used since Task 5 - no renaming was done to
the model/table/repository/service class names, matching the precedent
already set for "Business" = `HiringParty`
(docs/user-role-architecture.md). Tasks 5-7 assumed `JobMatch` rows were
produced by a future matching algorithm; Task 12 clarifies the real
product flow is worker-initiated ("Apply" is a plain user action, not a
scoring/ranking algorithm - implementing it doesn't conflict with "do not
implement matching"). See `app/services/job_match_service.py`'s module
docstring for the full reasoning.

---

## ⚠️ APPLICATION UNIQUENESS SCHEMA DECISION REQUIRED

**Read this before assuming duplicate applications are impossible.**

Verified directly against the live Supabase database: **`job_matches` has
no `UNIQUE` constraint on `(job_id, worker_id)`.** This was already flagged
as unconfirmed in `docs/database-design.md` Section 7.11 ("possibly...
not stated by either diagram") and left unconstrained in
`docs/model-implementation.md` (Task 3). Per this task's explicit
instruction ("If the existing database schema does not have the necessary
unique constraint, STOP and report the required schema change rather than
silently changing the database"), **no migration was created.**

**What was implemented instead**: `JobMatchService.apply_to_job` checks
`JobMatchRepository.get_by_job_and_worker(job_id, worker_id)` before
inserting, and rejects a second application with `409 Conflict`
(`DuplicateOperationError`) - see Step 6/Testing below, verified working.
**This is a service-layer-only guard.** Two concurrent `POST` requests for
the same (job, worker) pair could both pass the existence check before
either commits, resulting in two rows - a genuine race condition that only
a database-level `UNIQUE` constraint closes completely.

**Required change** (not made here): add to `app/models/job_match.py`:

```python
__table_args__ = (
    UniqueConstraint("job_id", "worker_id", name="uq_job_matches_job_id_worker_id"),
)
```

plus an Alembic migration (`alembic revision --autogenerate`). Both
intentionally left for explicit confirmation before being created.

---

## Application status vocabulary (also provisional - same pattern as docs/job-lifecycle.md)

`job_matches.status`'s allowed values are undefined anywhere in the ER/
class diagrams (docs/database-design.md Section 7.3) - the exact same
situation `Job.status` was in before Task 11. This task adopts, as an
explicitly flagged, non-diagram-confirmed decision (Task 12's own Step 7
offered `Pending -> Accepted`/`Pending -> Rejected` as its illustrative
example):

```
                    accept (business)
   [pending] ──────────────────────────► [accepted]   (terminal)
      │
      ├──────────────────────────────────► [rejected]  (terminal)
      │        reject (business)
      │
      └──────────────────────────────────► [withdrawn] (terminal)
               withdraw (worker)
```

| From | To | Who | Notes |
|---|---|---|---|
| *(new application)* | `pending` | - | Set automatically by `apply_to_job`, never client-supplied |
| `pending` | `accepted` | Business (job owner) | |
| `pending` | `rejected` | Business (job owner) | |
| `pending` | `withdrawn` | Worker (applicant) | Not a physical delete - see below |
| `accepted`/`rejected`/`withdrawn` | *(anything)* | - | **No** - all three are terminal |

**Step 7 explicitly asks**: "if an application is already rejected,
determine whether it can be accepted later... do not invent the rule."
Resolved conservatively here: **no**, nothing here allows a transition out
of a terminal state. This is a deliberate, minimal choice pending product
confirmation, not a diagram-derived fact - flagged the same way
docs/job-lifecycle.md flags `Job.status`.

Enforced via two separate lookup tables in
`app/services/job_match_service.py` (`_BUSINESS_TRANSITIONS`,
`_WORKER_TRANSITIONS`), not one shared graph - *who* may reach which state
differs. An invalid transition raises `InvalidStateTransitionError` → `409`.

## No physical deletion

`DELETE /api/v1/applications/{application_id}` exists as the HTTP verb
Task 12 itself suggested, but internally transitions the row to
`status="withdrawn"` rather than removing it - "Do not physically delete
the application if the existing design expects application history to
remain" (Step 5), and nothing in the design says history shouldn't
persist. Mirrors exactly how Task 11 handled `Job` "deletion" (see
docs/job-lifecycle.md).

## No cascading side effects on accept/reject

Step 9 asks about transactions if accepting an application changes
multiple entities (e.g. Job status, worker assignment). **Nothing in the
existing design says accepting an application should change anything else**
- `Job.status` has its own independent lifecycle (docs/job-lifecycle.md),
and nothing establishes a rule like "accepting an application closes the
job" or "creates a Connection record." Per Step 9's own instruction ("Do
NOT implement additional job/worker state changes unless explicitly
supported by the existing design"), `review_application` only updates the
`JobMatch` row - a single-repository-call operation needing no multi-entity
transaction.

## Eligibility to apply

A job only accepts applications while `Job.status == "open"` - directly
following from docs/job-lifecycle.md's already-adopted meaning of "open"
(published/visible), not a new invented rule. Draft and closed jobs reject
new applications with `422` (`BusinessRuleViolationError`). No other
eligibility rule is enforced (e.g. no skill/category matching, no
verification requirement) - none is confirmed by the existing design
(Step 3: "Do NOT invent additional restrictions").

---

## Worker endpoints

### POST /api/v1/jobs/{job_id}/applications - Apply

| | |
|---|---|
| **Authentication** | Required |
| **Authorization** | Worker profile required (`get_current_worker`) |
| **Path parameter** | `job_id` |
| **Request body** | None - no fields to submit; applicant and job are both derived server-side |
| **Success** | `201 Created`, `JobMatchResponse` with `status: "pending"` |
| **Errors** | `401` no/invalid auth · `403` no Worker profile · `404` job doesn't exist · `422` job not `"open"` · `409` already applied |

```bash
curl -X POST https://api.example.com/api/v1/jobs/<job_id>/applications \
  -H "Authorization: Bearer <Firebase ID Token>"
```
```json
{
  "match_id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
  "job_id": "9b1deb4d-3b7d-4bad-9bdd-2b0d7b3dcb6d",
  "worker_id": "c56a4180-65aa-42ec-a945-5fd21dec0538",
  "match_score": null,
  "status": "pending"
}
```

### GET /api/v1/applications/me - My applications

| | |
|---|---|
| **Authentication** | Required |
| **Authorization** | Worker profile required |
| **Query parameters** | `limit` (1-100, default 20), `offset` (≥0, default 0) |
| **Success** | `200 OK`, `list[JobMatchResponse]` - always and only the authenticated worker's own applications |

### DELETE /api/v1/applications/{application_id} - Withdraw

| | |
|---|---|
| **Authentication** | Required |
| **Authorization** | Worker profile required, **and** must be the applicant (`match.worker_id == worker.user_id`) |
| **Success** | `200 OK`, `JobMatchResponse` with `status: "withdrawn"` |
| **Errors** | `401` · `403` not your application · `404` doesn't exist · `409` not currently `"pending"` (already accepted/rejected/withdrawn) |

---

## Business endpoints

### GET /api/v1/jobs/{job_id}/applications - View applicants

| | |
|---|---|
| **Authentication** | Required |
| **Authorization** | Business profile required, **and** must own this job (`job.hiring_party_id == business.user_id`) |
| **Query parameters** | `limit`, `offset` |
| **Success** | `200 OK`, `list[JobMatchResponse]` |
| **Errors** | `401` · `403` no Business profile, or a different business's job · `404` job doesn't exist |

### PATCH /api/v1/applications/{application_id} - Accept / Reject

| | |
|---|---|
| **Authentication** | Required |
| **Authorization** | Business profile required, **and** must own the job this application is for |
| **Request body** | `JobMatchUpdate` - `{"status": "accepted"}` or `{"status": "rejected"}` (existing Task 5 schema, reused as-is) |
| **Success** | `200 OK`, `JobMatchResponse` |
| **Errors** | `401` · `403` no Business profile, or not this job's owner · `404` doesn't exist · `409` invalid transition (e.g. already accepted/rejected) · `422` invalid/extra field |

---

## Shared endpoint

### GET /api/v1/applications/{application_id} - Application detail

| | |
|---|---|
| **Authentication** | Required |
| **Authorization** | The applicant worker **or** the owning business - anyone else gets `403`, whether or not the application exists (no information leak either way) |
| **Success** | `200 OK`, `JobMatchResponse` |

Uses `get_current_user` (not `get_current_worker`/`get_current_business`)
since either party may legitimately view it -
`JobMatchService.get_application_for_viewer` decides which, not the
dependency layer.

---

## Security (Steps 8/10, verified by tests)

- The applicant is always `worker.user_id` from `get_current_worker` -
  `POST .../applications` has **no request body at all**, so there is no
  field a client could even attempt to spoof.
- `PATCH /applications/{id}` reuses `JobMatchUpdate` (`status` only,
  `extra="forbid"`) - a client cannot include `worker_id`, `business_id`,
  or any other field; doing so is rejected with `422`, not silently
  ignored.
- Every ownership/authorization check re-derives identity from
  `Firebase UID -> EGO User -> Worker/Business Profile` server-side -
  never from anything client-supplied.

## What every error response never contains

Consistent with every prior task: raw SQLAlchemy/asyncpg exception text,
Firebase internals, credentials, stack traces (with `DEBUG=false`).
