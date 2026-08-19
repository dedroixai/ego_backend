# EGO Repository / Data-Access Layer

Documents `backend/app/repositories/` — the data-access layer between
SQLAlchemy models and the (not-yet-implemented) service layer.

```
FastAPI Route -> Pydantic Schema -> Service Layer -> Repository Layer -> SQLAlchemy -> Supabase PostgreSQL
```

No API endpoints, service layer, authentication, or business logic were
added in this task — only data access.

## Repository vs. Service

| | Repository | Service |
|---|---|---|
| Question it answers | *"How do I access the database?"* | *"What should the application do?"* |
| Knows about | SQLAlchemy models, `AsyncSession`, SQL | Repositories, Pydantic schemas, business rules |
| Owns transactions? | No - flushes only | Yes - decides when to commit/rollback |
| Raises | `app.repositories.exceptions.*` (not HTTP-aware) | Translates those into HTTP responses (future task) |
| Example | `JobRepository.list_by_status("open")` | "When a hiring party posts a job, create the Job **and** its CompletionVerification row in one transaction" |

A repository never decides *whether* an operation should happen (e.g.
"can this user rate this job?") - it only knows how to read/write rows. A
service will sit above the repositories (next task) and make those
decisions, calling one or more repository methods and controlling the
transaction around them.

## Repository responsibilities

Per Step 6 of this task, repositories know **only** about Application <->
Database. They have no knowledge of Flutter, HTTP requests, FastAPI
`Request` objects, Firebase, auth tokens, API response formatting,
business decisions, matching algorithms, or notifications. Every
repository method takes/returns plain Python values and SQLAlchemy model
instances - never a Pydantic schema, never an HTTP status code.

## Repository files

| File | Repository | Entity |
|---|---|---|
| `base.py` | `BaseRepository[ModelT]` | generic - see below |
| `exceptions.py` | — | `RepositoryError` and subclasses |
| `user_repository.py` | `UserRepository` | User |
| `worker_repository.py` | `WorkerRepository` | Worker |
| `business_repository.py` | `HiringPartyRepository` | HiringParty |
| `job_category_repository.py` | `JobCategoryRepository` | JobCategory |
| `job_repository.py` | `JobRepository` | Job |
| `job_match_repository.py` | `JobMatchRepository` | JobMatch |
| `message_repository.py` | `MessageRepository` | Message |
| `payment_repository.py` | `PaymentRepository` | Payment |
| `withdrawal_repository.py` | `WithdrawalRepository` | Withdrawal |
| `rating_repository.py` | `RatingRepository` | Rating |
| `kyc_repository.py` | `KYCRepository` | KYC |
| `completion_verification_repository.py` | `CompletionVerificationRepository` | CompletionVerification |
| `connection_repository.py` | `ConnectionRepository` | Connection |
| `notification_repository.py` | `NotificationRepository` | Notification |
| `dispute_repository.py` | `DisputeRepository` | Dispute |

### `BaseRepository[ModelT]`

A thin generic base implemented because nearly every entity needs the same
handful of operations - implemented once rather than 15 times:

- `get_by_id(id_value) -> ModelT | None`
- `get_by_id_or_raise(id_value) -> ModelT` (raises `RecordNotFoundError`)
- `list(*, limit=100, offset=0) -> Sequence[ModelT]`
- `create(**fields) -> ModelT`
- `update(instance, **changes) -> ModelT`
- `delete(instance) -> None`

Every entity repository subclasses this (`class WorkerRepository(BaseRepository[Worker]): model = Worker`)
and adds **only** the extra queries its entity actually needs - not
implemented preemptively for entities that don't need them.

## Operations implemented

Beyond the inherited base operations, each repository adds only what the
existing models/schemas/index design (Tasks 3-5) actually calls for:

| Repository | Extra methods | Why |
|---|---|---|
| `UserRepository` | `get_by_phone` | `users.phone` is UNIQUE - the natural lookup key |
| `JobCategoryRepository` | `get_by_name` | `job_categories.name` is UNIQUE |
| `JobRepository` | `list_by_hiring_party`, `list_by_status`, `list_by_category` | Mirror `ix_jobs_hiring_party_id`/`ix_jobs_status`/`ix_jobs_category_id` exactly - see docs/database-design.md Section 6 |
| `JobMatchRepository` | `list_by_job`, `list_by_worker` | Mirror `ix_job_matches_job_id`/`ix_job_matches_worker_id` |
| `MessageRepository` | `list_by_job` | Mirrors `ix_messages_job_id` - a job's message thread |
| `PaymentRepository` | `get_by_job` | `payments.job_id` is UNIQUE (1:1 with Job) |
| `WithdrawalRepository` | `list_by_worker` | Mirrors `ix_withdrawals_worker_id` |
| `RatingRepository` | `list_by_job`, `list_received_by_user` | Mirror `ix_ratings_job_id`/`ix_ratings_to_user_id` |
| `KYCRepository` | `list_by_user` | Mirrors `ix_kyc_user_id` |
| `CompletionVerificationRepository` | `get_by_job` | Unique 1:1 with Job |
| `ConnectionRepository` | `get_by_pair`, `list_by_worker`, `list_by_hiring_party` | `get_by_pair` uses the `(worker_id, hiring_party_id)` UNIQUE constraint; the two lists mirror `ix_connections_worker_id`/`ix_connections_hiring_party_id` |
| `NotificationRepository` | `list_by_user(unread_only=...)` | Mirrors the composite `ix_notifications_user_id_is_read` index exactly |
| `DisputeRepository` | `get_by_job`, `list_by_raised_by` | Direct 1:1-ish lookup and the User->Dispute(raisedBy) relationship |
| `WorkerRepository`, `HiringPartyRepository` | *(none)* | Inherited `get_by_id` already covers the shared-PK lookup; nothing else is currently needed |

**Delete** is only wired up where it's clearly appropriate (per Step 3 -
"do not automatically implement every operation for every table"):
`Notification` (dismissing a notification is a normal, expected action).
Financial/audit-relevant entities (`Payment`, `Withdrawal`, `Rating`,
`KYC`, `Dispute`, `Message`) have no delete path exposed here - nothing in
either diagram describes them as removable, and deleting them would
destroy an audit trail. `Job`/`Worker`/`HiringParty`/`JobCategory` also
have no delete wired up - not clearly called for by the current design
(e.g. a "job" is more likely cancelled via a status transition than hard
deleted, but status transitions are business logic, out of scope here).
The base `delete()` still exists on every repository if a future service
genuinely needs it - it's just not pre-emptively exposed as an operation
each repo is documented to support.

## Transaction strategy

**Repositories never call `session.commit()` or `session.rollback()`.**
`create`/`update`/`delete` call `session.flush()` only - this sends
pending SQL to the database (so generated defaults/PKs become available
and later queries in the same transaction see the change) without ending
the transaction. This is exactly what Step 4 asks for:

```
Service
  -> repo_a.create(...)     # flush
  -> repo_b.update(...)     # flush
  -> session.commit()       # service decides to commit everything together
```

```
Service
  -> repo_a.create(...)     # flush
  -> repo_b.update(...)     # fails - IntegrityError translated and raised
  -> session.rollback()     # service catches the exception, rolls back
```

A repository has no way to partially commit a multi-step operation, and no
way to leave the database in a half-finished state on its own - the
session/transaction boundary belongs entirely to whoever calls the
repositories (the service layer, next task).

## Error handling strategy

`app/repositories/exceptions.py` defines a small, deliberately
**not-HTTP-aware** exception hierarchy:

- `RepositoryError` (base)
- `RecordNotFoundError` - raised by `get_by_id_or_raise`
- `DuplicateRecordError` - a UNIQUE constraint was violated (Postgres SQLSTATE `23505`)
- `ForeignKeyViolationError` - an FK constraint was violated (SQLSTATE `23503`)
- `ConstraintViolationError` - any other constraint violation (CHECK, NOT NULL, ...) that got past Pydantic validation - a defense-in-depth catch-all

`BaseRepository.create`/`update`/`delete` catch `sqlalchemy.exc.IntegrityError`
during `flush()`, inspect the underlying Postgres SQLSTATE code
(`exc.orig.sqlstate`), and re-raise the matching domain exception. **The
repository does not roll back the session itself** - see Transaction
strategy above; the caller must roll back before reusing the session (every
test that triggers one of these exceptions calls `await db_session.rollback()`
afterward, exactly as a service would).

Two behaviors worth knowing about explicitly (discovered while testing,
documented rather than "fixed" since fixing either would mean changing
model relationship configuration, out of scope for this task):

- **Connection failures are not specially handled here.** They propagate
  as ordinary SQLAlchemy exceptions. The app's global exception handler
  (`app/core/exceptions.py`, Task 2) already catches unhandled exceptions
  and returns a generic 500 - a repository can't meaningfully "fix" a
  dropped connection, only detect it, which is the same as not catching it.
- **Deleting a parent row with existing dependent rows surfaces as
  `ConstraintViolationError`, not `ForeignKeyViolationError`.** E.g.
  deleting a `JobCategory` that still has `Job` rows pointing at it: since
  none of the relationships in `app/models/` set `passive_deletes=True`,
  SQLAlchemy's default unit-of-work tries to `UPDATE jobs SET category_id
  = NULL ...` before the delete, and that update itself fails because
  `category_id` is `NOT NULL` - a `23502` (not-null violation), not `23503`.
  The delete is still correctly blocked either way; only the specific
  exception subtype differs from what a raw-SQL mental model would predict.
  Confirmed via `tests/test_repositories.py::test_deleting_referenced_category_is_blocked`.

**HTTP translation is explicitly deferred.** No repository or exception
here decides an HTTP status code - the app already has an HTTP-aware
exception vocabulary (`app.core.exceptions.AppException`/`NotFoundError`/
`ConflictError`, Task 2) that a future service layer will use to translate
`RecordNotFoundError` -> 404, `DuplicateRecordError` -> 409, etc.

## Testing strategy

**Repository tests never run against the app's Supabase `DATABASE_URL`.**
`tests/conftest.py` reads a completely separate environment variable,
`TEST_DATABASE_URL`, via a code path that never touches
`app.core.config.Settings` at all - there is no way a misconfigured `.env`
could cause these tests to hit production. If `TEST_DATABASE_URL` is
unset or unreachable, every repository test is **skipped** (not failed,
not silently redirected anywhere else).

### Recommended local test database setup

```bash
docker run -d --name ego-test-db \
  -e POSTGRES_PASSWORD=postgres -e POSTGRES_DB=ego_test \
  -p 55433:5432 postgres:16-alpine

export TEST_DATABASE_URL="postgresql+asyncpg://postgres:postgres@localhost:55433/ego_test"
cd backend && source .venv/bin/activate
pytest tests/test_repositories.py -v

docker rm -f ego-test-db   # tear down when done
```

`tests/conftest.py`'s `test_engine` fixture creates all tables via
`Base.metadata.create_all` at the start of each test needing it and drops
them at the end - fast enough against a local container that this runs on
every test without needing to persist the schema between runs. Every
individual test additionally runs inside its own transaction
(`db_session` fixture, using `join_transaction_mode="create_savepoint"`),
rolled back automatically afterward - full isolation between tests, and
test code can freely call `session.commit()`/`session.rollback()` itself
(needed for the transaction-rollback test) without that leaking into other
tests.

### Test coverage (`tests/test_repositories.py`, 15 tests)

| Category (Step 7) | Test(s) |
|---|---|
| 1. Create record | `test_create_user_populates_generated_fields` |
| 2. Retrieve record | `test_get_by_id_retrieves_created_record`, `test_get_by_phone_unique_field_lookup` |
| 3. Retrieve nonexistent | `test_get_by_id_nonexistent_returns_none`, `test_get_by_id_or_raise_raises_for_nonexistent` |
| 4. Update record | `test_update_record_changes_field` |
| 5. Delete where applicable | `test_delete_notification` |
| 6. Relationship queries | `test_list_jobs_by_hiring_party`, `test_connection_get_by_pair` |
| 7. Unique constraint violation | `test_duplicate_phone_raises_duplicate_record_error`, `test_duplicate_connection_pair_raises_duplicate_record_error` |
| 8. Foreign key constraint behavior | `test_job_with_invalid_category_raises_foreign_key_violation`, `test_deleting_referenced_category_is_blocked` |
| 9. Transaction rollback | `test_transaction_rollback_discards_uncommitted_work`, `test_commit_persists_work_within_the_test_transaction` (contrast case) |

Verified end-to-end against a real local Postgres container (per the setup
above): all 15 repository tests pass, the full suite (53 tests: existing
health/connection/schema tests + these 15) passes together, tests skip
cleanly with `TEST_DATABASE_URL` unset, and the production Supabase
database was confirmed unchanged (same 16 tables, `public.users` still 0
rows) after the full run. The local test container was torn down
afterward - nothing was left running or persisted.
