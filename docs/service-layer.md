# EGO Service / Business-Logic Layer

Documents `backend/app/services/` - the business-logic layer between the
(not-yet-implemented) API layer and the repository/data-access layer.

```
Flutter -> FastAPI Route -> Pydantic Schema -> Service Layer -> Repository Layer -> SQLAlchemy -> Supabase PostgreSQL
```

No API endpoints, authentication, or excluded features (Firebase, Storage,
Notifications-as-a-feature, Redis, Celery, Payments processing, KYC
verification, matching algorithm) were implemented in this task - see
[Unresolved decisions](#unresolved-decisions) for what each of those gaps
actually blocks.

## Repository vs. Service (recap from docs/repository-layer.md)

| | Repository | Service |
|---|---|---|
| Question it answers | *"How do I access the database?"* | *"What should the application do?"* |
| Owns transactions? | No - flushes only | **Yes** - commits on success, rolls back on failure |
| Raises | `app.repositories.exceptions.*` | `app.services.exceptions.*` (translated from the repository layer where applicable) |
| Example | `JobRepository.list_by_status("open")` | "Only the hiring party that posted a job may change its status" |

## Service responsibilities

| Service | File | Owns business logic for |
|---|---|---|
| `UserService` | `user_service.py` | Profile read/update, self-only ownership |
| `WorkerService` | `worker_service.py` | Worker profile create/read/update, shared-PK-with-User rules |
| `HiringPartyService` | `business_service.py` | Same as Worker, for HiringParty |
| `JobCategoryService` | `job_category_service.py` | Category create/read/list, duplicate-name handling |
| `JobService` | `job_service.py` | Job create/update/status-change, ownership, referenced-entity existence |
| `JobMatchService` | `job_match_service.py` | Worker responding to a match, ownership |
| `MessageService` | `message_service.py` | Sending/listing job messages, basic sanity rules |
| `WithdrawalService` | `withdrawal_service.py` | Worker withdrawal *requests* (not processing) |
| `RatingService` | `rating_service.py` | Submitting ratings, duplicate/self-rating prevention |
| `KYCService` | `kyc_service.py` | Document submission (not verification) |
| `CompletionVerificationService` | `completion_verification_service.py` | Completion confirmation flow, the CONNECTION side-effect |
| `NotificationService` | `notification_service.py` | Read/mark-read/dismiss (not creation) |
| `DisputeService` | `dispute_service.py` | Raising disputes (not resolution) |

**No `PaymentService`** - `Payment` has no client-facing mutation path at
all (see docs/api-schema-design.md), and the task explicitly excludes
"Payments" from this task's scope. Nothing meaningful to put in a service
for it yet.

**No standalone `ConnectionService`** - `Connection` mutation is entirely a
side effect of `CompletionVerificationService.confirm_completion` (see
below); it isn't a business capability with its own independent
create/update flow, so a dedicated service would have no logic of its own
beyond forwarding to the repository (Step 2: "do not create services that
have no meaningful business logic").

Every service follows the same shape: a constructor takes an `AsyncSession`
and builds the repositories it needs; ownership-sensitive methods take
`requester_id` as an explicit parameter (the identity a future
auth/API layer would supply) rather than deriving it from a token itself.

## Business rules implemented

Grounded directly in the ER/class diagrams and existing docs - nothing
below was invented beyond what's noted.

1. **Profile ownership** (`UserService`, `WorkerService`, `HiringPartyService`):
   a user may only create/read/update their own profile. Directly the
   Step 6 example ("A user should not be able to modify another user's
   profile").
2. **Shared-PK 1:1 creation guard** (`WorkerService`/`HiringPartyService.create_profile`):
   requires the underlying `User` to exist and requires no existing
   Worker/HiringParty profile for that user already - matches the ER
   diagram's `USER ||--o| WORKER` optional-1:1 relationship exactly.
3. **Job ownership** (`JobService`): only the hiring party that posted a
   job may update it or change its status - the Step 6 example ("A
   business should not modify another business's job"). Creating a job
   also requires the referenced `HiringParty` and `JobCategory` to exist.
4. **JobMatch response ownership** (`JobMatchService.respond_to_match`):
   only the matched worker may respond to their own match - models
   `Worker.acceptJob()`/`declineJob()` from the class diagram.
5. **No self-messaging, no self-rating** (`MessageService`, `RatingService`):
   basic, domain-independent sanity rules, not specific to any undefined
   vocabulary.
6. **Duplicate-rating prevention** (`RatingService.submit_rating`): a user
   cannot submit more than one rating for the same `(job, from_user,
   to_user)` triple. There is no DB constraint for this (Task 3
   deliberately left it out - docs/database-design.md Section 7.11 called
   it only "possibly" intended) - implemented here as a genuine,
   self-contained business rule instead.
7. **Withdrawal/KYC/Dispute self-service only**: a worker can only request
   withdrawals, submit KYC documents, or raise disputes for/as themselves,
   and can only list their own records of each.
8. **Completion-confirmation flow and its transactional side effect**
   (`CompletionVerificationService`) - see [State transitions](#state-transitions) below.

## State transitions

### Job.status - deliberately NOT validated

Step 5 says: *"If the existing design defines job statuses, implement
status transition logic... Use the statuses actually defined by the
project's design."* **It does not define them.**
`docs/database-design.md` Section 7.3 explicitly states `status`'s
allowed values are undefined anywhere in either diagram - this was true
before this task and remains true now; nothing new was learned that
resolves it.

`JobService.create_job`/`update_status`, `JobMatchService.respond_to_match`,
and `WithdrawalService.request_withdrawal` therefore all take `status` as
a **required, caller-supplied string** rather than a hardcoded default or
a validated enum. No transition graph (e.g. `Created -> Open -> Matched ->
Accepted -> Completed`) is enforced, and nothing currently prevents
`Completed -> Open` (Step 5's own example of what should normally be
blocked). This is proven, not just claimed:
`tests/test_services.py::test_job_status_transitions_are_not_validated_pending_product_decision`
explicitly performs that exact "backward" transition and asserts it
currently succeeds - documenting the gap as a passing, visible test rather
than a silent one.

**This is the single largest unresolved item in the entire service layer.**
Once the actual status vocabulary and valid transition graph are defined,
`JobService.update_status` (and the analogous methods on `JobMatchService`/
`WithdrawalService`) is the one place a transition-graph check would be
added.

### CompletionVerification - the one concrete, implemented state machine

Unlike `status` string fields, `CompletionVerification.worker_confirmed`/
`hiring_party_confirmed` are plain, unambiguous booleans - this is the one
part of the "job lifecycle" that could be implemented with full
confidence:

```
                    confirm (hiring party)
   [not confirmed] ------------------------> [hiring_party_confirmed=true]
   [not confirmed] ------------------------> [worker_confirmed=true]
                    confirm (worker)

   Once BOTH are true (from either order):
   -> Worker<->HiringParty CONNECTION is created (or incremented if it
      already exists) - jobs_completed += 1, in the SAME transaction.
```

- `initiate_verification`: hiring-party-only, once per job (a second call
  raises `DuplicateOperationError` - matches the mandatory 1:1 with `JOB`).
- `confirm_completion`: caller must be either the job's hiring party or a
  worker with *any* `JobMatch` row for that job (see caveat below) -
  anyone else gets `UnauthorizedOperationError`.
- The `CONNECTION` side effect only fires on the transition from "not both
  confirmed" to "both confirmed" (checked before and after the update), so
  calling `confirm_completion` again afterward does not double-count.

**Caveat, documented rather than hidden**: "the assigned worker" is
determined by *any* `JobMatch` row existing for the job, not one with a
specific "accepted" status - because, again, `JobMatch.status`'s values
are undefined. This is an approximation good enough to demonstrate and
test the transactional mechanics, not a claim that it's the final correct
authorization rule.

## Exceptions

`app/services/exceptions.py` - deliberately not HTTP-aware (Step 8):

| Exception | Raised when |
|---|---|
| `ServiceError` | base class |
| `ResourceNotFoundError` | a referenced entity (user, job, category, ...) doesn't exist |
| `UnauthorizedOperationError` | the requester isn't the resource's owner (or, for `CompletionVerificationService`, not a valid party to the job) |
| `InvalidStateTransitionError` | defined for completeness/future use - not currently raised anywhere, since no status graph exists to validate against (see State transitions above) |
| `DuplicateOperationError` | a unique-per-entity operation was attempted twice (duplicate profile, duplicate rating, duplicate category name, duplicate completion-verification) |
| `BusinessRuleViolationError` | a self-contained rule was violated (self-messaging, self-rating), or a repository-layer `ForeignKeyViolationError`/`ConstraintViolationError` was translated up |

`translate_repository_error()` maps `app.repositories.exceptions.*` onto
this vocabulary so a service method never lets a raw
`sqlalchemy.exc.IntegrityError` (or any repository exception) escape.
Translating these further into HTTP status codes is left entirely to a
future API layer, which already has an HTTP-aware exception vocabulary
ready for that (`app.core.exceptions.AppException`/`NotFoundError`/
`ConflictError`, Task 2) - no HTTP concern was introduced here.

## Transactions

Every write method follows the same pattern:

```python
try:
    ...one or more repository calls (each only flushes)...
except RepositoryError as exc:
    await self._rollback_and_raise(exc)   # rollback, then raise the translated ServiceError
await self._commit()                       # only reached if every repository call succeeded
```

`CompletionVerificationService.confirm_completion` is the clearest
multi-write example: updating the verification row and (conditionally)
creating/updating the `Connection` row happen inside the same `try` block,
sharing the same session - either both are committed together, or (if the
second write fails) both are rolled back together. Verified directly:
`tests/test_services.py::test_confirm_completion_by_both_parties_records_connection`
checks the connection doesn't exist until both confirmations land, and
`test_duplicate_category_name_rolls_back_and_session_stays_usable` proves
`_rollback_and_raise` leaves the session usable for further operations
afterward (not just that the exception was raised).

## Testing strategy

Same infrastructure as `tests/test_repositories.py` (see
docs/repository-layer.md) - a disposable local Postgres via
`TEST_DATABASE_URL`, never the app's Supabase `DATABASE_URL`; tests skip
cleanly if it isn't configured.

`tests/test_services.py` - 17 tests, all passing, covering every category
from Step 9:

| Category | Test(s) |
|---|---|
| 1. Successful operations | `test_create_worker_profile_success`, `test_create_job_success` |
| 2. Invalid operations | `test_cannot_message_yourself`, `test_cannot_rate_yourself` |
| 3. Ownership violations | `test_cannot_update_another_users_profile`, `test_cannot_update_another_hiring_partys_job`, `test_worker_cannot_respond_to_another_workers_match` |
| 4. Invalid status transitions | `test_job_status_transitions_are_not_validated_pending_product_decision` (documents the gap - see State transitions) |
| 5. Missing related entities | `test_create_job_with_nonexistent_category_raises_not_found`, `test_create_worker_profile_for_nonexistent_user_raises_not_found`, `test_send_message_to_nonexistent_job_raises_not_found` |
| 6. Duplicate operations | `test_cannot_create_worker_profile_twice`, `test_cannot_rate_same_job_direction_twice`, `test_cannot_initiate_completion_verification_twice` |
| 7. Transaction rollback | `test_duplicate_category_name_rolls_back_and_session_stays_usable` |
| 8. Important business rules | `test_confirm_completion_by_both_parties_records_connection` (flagship - the full transactional completion flow, including a second job proving the counter increments rather than resets), `test_only_hiring_party_or_assigned_worker_can_confirm_completion` |

Verified end-to-end: all 17 pass individually and alongside the full
existing suite (70 tests total), tests skip cleanly without
`TEST_DATABASE_URL`, and production Supabase was confirmed unchanged
(same 16 tables, `public.users` still 0 rows) after the run. The local
test container was torn down afterward.

## Unresolved decisions

Carried forward and consolidated from every prior task's open items that
this task actually had to grapple with:

1. **Job/JobMatch/Withdrawal status vocabulary and transition graph is
   undefined.** The single biggest gap - see [State transitions](#state-transitions).
   Every status-setting method requires the caller to supply a literal
   value rather than validating or defaulting one.
2. **"Assigned worker for a job" has no direct, reliable representation.**
   `Job` has no `worker_id`; the only path is via `JobMatch`, whose
   `status` values are undefined, so "the worker with an *accepted* match"
   can't be queried precisely. `CompletionVerificationService` currently
   treats *any* `JobMatch` row as sufficient - an approximation, not a
   resolved rule.
3. **"Job participant" is undefined**, which blocks two rules that would
   otherwise be natural to add: restricting `MessageService`/
   `RatingService` to only the job's actual parties (hiring party + the
   assigned worker). Currently anyone can message/rate around any
   existing job, ownership/self-checks aside.
4. **Whether one `User` can hold both a `Worker` and a `HiringParty`
   profile simultaneously** is not enforced either way - nothing in the
   ER diagram explicitly forbids it, so this service layer allows it. A
   product decision, not a technical one.
5. **`User.role` is never checked against profile type.** Creating a
   Worker profile does not verify `user.role` indicates "worker" (and vice
   versa for HiringParty) - `role`'s allowed literal values are undefined
   (Section 7.3), so this check can't be written without guessing them.
6. **Admin-only operations are entirely out of scope**: KYC verification,
   dispute resolution, category management restrictions
   (`Admin.verifyKYC()`/`manageDispute()`/`manageCategories()` in the
   class diagram) - there is no `Admin` entity (docs/database-design.md
   Section 7.16, still unresolved) and no auth/authorization layer yet.
7. **Notification creation is out of scope** by this task's own explicit
   rules ("do not implement... Notifications"), so nothing in this service
   layer creates one as a side effect of any event (job posted, match
   created, message sent, etc.), even though that would be a natural
   place for it once notifications are in scope.
8. **Withdrawal/Payment processing is entirely out of scope** ("do not
   implement... Payments") - `WithdrawalService` only records a request;
   nothing here moves money, applies a commission, or decides a payout
   amount.
