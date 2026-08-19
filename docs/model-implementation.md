# EGO Model Implementation Report

Implements the SQLAlchemy 2.x ORM models for every confirmed entity in
`docs/database-design.md`, using the modern typed declarative style
(`Mapped[]` / `mapped_column()` / `relationship()`). No tables were created
in Supabase and no Alembic migrations were generated — this is Python-side
model code only.

## Models implemented

15 of the 15 ER-diagram entities. `Admin` (class-diagram-only, no ER
representation) was **not** implemented — see [Excluded: Admin](#excluded-admin).

| # | File | Class | Table |
|---|---|---|---|
| 1 | `app/models/user.py` | `User` | `users` |
| 2 | `app/models/worker.py` | `Worker` | `workers` |
| 3 | `app/models/business.py` | `HiringParty` | `hiring_parties` |
| 4 | `app/models/job_category.py` | `JobCategory` | `job_categories` |
| 5 | `app/models/job.py` | `Job` | `jobs` |
| 6 | `app/models/job_match.py` | `JobMatch` | `job_matches` |
| 7 | `app/models/message.py` | `Message` | `messages` |
| 8 | `app/models/payment.py` | `Payment` | `payments` |
| 9 | `app/models/withdrawal.py` | `Withdrawal` | `withdrawals` |
| 10 | `app/models/rating.py` | `Rating` | `ratings` |
| 11 | `app/models/kyc.py` | `KYC` | `kyc` |
| 12 | `app/models/completion_verification.py` | `CompletionVerification` | `completion_verifications` |
| 13 | `app/models/connection.py` | `Connection` | `connections` |
| 14 | `app/models/notification.py` | `Notification` | `notifications` |
| 15 | `app/models/dispute.py` | `Dispute` | `disputes` |

`app/models/__init__.py` imports all 15, which is what registers them on
`Base.metadata` — verified (see [Checks performed](#checks-performed)).

**Naming convention**: the diagrams use camelCase (`userId`, `hiringPartyId`).
Python attributes and Postgres columns use snake_case (`user_id`,
`hiring_party_id`) per standard convention on both sides — a direct case
translation, not a field change.

## Entity → model mapping

Every ER entity maps 1:1 to one model/table, with the primary-key/foreign-key
structure exactly as specified in `docs/database-design.md` Section 1:

- `USER` → `User` (`users.user_id`, PK)
- `WORKER` → `Worker` (`workers.user_id`, PK **and** FK → `users.user_id`)
- `HIRING_PARTY` → `HiringParty` (`hiring_parties.user_id`, PK **and** FK → `users.user_id`)
- `JOB_CATEGORY` → `JobCategory` (`job_categories.category_id`, PK)
- `JOB` → `Job` (`jobs.job_id`, PK; FKs to `hiring_parties` and `job_categories`)
- `JOB_MATCH` → `JobMatch` (FKs to `jobs` and `workers`)
- `MESSAGE` → `Message` (FKs to `jobs` and two to `users`)
- `PAYMENT` → `Payment` (FK to `jobs`, UNIQUE)
- `WITHDRAWAL` → `Withdrawal` (FK to `workers`)
- `RATING` → `Rating` (FK to `jobs` and two to `users`)
- `KYC` → `KYC` (FK to `users`)
- `COMPLETION_VERIFICATION` → `CompletionVerification` (FK to `jobs`, UNIQUE)
- `CONNECTION` → `Connection` (FKs to `workers` and `hiring_parties`)
- `NOTIFICATION` → `Notification` (FK to `users`)
- `DISPUTE` → `Dispute` (FK to `jobs`, nullable; FK to `users`)

## Relationships implemented

All 20 relationships from `docs/database-design.md` Section 2 (16 explicit +
4 implied-by-attribute) are implemented, using `back_populates` on both
sides throughout:

| Relationship | Implementation |
|---|---|
| User ↔ Worker | `User.worker` / `Worker.user`, `uselist=False` (shared PK) |
| User ↔ HiringParty | `User.hiring_party` / `HiringParty.user`, `uselist=False` (shared PK) |
| User → KYC | `User.kyc_records` / `KYC.user` |
| User → Notification | `User.notifications` / `Notification.user` |
| User → Message (sender) | `User.sent_messages` / `Message.sender`, `foreign_keys=` on both sides |
| User → Message (receiver) | `User.received_messages` / `Message.receiver`, `foreign_keys=` on both sides |
| HiringParty → Job | `HiringParty.jobs` / `Job.hiring_party` |
| Job → JobCategory | `Job.category` / `JobCategory.jobs` |
| Job → JobMatch | `Job.matches` / `JobMatch.job` |
| Worker → JobMatch | `Worker.matches` / `JobMatch.worker` |
| Job → Message | `Job.messages` / `Message.job` |
| Job ↔ Payment | `Job.payment` / `Payment.job`, `uselist=False` |
| Job ↔ CompletionVerification | `Job.completion_verification` / `CompletionVerification.job`, `uselist=False` |
| Job → Rating | `Job.ratings` / `Rating.job` |
| Job ↔ Dispute | `Job.dispute` / `Dispute.job`, `uselist=False` |
| Worker → Withdrawal | `Worker.withdrawals` / `Withdrawal.worker` |
| Worker ↔ HiringParty (via Connection) | `Worker.connections` / `Connection.worker`, `HiringParty.connections` / `Connection.hiring_party` — **association-object pattern** (not `secondary=`), since `Connection` carries its own attributes |
| User → Rating (fromUserId) | `User.ratings_given` / `Rating.from_user`, `foreign_keys=` on both sides |
| User → Rating (toUserId) | `User.ratings_received` / `Rating.to_user`, `foreign_keys=` on both sides |
| User → Dispute (raisedBy) | `User.disputes_raised` / `Dispute.raised_by_user` |

`Message` and `Rating` each carry two foreign keys to `users` — both
relationships on both ends pass explicit `foreign_keys=` to disambiguate,
as SQLAlchemy cannot infer this automatically.

**Cascade behavior**: no relationship sets `cascade=`, and no `ForeignKey`
sets `ondelete=`. This is deliberate — SQLAlchemy's default is
non-destructive (no automatic delete cascading), and Postgres defaults an
unspecified FK to `NO ACTION` (blocks deleting a referenced row while
children exist). Matches the task's "avoid accidental cascade deletes"
instruction and `docs/database-design.md` Section 5's note that `ON DELETE`
policy is unresolved and needs confirmation before anything more
permissive is configured.

## Constraints implemented

**Primary keys** — one per table. `workers.user_id` and
`hiring_parties.user_id` double as both PK and FK (shared-PK one-to-one
extension of `users`, matching the ER diagram exactly — not SQLAlchemy ORM
inheritance).

**Foreign keys** — all 20 relationships above, each backed by a real
`ForeignKey(...)` constraint.

**NOT NULL** — implemented per-field exactly as specified in
`docs/database-design.md` Section 1/2 (including the FK-nullability
derivation rule). One exception worth flagging on its own:

**`disputes.job_id` is nullable.** This directly implements the ER
diagram's literal `JOB |o--o| DISPUTE` notation (optional both sides), which
`docs/database-design.md` Section 7.14 already flagged as counter-intuitive
and unresolved. It is implemented as-diagrammed, not silently defaulted to
`NOT NULL`, per the task's "if unclear, stop and document" instruction.

**UNIQUE**:
- `payments.job_id`, `completion_verifications.job_id` — enforce the
  diagrammed mandatory 1:1 with `jobs`.
- `users.phone` — implemented (design doc recommended it as the likely login
  identifier; still unconfirmed, see [Unresolved issues](#unresolved-issues)).
- `job_categories.name` — implemented (recommended, unconfirmed).
- `connections(worker_id, hiring_party_id)` — implemented (structurally
  justified: a connection is definitionally one record per pair).
- **Not implemented**: `job_matches(job_id, worker_id)`,
  `ratings(job_id, from_user_id, to_user_id)`,
  `kyc(user_id, document_type)` — design doc hedged all three as "possibly"
  intended, not stated by either diagram. Left unconstrained rather than
  guessing; see [Unresolved issues](#unresolved-issues).

**CHECK constraints** (only where a concrete bound is unambiguous —
non-negativity/positivity, not domain-specific ranges):
- `ck_workers_experience_non_negative`: `experience >= 0`
- `ck_connections_jobs_completed_non_negative`: `jobs_completed >= 0`
- `ck_withdrawals_amount_positive`: `amount > 0`
- `ck_payments_amount_non_negative`, `ck_payments_platform_fee_non_negative`
- **Not implemented**: any CHECK on `ratings.score`,
  `workers.rating`/`hiring_parties.rating`, or `job_matches.match_score`
  ranges — their valid bounds are explicitly undefined in
  `docs/database-design.md` Section 7.10, and guessing a range (e.g. 1–5)
  would be inventing a business rule.

**Status/enum-like fields** (`role`, `kyc_status`, `availability`,
`account_type`, `verification_level`, `status` on several tables,
`escrow_status`, `method`, `type`) are implemented as plain `VARCHAR`
columns with **no** native Postgres `ENUM` type and **no** `CHECK` on
specific allowed values — per the task's explicit instruction to follow the
design document rather than invent arbitrary enum values, and
`docs/database-design.md` Section 7.3, which states the actual allowed
values are undefined for every one of these fields.

**Assumed default literals** (carried directly from the design document's
own explicit recommendations, not newly invented here): `users.kyc_status`
defaults to `'pending'`, `kyc.status` defaults to `'pending'`,
`disputes.status` defaults to `'open'`. All other status-shaped fields
(`jobs.status`, `job_matches.status`, `payments.escrow_status`/`status`,
`withdrawals.status`) are `NOT NULL` with **no** default, since the design
document did not propose a specific literal for them.

## Indexes implemented

Exactly the set recommended in `docs/database-design.md` Section 6:

- `jobs.hiring_party_id`, `jobs.category_id`, `jobs.status`
- `job_matches.job_id`, `job_matches.worker_id`
- `messages.job_id`, `messages.sender_id`, `messages.receiver_id`
- `withdrawals.worker_id`
- `ratings.job_id`, `ratings.to_user_id` (**not** `from_user_id` — the
  design doc only recommended indexing the "received ratings" direction)
- `kyc.user_id`
- `notifications(user_id, is_read)` — composite index, one index not two
- `connections.worker_id`, `connections.hiring_party_id`
- `disputes.job_id`

`payments.job_id` and `completion_verifications.job_id` are already indexed
implicitly by their `UNIQUE` constraint — no separate index added, per the
design doc's own note.

**Not implemented**: `workers.rating` / `hiring_parties.rating` indexes —
the design doc explicitly listed these as a non-firm candidate ("not
certain from the diagrams alone"), not a recommendation.

## Deviations from the design

**Fields excluded** (present only in the class diagram, not the ER diagram
— per `docs/database-design.md` Section 7.8, which explicitly flagged these
as needing confirmation "before modeling"):

| Table | Excluded field(s) |
|---|---|
| `workers` | `portfolioUrl` |
| `job_categories` | `customFields` |
| `jobs` | `images`, `videos` |
| `messages` | `attachments` |
| `payments` | `paymentMethod` |
| `withdrawals` | `type` |
| `ratings` | `createdAt` |
| `kyc` | `documentNumber`, `verifiedAt` |
| `completion_verifications` | `otpCode`, `verifiedAt` |
| `connections` | `lastHiredDate` |
| `notifications` | `message` (body text), `createdAt` |
| `disputes` | `reason`, `resolution` |

These were deliberately left out rather than guessed in, per "do not invent
new fields." `notifications` is the most practically limited by this — with
`message`/`createdAt` excluded it only carries `type` and `is_read`, no
body text or timestamp. Flagged for priority confirmation.

**Type-representation choices** (not new fields — concrete representations
chosen for fields that already exist in the ER diagram, following
`docs/database-design.md`'s own recommendations where the diagrams
themselves were ambiguous):
- All IDs implemented as `UUID` (Python-side `default=uuid.uuid4`), per
  Section 7.1 — diagrams just say `string`.
- `skills` / `service_locations` implemented as `ARRAY(String)` (Postgres
  `TEXT[]`), following the class diagram's `List<String>` typing over the
  ER diagram's plain `string`, per Section 7.5.
- All monetary fields (`budget`, `expected_wage`, `amount`, `platform_fee`)
  use `Numeric(10, 2)`, not floating point, per the task's explicit
  instruction and Section 4.
- Event timestamps use `DateTime(timezone=True)` (`TIMESTAMPTZ`); `dob`
  uses `Date`, per the task's explicit instruction and Section 4.

**Excluded: `Admin`**. The class diagram defines a full `Admin` class with
its own `adminId` and several methods, but the ER diagram has zero
representation of it — no table, no field, no relationship anywhere. Per
`docs/database-design.md` Section 7.16 ("No admin table is planned or
assumed by this document") and the task's "do not invent new entities"
rule, **no `Admin` model was created.** This is the single largest
structural gap between the two diagrams and needs an explicit decision
before it can be modeled (see below).

## Unresolved issues

Carried forward from `docs/database-design.md` Section 7, still open:

1. **`Admin` has no database representation** — biggest open question.
   Needs a decision: role flag on `users`, a fully separate table, or a
   third `users`-extension table like `Worker`/`HiringParty`.
2. **`disputes.job_id` nullability** — implemented as nullable per the
   diagram's literal notation, but this allows a dispute unconnected to any
   job, which is an unusual real-world pattern. Confirm intended behavior.
3. **Every status/enum-like field's allowed values are still undefined**
   (13 fields) — implemented as unconstrained `VARCHAR` for now. Revisit
   with native `ENUM` types (or `CHECK` constraints) once value sets are
   defined; this will require a migration either way, so no urgency to
   pre-guess it.
4. **12 class-diagram-only fields** excluded from the models entirely (see
   table above) pending confirmation of whether they should be added.
5. **Uniqueness left unenforced** on `job_matches(job_id, worker_id)`,
   `ratings(job_id, from_user_id, to_user_id)`, `kyc(user_id, document_type)`
   — design doc hedged all three, not stated by either diagram.
6. **`ON DELETE` policy** is unset (Postgres default `NO ACTION`) on every
   FK. This is safe (nothing cascades unexpectedly) but not yet a
   deliberate final choice — Section 5 recommended `RESTRICT` for
   financial/audit tables and possibly `CASCADE` for simple child data like
   notifications; unconfirmed.
7. **`users.kyc_status` vs. `kyc.status`** relationship (denormalized cache
   vs. independent) is unresolved — both fields exist as plain columns with
   no derivation logic (none was implemented, since this task is models
   only, no business logic).
8. **Currency unit** is still unspecified for all monetary fields — no
   `currency` column exists on any table.

None of the above block the models from working correctly today (verified
below) — they're modeling decisions that affect a future Alembic migration,
not defects in this implementation.

## Checks performed

1. **App starts cleanly**: `uvicorn app.main:app` boots with no import or
   configuration errors after adding all 15 models.
2. **All models registered**: `Base.metadata.tables` contains exactly the
   15 expected tables (`users`, `workers`, `hiring_parties`,
   `job_categories`, `jobs`, `job_matches`, `messages`, `payments`,
   `withdrawals`, `ratings`, `kyc`, `completion_verifications`,
   `connections`, `notifications`, `disputes`).
3. **All relationships resolve**: `sqlalchemy.orm.configure_mappers()` runs
   with no errors — this exercises every `relationship()`/`back_populates`
   pair and every `foreign_keys=` disambiguation across all 15 models.
4. **`GET /health`** → `{"status": "ok"}` and **`GET /health/db`** →
   `{"status": "ok", "database": "connected"}` against the real Supabase
   connection configured in Task 3 — confirms the app still connects
   correctly with models loaded.
5. **Existing test suite**: `pytest` → 3/3 passed, unchanged from before
   this task.
6. **`alembic current`** runs without error with `app.models` now imported
   in `env.py` — confirms metadata is discoverable for when migrations are
   created in a later task. **No migration was generated** — this was a
   read-only sanity check only.
7. **No DDL was executed against Supabase** at any point — importing and
   configuring ORM models does not issue SQL; only an application-level
   `SELECT 1` (via the existing `/health/db` check) touched the database.
