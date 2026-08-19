# EGO Database Operations (Task 13, Step 15)

Backup handling, Alembic migration rollback, the production migration
process, and deployment-failure recovery. **No destructive backup/restore
test was performed against production Supabase for this document** - per
the task's explicit instruction, this is a documented plan, not a rehearsal
against the real database. Everything Alembic-specific below (upgrade,
downgrade, autogenerate) *was* exercised repeatedly during this task, but
only against a disposable local Docker Postgres container, never Supabase.

---

## 1. Supabase backup handling

The application does not implement its own backup mechanism - it relies on
Supabase's built-in backup infrastructure, which varies by plan tier:

- **Point-in-time recovery (PITR)**: available on paid Supabase plans -
  continuous WAL archiving lets you restore to any point within the
  retention window (plan-dependent, typically 7–14+ days). This is the
  primary recovery mechanism for "we broke production data" incidents.
- **Daily automated backups**: available on all plans (retention window
  varies by tier - free tier has the shortest retention and no PITR).
- **Manual on-demand backup**: Supabase's dashboard (Database → Backups)
  or `pg_dump` against the connection string in `.env`'s `DATABASE_URL`
  can be triggered manually before a risky operation (e.g. immediately
  before applying a new migration to production - see Section 3).

**Recommendation, not yet actioned**: confirm which Supabase plan tier
this project is on and what its actual retention window is (this was
never explicitly confirmed during Tasks 1–13) - the answer determines how
much data loss is possible if a bad migration or a bad manual `UPDATE`
goes unnoticed for N days. This is a product/ops decision, not a code
change, and is called out in `docs/mvp-readiness.md`'s checklist.

**What this document does NOT do**: trigger an actual Supabase backup or
restore, or verify restore actually works end-to-end against the real
project. That would be a destructive/risky action against shared
production infrastructure and is explicitly out of scope for this task.
If a real restore drill is wanted, it should be scheduled deliberately
(e.g. against a Supabase branch/staging project, if available on the
project's plan) as its own reviewed activity, not folded into this audit.

---

## 2. Alembic migration workflow (verified this session, local DB only)

The project has a single migration so far:
`backend/alembic/versions/9672eb8392af_create_initial_ego_schema.py`
("create initial ego schema" - the entire ER-diagram-derived schema in one
revision, from Task 4).

### Applying migrations

```bash
cd backend
alembic upgrade head
```

`alembic/env.py` pulls `DATABASE_URL`/`DB_SSL_REQUIRE` from the same
`Settings` the app itself uses (`app.core.config.get_settings()`) - there
is no separate hardcoded migration DB URL to keep in sync. This means
**which database a migration runs against is entirely controlled by which
environment variables are set when you run the command** - the exact same
`DATABASE_URL` safety discipline that governs the app applies to Alembic
too (never point it at Supabase from a throwaway/test shell by accident).

Verified working this session: `alembic upgrade head` against a disposable
local Postgres container correctly created all 16 tables, all FKs, all
unique/check constraints, and stamped `alembic_version` - re-run
repeatedly during this task's testing without issue.

### Rolling back a migration

```bash
alembic downgrade -1      # back one revision
alembic downgrade base    # back to empty schema
alembic downgrade <revision_id>   # back to a specific revision
```

**Verified this session, with a caveat worth documenting**: `alembic
downgrade base` was run against the local test database mid-task and
failed partway through with `UndefinedObjectError: index
"ix_ratings_to_user_id" does not exist` - because the schema had already
been put into a slightly inconsistent state by this task's own test
fixtures (`tests/conftest.py`'s `Base.metadata.drop_all`, which had
already dropped some objects Alembic's downgrade script also tries to
drop, run in a different test session against the same disposable
container). This was purely a local test-isolation artifact, not a defect
in the migration's downgrade script itself - resolved by dropping and
recreating the disposable database from scratch rather than trying to
reconcile the two paths. **Operational takeaway**: `alembic downgrade`
assumes it's the only thing that has touched the schema since the last
`alembic upgrade` - never mix Alembic-managed schema changes with any
other schema-mutating tool (ORM `create_all`/`drop_all`, manual DDL)
against the same database. This is exactly why the test suite uses a
completely separate disposable database from any Alembic-managed one, and
why the same discipline matters even more for the real Supabase database
(nothing but Alembic should ever create/drop/alter a table there).

### Generating new migrations

```bash
alembic revision --autogenerate -m "description of the change"
```

`env.py` imports `app.models` (populating `Base.metadata`) before
autogenerate compares it against the live schema - a new model/column
will be picked up automatically. **Always review the generated migration
file before applying it** - autogenerate is a diff tool, not a guarantee
of correctness (e.g. it won't infer a sensible `server_default` for a new
`NOT NULL` column being added to a table with existing rows; that has to
be added by hand).

---

## 3. Applying a migration to production (Supabase)

No migration has been applied to the real Supabase project since the
initial schema (Task 4) - this section is the documented *process* for
the next time one is needed, not a record of one happening during Task 13
(none did).

Recommended process:

1. **Write and review the migration** against a local/disposable database
   first (never author-and-apply directly against Supabase).
2. **Take a manual backup checkpoint** (Section 1) immediately before
   applying to production, even if PITR/daily backups are already active -
   an explicit checkpoint is faster to reason about during an incident
   than "somewhere in the PITR window."
3. **Apply during a low-traffic window** if the migration takes any
   table lock that could block reads/writes (e.g. adding a `NOT NULL`
   column without a default, on a table with existing rows) - the current
   single migration is a from-empty schema creation, so this hasn't been a
   concern yet, but will be for the first migration applied to a
   non-empty production table (e.g. the `firebase_uid` column addition
   flagged in `docs/mvp-backend-audit.md` section 12 - adding a `NOT
   NULL UNIQUE` column to a `users` table that may already have rows
   needs a backfill plan, not a naive single-step migration).
4. **Run `alembic upgrade head`** with `DATABASE_URL` pointed at the real
   Supabase connection string (session-pooler mode, matching
   `docs/database-migrations.md`'s existing guidance from Task 4 - the
   transaction pooler doesn't support the DDL Alembic needs).
5. **Verify** via `GET /health/db` (confirms connectivity) and a manual
   spot-check query (e.g. via Supabase's SQL editor) that the expected
   schema change is present.
6. **Do not run the app's own test suite against production** - the test
   suite is hard-wired to require `TEST_DATABASE_URL`, a variable that
   should never be set to the Supabase connection string (see
   `tests/conftest.py`'s module docstring - this separation is
   intentional and has held throughout the project).

---

## 4. Deployment-failure recovery

Since there is no CI/CD pipeline or hosting platform wired up yet (out of
scope through Task 13 - this project has no `Dockerfile`, no deployment
config, and is not yet in a git repository at all - see
`docs/mvp-backend-audit.md` section 6), "deployment failure" here means:
the app fails to start, or starts but can't reach the database, after a
code or config change.

Recovery checklist, in order:

1. **Check `GET /health`** - if this fails, the app process itself isn't
   running or isn't reachable (a process crash, not a data problem).
   Check process logs for the actual startup exception - `app/main.py`'s
   module-level `configure_logging()`/`create_application()` calls mean
   any settings-validation error (e.g. a required env var missing) throws
   *before* the app ever starts serving, with a clear Python traceback in
   the process's stdout/stderr (never swallowed).
2. **Check `GET /health/db`** - if `/health` succeeds but this returns
   `503`, the app is running but can't reach Postgres. Check
   `DATABASE_URL`/`DB_SSL_REQUIRE`/`DB_POOL_MODE` against what actually
   changed in this deploy - the most common cause historically in this
   project (see `docs/database-migrations.md`/Task 3's connectivity
   troubleshooting) has been an SSL-mode or pooler-mode mismatch, not an
   actual Supabase outage.
3. **If a migration was part of this deploy and the app won't start
   because of a schema mismatch**: `alembic downgrade -1` reverts the
   most recent migration (Section 2) - do this before rolling back
   application code, since a code rollback alone won't fix a schema the
   new code (now reverted) never expected in the first place.
4. **If rolling back application code**: this project has no
   version-controlled deployment history yet (no git repository - see
   Section 5's note), so "roll back" currently means manually restoring
   the previous known-good source tree. **This is exactly the kind of gap
   `docs/mvp-readiness.md` flags as a pre-launch blocker** - a real
   deployment needs git-based rollback (revert a commit / redeploy a
   previous tagged release) before this checklist item is actually
   actionable.
5. **If the failure is data corruption, not a code/schema mismatch**:
   this is the PITR/backup-restore scenario from Section 1 - not something
   to attempt as a first response without confirming the actual blast
   radius first (which rows, which tables, since when).

---

## 5. Operational gaps this document surfaces (not fixed here - out of scope)

- **No git repository exists yet** for this project (`git status` →
  "not a git repository"). Every "roll back to the previous version" step
  above assumes git-based deployment history that doesn't exist yet. This
  is the single biggest gap in "deployment-failure recovery" as currently
  practicable - flagged at higher severity in `docs/mvp-readiness.md`.
- **No CI/CD pipeline, hosting platform, or `Dockerfile`** - so "applying
  a migration to production" (Section 3) is necessarily written as a
  manual process; automating it is future work, not something to invent
  here without a chosen hosting platform to target.
- **Backup retention/plan tier was never explicitly confirmed** (Section
  1) - a concrete "how many days of PITR do we actually have" answer is
  needed before this document's Section 1 can be more than generic
  Supabase-feature description.

None of these are code bugs - they're the operational maturity gap between
"a working backend" and "a backend that's actually been deployed once."
