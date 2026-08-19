# EGO Job Lifecycle

Documents `Job.status` and how `app/services/job_service.py` (Task 11)
enforces it.

## ⚠️ JOB STATUS VOCABULARY DECISION REQUIRED

**Read this before relying on the specific status literals below.**

`docs/database-design.md` Section 7.3 and `docs/service-layer.md` (Task 7)
both already established that `Job.status`'s allowed values are **not
defined anywhere** in the ER diagram, the class diagram, or any prior
task's documentation. Task 7 deliberately implemented no transition
validation for exactly this reason, flagging it as "the single largest
unresolved item" in the service layer.

Task 11 requires job creation, publishing, and lifecycle management to
actually work end to end - Step 3 explicitly says "implement valid state
transitions according to the actual design," while also saying "do NOT
automatically use these statuses if they are not in the existing design."
Both instructions can't be fully satisfied simultaneously given the
underlying gap: there is no confirmed vocabulary to "use." Rather than
either (a) leaving job creation/publishing non-functional, or (b) silently
picking values with no paper trail, **this task adopts a specific,
minimal vocabulary and documents it as a provisional, flagged decision**:

- **Values**: `"draft"`, `"open"`, `"closed"` (lowercase, matching this
  project's existing status-literal convention - e.g. `kyc.status =
  "pending"`, `dispute.status = "open"`).
- **Source of these specific values**: Task 11's own instructions, which
  used `DRAFT -> OPEN -> CLOSED` as its illustrative example **twice**
  (Step 3, and the "for example" under "Invalid transitions must be
  rejected"). This is not derived from the ER/class diagrams - they say
  nothing about status values, as established in Task 7. It is the most
  directly task-grounded, minimal-invention choice available, not a
  diagram-confirmed fact.
- **This needs explicit product/design confirmation** before being
  treated as final. If the real intended vocabulary turns out to be
  different (different literal strings, more states, different
  transitions), the only code that needs to change is
  `INITIAL_JOB_STATUS` and `_VALID_TRANSITIONS` in
  `app/services/job_service.py` - both centralized in one place for
  exactly this reason.

## The lifecycle

```
                 publish                      close
   [draft] ─────────────────► [open] ─────────────────► [closed]
      │                                                      ▲
      └──────────────────────────────────────────────────────┘
                              close (abandon without publishing)
```

| From | To | Allowed? | Notes |
|---|---|---|---|
| *(new job)* | `draft` | Always | `JobService.create_job` sets this automatically - never client-supplied (`app/schemas/job.py`'s `JobCreate` has no `status` field) |
| `draft` | `open` | Yes | "Publish" - makes the job visible in the public listing (`GET /api/v1/jobs` defaults to `status=open`) |
| `draft` | `closed` | Yes | Abandon a draft without ever publishing it |
| `open` | `closed` | Yes | Close/end an active job posting |
| `open` | `draft` | **No** | Un-publishing isn't supported |
| `closed` | *(anything)* | **No** | Terminal state |
| *(same status)* | *(same status)* | **No** | Not a real transition; rejected like any other value not in the allowed set |

Enforced in `JobService.update_status` via a plain adjacency-set lookup
(`_VALID_TRANSITIONS`) - not a general workflow engine, matching Step 3's
"do not invent" spirit: only exactly the transitions above are checked,
nothing more elaborate. An invalid transition raises
`InvalidStateTransitionError` (`app/services/exceptions.py`, defined in
Task 7, unused until now), which `app/api/exception_handlers.py` (Task 9)
already translates to HTTP `409 Conflict`.

## Who can change status

Only the hiring party that owns the job - `update_status` re-checks
`requester_id == job.hiring_party_id` independently of the transition
check (both must pass). See docs/job-api.md and docs/access-control.md.

## How a client changes status

There is no dedicated `/jobs/{job_id}/publish` or `/close` endpoint - Task
11's endpoint list doesn't define one, and inventing new endpoint paths
wasn't asked for. `PATCH /api/v1/jobs/{job_id}` accepts an optional
`status` field (`JobPatchRequest`, `app/schemas/job.py`) alongside the
regular content fields; the route (`app/api/v1/endpoints/jobs.py`) routes
a present `status` to `JobService.update_status` and any other present
fields to `JobService.update_job`, independently.

## What was deliberately NOT built

- **No `DELETE /api/v1/jobs/{job_id}`.** Nothing in the ER diagram or any
  prior task's documentation describes Jobs as deletable, and a `Job` row
  is referenced by FKs from `JobMatch`, `Message`, `Payment`,
  `CompletionVerification`, `Rating`, and `Dispute` - removing it would
  either cascade-orphan all of that history or be blocked outright by the
  database's FK constraints (none of which are configured with
  `ON DELETE CASCADE` - see docs/model-implementation.md). The `closed`
  status is the lifecycle's terminal state instead, per Step 2's own
  guidance: "If the design uses a status such as CLOSED/CANCELLED instead
  of deletion, follow the existing design."
- **No richer workflow** (e.g. `matched`, `in_progress`, `completed` -
  closer to what other entities like `CompletionVerification` already
  model concretely with real booleans, see docs/service-layer.md). Adding
  those would require deciding how `Job.status` relates to `JobMatch`
  status and `CompletionVerification`'s confirmation flags - out of scope
  for this task ("Do NOT implement Job Applications yet").
