# EGO Database Migrations

Documents the Alembic setup used to create and manage the EGO schema in
Supabase PostgreSQL, the initial migration, and how to run/rollback/create
future migrations.

## Alembic configuration

Location: `backend/alembic.ini` + `backend/alembic/env.py` (set up in Task 2,
verified/extended in this task — no duplicate configuration was created).

- **`sqlalchemy.url`**: not hardcoded anywhere. `alembic.ini` has no
  `sqlalchemy.url` line at all; `env.py` sets it at runtime from
  `Settings.sqlalchemy_database_url` (the same Pydantic Settings object and
  the same derived property FastAPI's own engine uses in
  `app/db/database.py`), which itself comes from the `DATABASE_URL`
  environment variable. Alembic and the running app are guaranteed to talk
  to the same database.
- **Metadata**: `target_metadata = Base.metadata` (`app/db/base.py`).
  `env.py` does `import app.models` before reading metadata, which imports
  all 15 model modules (`app/models/__init__.py`), so every model is
  registered before autogenerate runs.
- **Engine**: async, `asyncpg` driver, `NullPool` (no local connection
  pooling — appropriate for a short-lived migration run), with
  `connect_args={"ssl": "require"}` applied whenever
  `Settings.DB_SSL_REQUIRE` is true (matches Supabase's TLS requirement,
  same as the app's own engine).
- **Credentials**: sourced only from `backend/.env` (gitignored) /
  deployment environment variables — never committed, never hardcoded.

## Migration file created

`backend/alembic/versions/9672eb8392af_create_initial_ego_schema.py`
— revision `9672eb8392af`, `down_revision = None` (first migration).

Generated via `alembic revision --autogenerate -m "create initial ego schema"`
against the current `app/models/` state, then manually inspected (not
blindly accepted) before being applied. Its `upgrade()` creates all 15
EGO tables with their columns, PKs, FKs, `UNIQUE`/`CHECK` constraints, and
indexes; `downgrade()` drops them in reverse dependency order.

One thing was fixed **before** generating this migration (source-level, not
a migration edit): the `CheckConstraint` names in `app/models/{worker,
connection,withdrawal,payment}.py` were originally given fully-prefixed
names (e.g. `"ck_workers_experience_non_negative"`). Combined with
`Base.metadata`'s naming convention (added in the previous task), Alembic
was doubling the prefix (`ck_workers_ck_workers_experience_non_negative`).
Fixed by shortening the explicit names to just the descriptive suffix
(e.g. `"experience_non_negative"`) and letting the naming convention apply
the `ck_%(table_name)s_` prefix itself — verified the regenerated migration
produces clean single-prefixed names.

### Verification against `docs/database-design.md` (before applying)

| Check | Result |
|---|---|
| All 15 expected tables present | ✅ `job_categories`, `users`, `hiring_parties`, `kyc`, `notifications`, `workers`, `connections`, `jobs`, `withdrawals`, `completion_verifications`, `disputes`, `job_matches`, `messages`, `payments`, `ratings` |
| Primary keys | ✅ one per table, on the expected `*_id` column; `workers.user_id`/`hiring_parties.user_id` correctly double as PK+FK |
| Foreign keys | ✅ 21 FK constraints, matching the design doc's 20 documented relationships exactly (the Worker↔HiringParty connection legitimately contributes 2 FK columns — `connections.worker_id` and `connections.hiring_party_id` — for its one M:N relationship) |
| Nullable constraints | ✅ matches Section 1/2 field-by-field, including `disputes.job_id` implemented as nullable per the diagram's literal (flagged) notation |
| Unique constraints | ✅ exactly 5: `users.phone`, `job_categories.name`, `payments.job_id`, `completion_verifications.job_id`, `connections(worker_id, hiring_party_id)` |
| Indexes | ✅ exactly the 16 recommended in Section 6 (including the `notifications(user_id, is_read)` composite index, and `ratings.to_user_id` without a matching `from_user_id` index, as specified) |
| PostgreSQL types | ✅ `UUID` for all IDs, `NUMERIC(10,2)` for money, `TIMESTAMPTZ` for event timestamps (confirmed via `information_schema` — see below), `DATE` for `dob`, `TEXT[]` for `skills`/`service_locations`, plain `VARCHAR` (no native `ENUM`) for status-like fields |

No contradictions with `docs/database-design.md` were found — nothing to
report as a discrepancy.

## ⚠️ Pre-existing unrelated data found and removed (must-read before assuming a clean history)

Before generating any migration, inspecting the connected Supabase project's
`public` schema (via `Settings.DATABASE_URL`) found **8 pre-existing,
populated tables with no relation to EGO**: `users`, `invites`, `projects`,
`tasks`, `seat_sessions`, `seat_queue`, `activity_log`, `task_comments` —
schema and row counts (5–15 rows each) consistent with a separate, working
task/project-management application, not EGO test data.

This was flagged and paused on immediately — in particular because a
same-named `users` table already existed with an entirely different column
set, which would have collided with EGO's own `users` table and, with
Alembic's default autogenerate behavior, could have caused `DROP TABLE`
statements to be generated for all 8 unrelated tables. **The user was asked
to confirm before anything was touched**; after being shown the row counts
and table shapes, the user confirmed they recognized the data and explicitly
authorized deleting it. Those 8 tables were then dropped manually via
`DROP TABLE ... CASCADE` (a one-time, pre-migration cleanup — not part of
Alembic's history, since they were never part of EGO's schema) before the
initial migration was generated against a clean database.

## How to run migrations

```bash
cd backend
source .venv/bin/activate            # or create one: python3 -m venv .venv && pip install -r requirements.txt
# .env must have DATABASE_URL pointing at the Supabase project (see docs/database-connection docs from Task 3)
alembic upgrade head
```

Applies every migration between the database's current revision and the
latest one. Safe to re-run — Alembic tracks the applied revision in the
`alembic_version` table and does nothing if already at `head`.

## How to rollback

```bash
alembic downgrade -1     # undo exactly one migration (the most recent)
alembic downgrade base   # undo everything, back to an empty schema
alembic downgrade <revision>   # go to a specific revision
```

Then to move forward again:

```bash
alembic upgrade head
```

Rollback was tested as part of this task (see verification results below)
— `downgrade -1` correctly dropped all 15 EGO tables, and `upgrade head`
correctly recreated them, with the schema afterward being identical.

## How to create future migrations

1. Add/change SQLAlchemy models under `app/models/` (and register new
   modules in `app/models/__init__.py`).
2. Generate a candidate migration:
   ```bash
   alembic revision --autogenerate -m "short description"
   ```
3. **Always open and read the generated file** in
   `alembic/versions/` before applying — autogenerate is a diff tool, not a
   design tool. Check it matches the intended change and doesn't pick up
   unrelated drift (e.g. from tables outside `Base.metadata`).
4. Apply: `alembic upgrade head`.
5. Verify the live schema (see the inspection pattern used in this task —
   `sqlalchemy.inspect()` against `app.db.database.engine`, or Supabase's
   own SQL editor for read-only checks).

## Supabase database verification results

**After `alembic upgrade head`** (initial apply): `public` schema contains
exactly 16 tables — the 15 EGO tables plus Alembic's own `alembic_version`
bookkeeping table. No unexpected application tables. Full column/type/PK/FK/
unique/index inspection (via `sqlalchemy.inspect()`) matched the migration
file and `docs/database-design.md` exactly — detailed table above.

Spot-checked timestamp columns directly against
`information_schema.columns` (since the SQLAlchemy inspector's type repr
abbreviates `TIMESTAMP WITH TIME ZONE` to `TIMESTAMP`) to confirm they are
genuinely timezone-aware in Postgres:

```
jobs.created_at        -> timestamp with time zone
messages.timestamp     -> timestamp with time zone
payments.release_date  -> timestamp with time zone
users.created_at       -> timestamp with time zone
withdrawals.requested_at -> timestamp with time zone
```

**After `alembic downgrade -1`**: `public` schema contained only
`alembic_version` (empty version) — all 15 EGO tables correctly removed,
nothing left behind.

**After `alembic upgrade head` (re-apply)**: `public` schema restored to
the same 16 tables as the initial apply. `alembic current` reports
`9672eb8392af (head)`.

One transient issue during the rollback test: two `alembic upgrade head`
attempts timed out on the database connection (TLS/auth handshake taking
longer than the command timeout, not a hard network block — raw TCP to the
Supabase pooler connected instantly when checked). Resolved by retrying
with a longer timeout; not a schema or configuration problem.

Existing test suite (`pytest`) — 3/3 passed after the migration was
re-applied, unchanged from before this task.

## Discrepancies or warnings

- **None** between the generated/applied migration and
  `docs/database-design.md` — see the verification table above.
- **The pre-existing unrelated data incident** (above) is the one
  significant event from this task — not a discrepancy in the migration
  itself, but worth keeping in this document's history since it involved
  deleting data from the connected Supabase project. Confirm before
  connecting any other tooling to this same `DATABASE_URL` that nothing
  else still expects those 8 tables to exist.
- All open items already logged in `docs/model-implementation.md`
  (`Admin` not implemented, undefined enum values, excluded
  class-diagram-only fields, `disputes.job_id` nullability, etc.) remain
  unresolved and are unaffected by this task — the migration faithfully
  reproduces the models as they exist today.
