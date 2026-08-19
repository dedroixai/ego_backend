# EGO API Schema Design

Documents the Pydantic schemas in `backend/app/schemas/` — the API data
contract layer, kept strictly separate from the SQLAlchemy models in
`backend/app/models/` (the database layer). No API endpoints exist yet;
this task defines the request/response shapes those endpoints will use.

```
Database Model -> Service -> Pydantic Response Schema -> FastAPI -> Flutter
Flutter -> Pydantic Request Schema -> Service -> SQLAlchemy Model -> PostgreSQL
```

Two shared base classes (`app/schemas/base.py`):

- **`ORMModel`** (`model_config = ConfigDict(from_attributes=True)`) — every
  `*Response` schema extends this, so it can be built directly from a
  SQLAlchemy instance via `Model.model_validate(orm_obj)`.
- **`RequestModel`** (`model_config = ConfigDict(extra="forbid", str_strip_whitespace=True)`)
  — every `*Create`/`*Update` schema extends this. `extra="forbid"` is the
  main security mechanism (see Section 5): any field the client sends that
  isn't explicitly declared on the schema raises a validation error instead
  of being silently accepted or ignored.

Source of truth for every field: `app/models/` (Task 3) and
`docs/database-design.md`/`docs/model-implementation.md` (Tasks 2–3). No
field was invented; several are deliberately *omitted* from write schemas
per Step 4's security instructions — see Section 5.

---

## 1. Request (Create) schemas

| Schema | Entity | Fields | Notably excluded (and why) |
|---|---|---|---|
| `UserCreate` | User | `phone`, `language`, `role`, `dob?` | `user_id`, `kyc_status`, `created_at` — server-controlled |
| `WorkerCreate` | Worker | `name`, `skills?`, `experience?`, `expected_wage?`, `availability?`, `service_locations?`, `bank_details?` | `user_id` (ownership), `rating`/`verified_badge` (server/aggregate-controlled) |
| `HiringPartyCreate` | HiringParty | `account_type`, `business_name?`, `address?` | `user_id` (ownership), `rating`/`verification_level`/`verified_badge` (server-controlled) |
| `JobCategoryCreate` | JobCategory | `name` | — |
| `JobCreate` | Job | `category_id`, `title`, `description`, `budget`, `duration?`, `location` | `hiring_party_id` (ownership), `status` (internal lifecycle field), `job_id`, `created_at` |
| `MessageCreate` | Message | `job_id`, `receiver_id`, `content` | `sender_id` (ownership), `message_id`, `timestamp` |
| `WithdrawalCreate` | Withdrawal | `amount` | `worker_id` (ownership), `status`, `requested_at`, `withdrawal_id` |
| `RatingCreate` | Rating | `job_id`, `to_user_id`, `score`, `comment?` | `from_user_id` (ownership), `rating_id` |
| `KYCCreate` | KYC | `document_type` | `user_id` (ownership), `status` (server default `'pending'`), `kyc_id` |
| `DisputeCreate` | Dispute | `job_id?` (optional — matches the model's nullable FK) | `raised_by` (ownership), `status` (server default `'open'`), `dispute_id` |

**No Create schema at all** for: `JobMatch` (produced by matching logic,
out of scope), `Payment` (created by financial service logic, not client
input), `CompletionVerification` (created as part of the job lifecycle,
not standalone), `Connection` (fully system-derived), `Notification`
(server-generated). Each is documented with a "why" docstring in its
schema file.

## 2. Update schemas

| Schema | Entity | Fields | Semantics |
|---|---|---|---|
| `UserUpdate` | User | `language?`, `dob?` | Partial update — profile fields only; identity (`phone`, `role`) excluded |
| `WorkerUpdate` | Worker | `name?`, `skills?`, `experience?`, `expected_wage?`, `availability?`, `service_locations?`, `bank_details?` | Partial update |
| `HiringPartyUpdate` | HiringParty | `account_type?`, `business_name?`, `address?` | Partial update |
| `JobCategoryUpdate` | JobCategory | `name?` | Partial update |
| `JobUpdate` | Job | `category_id?`, `title?`, `description?`, `budget?`, `duration?`, `location?` | Partial update — `status` excluded (lifecycle transitions, not a field edit) |
| `JobMatchUpdate` | JobMatch | `status` (**required**) | Narrow action schema (accept/decline a match), not a general partial update |
| `NotificationUpdate` | Notification | `is_read` (**required**) | Narrow action schema (mark read/unread) |
| `CompletionVerificationUpdate` | CompletionVerification | `worker_confirmed?`, `hiring_party_confirmed?` | Models the confirm-completion action |

**No Update schema** for `Message`, `Rating`, `Withdrawal`, `KYC`,
`Dispute` — none of these are described as editable once created in either
diagram; their subsequent state changes (payment release, KYC
verification, dispute resolution, withdrawal processing) are internal
service operations, not generic client field edits. `JobMatchUpdate` and
`NotificationUpdate` require their one field rather than making it
optional, since they model a single action, not an arbitrary partial patch.

## 3. Response schemas

Every entity has at least one `*Response` schema. Three also have a
lighter **summary/list** variant, and two have an **internal/backend-only**
variant carrying a field excluded from the general response:

| Entity | Response | Summary/List | Internal |
|---|---|---|---|
| User | `UserResponse` | — | — |
| Worker | `WorkerResponse` | `WorkerSummary` | `WorkerWithBankDetails` |
| HiringParty | `HiringPartyResponse` | `HiringPartySummary` | — |
| JobCategory | `JobCategoryResponse` | — | — |
| Job | `JobResponse` | `JobListResponse` | — |
| JobMatch | `JobMatchResponse` | — | — |
| Message | `MessageResponse` | — | — |
| Payment | `PaymentResponse` | — | — |
| Withdrawal | `WithdrawalResponse` | — | — |
| Rating | `RatingResponse` | — | — |
| KYC | `KYCResponse` | — | — |
| CompletionVerification | `CompletionVerificationResponse` | — | `CompletionVerificationInternal` |
| Connection | `ConnectionResponse` | — | — |
| Notification | `NotificationResponse` | — | — |
| Dispute | `DisputeResponse` | — | — |

Summary schemas trim fields for list/browse views: `WorkerSummary` drops
`experience`/`expected_wage`/`service_locations`; `HiringPartySummary`
drops `account_type`/`verification_level`; `JobListResponse` drops the
free-text `description`. These are judgment calls (not diagrammed), flagged
in Section 6.

**Relationships are not nested.** `JobResponse.hiring_party_id` is a plain
UUID, not an embedded `HiringPartySummary` object — deferred deliberately,
see Section 6.

## 4. Important validation rules

| Rule | Applies to | Rationale |
|---|---|---|
| `extra="forbid"` on every request schema | all Create/Update | Rejects any undeclared field outright — see Section 5 |
| String lengths match DB `VARCHAR(n)`/text caps | all string fields | Mirrors the migrated schema exactly; free-text `TEXT` columns (`description`, `content`, `comment`, etc.) get a defensive practical cap (e.g. 5000 chars) not present at the DB level, to prevent abusive payloads — a technical limit, not a business rule |
| Phone format: `^[+0-9\s\-()]+$`, length 7–20 | `UserCreate.phone` | Generic phone-shape validation; no country-specific format assumed (no single locale implied by the diagrams) |
| `dob` cannot be in the future | `UserCreate`/`UserUpdate` | Universal data-sanity check; deliberately **no minimum-age check** — that would be an undefined legal/business rule |
| Money fields `>= 0` (`budget`, `expected_wage`) | `JobCreate`/`WorkerCreate` | Extends the same non-negativity logic already applied at the DB layer for `payments`/`withdrawals`, even though no matching DB `CHECK` exists yet for these two columns — flagged in Section 6 |
| `WithdrawalCreate.amount > 0` | Withdrawal | Mirrors `ck_withdrawals_amount_positive` exactly |
| `RatingCreate.score` bounded to `-32768..32767` only | Rating | **Not** a business range (e.g. 1–5) — that's explicitly undefined (`docs/database-design.md` §7.10). The only bound applied is the underlying `SMALLINT` column's storage range, a technical limit, not a guessed business rule |
| No `Literal`/enum restriction on any status-like field (`role`, `status`, `escrow_status`, `account_type`, `type`, `method`, etc.) | project-wide | Their allowed value sets are undefined everywhere in the diagrams (§7.3) — validated as plain length-bounded strings only, consistent with the DB layer's own decision not to add native `ENUM`/`CHECK` |
| No email validation anywhere | project-wide | No email field exists in any entity — nothing to validate |
| `Worker.skills`/`service_locations`: each item 1–100 chars, list capped at 50 items | Worker | Defensive technical limits on the array type, not a business rule |

## 5. Fields intentionally excluded from responses (or from write schemas)

**From write schemas** (Step 4 — clients cannot set these):

| Field(s) | Category | Schemas affected |
|---|---|---|
| `*_id` primary keys, `created_at`/`timestamp`/`requested_at`/`release_date` | server-generated identity/timestamps | all Create schemas |
| `hiring_party_id` (Job), `sender_id` (Message), `worker_id` (Withdrawal), `from_user_id` (Rating), `user_id` (KYC), `raised_by` (Dispute) | ownership fields | respective Create schemas |
| `status` (Job, JobMatch\*, Payment, Withdrawal, KYC, Dispute), `escrow_status` (Payment), `kyc_status` (User) | internal/lifecycle status fields | respective Create/Update schemas (\*`JobMatch.status` is the one exception — writable via the narrow `JobMatchUpdate` action schema, matching the diagrammed accept/decline behavior) |
| `rating`, `verified_badge`, `verification_level` | server/aggregate-controlled | `WorkerCreate/Update`, `HiringPartyCreate/Update` |

**From response schemas** (Step 5 — sensitive data, excluded even though
the DB column exists):

| Field | Entity | Reason | Where it *is* available |
|---|---|---|---|
| `bank_details` | Worker | Flagged as sensitive financial data in `docs/database-design.md` §7.7 | `WorkerWithBankDetails` (internal/backend-only) |
| `qr_code` | CompletionVerification | Functions as a completion-verification secret — broad exposure would undermine its purpose | `CompletionVerificationInternal` (internal/backend-only) |

Both "internal" schemas are explicitly documented in their docstrings as
not for general-purpose endpoint use.

## 6. Unresolved API design decisions

1. **Field-level visibility between users is undefined.** `UserResponse`
   exposes `phone` unconditionally — reasonable for "my own profile," but
   whether another user (e.g. a hiring party viewing a worker's profile)
   should see the same phone number is a privacy policy not defined by
   either diagram. Not invented here; flagged for a future decision once
   auth/visibility rules exist.
2. **Nested vs. flat relationships in responses.** All FK fields in
   response schemas are plain UUIDs (e.g. `JobResponse.hiring_party_id`),
   not embedded objects (e.g. a nested `HiringPartySummary`). Deferred
   because embedding requires deciding what the service/repository layer
   eventually loads and how — premature to lock in before that layer
   exists (explicitly out of scope for this task).
3. **Summary schema field selection is a judgment call.** Which fields
   `WorkerSummary`/`HiringPartySummary`/`JobListResponse` drop versus keep
   is not derived from any diagram — a reasonable first pass, open to
   revision once real list-view UI requirements exist.
4. **`budget`/`expected_wage` non-negativity has no DB-level `CHECK`.**
   The Pydantic layer enforces `>= 0` for both, but the migrated schema
   (Task 4) only has `CHECK` constraints for `payments`/`withdrawals`/
   `workers.experience`/`connections.jobs_completed`. Worth adding matching
   `CHECK` constraints in a future migration for defense-in-depth; not
   done here since this task doesn't touch the database.
5. **`DisputeCreate` is minimal (`job_id` only).** `reason` exists in the
   class diagram but was excluded from the model in Task 3 (`docs/database-design.md`
   §7.8, unconfirmed) — so it isn't available here either. Raising a
   dispute with no reason text is awkward but accurately reflects the
   current data model.
6. **Whether `JobMatchUpdate`/`NotificationUpdate` should be a `PATCH`-style
   fully-optional body or a required single-field "action" body** was
   decided in favor of the latter (required field) since both model a
   specific action (accept/decline, mark read) rather than a general
   partial update — a defensible but non-diagrammed API-shape decision.
7. **How a client identifies "which user" for `WorkerCreate`/
   `HiringPartyCreate`/`MessageCreate.sender_id`/etc.** is deferred to
   auth/routing design in a future task (path parameter vs. authenticated
   session) — these schemas only guarantee the client *can't* spoof
   ownership by putting it in the request body themselves.

---

## Testing

`backend/tests/test_schemas.py` — 35 tests, all passing. Covers, across a
representative set of entities (not exhaustively every field of every
schema): valid input, missing required fields, invalid data types, invalid
values (negative money, out-of-range score, future `dob`, malformed phone),
optional fields, response serialization from real (transient, non-DB)
SQLAlchemy ORM instances, and — explicitly — that `bank_details` and
`qr_code` do not appear in their general response schemas while remaining
available in the internal variants. Several tests also directly verify
`extra="forbid"` rejects ownership/server-controlled fields smuggled into
request bodies (`UserUpdate(phone=...)`, `JobCreate(status=...)`,
`RatingCreate(from_user_id=...)`, etc.).
