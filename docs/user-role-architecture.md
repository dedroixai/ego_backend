# EGO User / Worker / Business Role Architecture

Analyzes whether the existing database design (Tasks 3-9) supports the
product flow described in Task 10: a public dashboard, a single Firebase
account per person, and a Worker/Business mode switch in the Flutter app
that does not require separate accounts or logging out.

**Conclusion up front: the existing design already supports this. No
schema change is required or was made.**

---

## 1. What represents the EGO User?

The `USER` table (`app/models/user.py`) - `user_id` (PK), `phone`,
`language`, `role`, `kyc_status`, `created_at`, `dob`. This is the single
underlying identity Task 10 requires: "A single Firebase account should
represent the underlying EGO user." One `User` row = one person = (once
Task 8's schema gap is resolved) one Firebase account.

## 2. What represents a Worker?

The `WORKER` table (`app/models/worker.py`). Its primary key, `user_id`,
is *also* a foreign key to `USER.user_id` - a "shared-PK" one-to-one
extension (ER diagram: `USER ||--o| WORKER`, optional on the `USER` side).
A `Worker` row existing for a given `user_id` **is** "this user has a
Worker profile" - there is no separate flag anywhere else that means this.

## 3. What represents a Business?

The `HIRING_PARTY` table (`app/models/business.py`), structured
identically to `WORKER` - `user_id` PK+FK to `USER.user_id`
(`USER ||--o| HIRING_PARTY`). A `HiringParty` row existing for a given
`user_id` **is** "this user has a Business profile." ("Business" in Task
10's product language = "HiringParty" in the ER diagram/existing code -
same entity, no renaming was done to the schema or models; this document
uses "Business" and "HiringParty" interchangeably.)

## 4. Can one User have a Worker profile?

Yes - directly supported: create a `Worker` row with `user_id` = that
user's `user_id`. Already implemented (`WorkerService.create_profile`,
Task 7) and exposed via `POST /api/v1/workers/me` (this task).

## 5. Can one User have a Business profile?

Yes, symmetically - `HiringPartyService.create_profile` /
`POST /api/v1/businesses/me`.

## 6. Can a User have both?

**Yes - nothing in the schema prevents it, and Task 10's product flow
requires it.** `WORKER` and `HIRING_PARTY` are two independent tables,
each with their own PK+FK on `user_id`; there is no constraint, trigger,
or `CHECK` anywhere that makes creating one exclude the other.

This resolves an ambiguity flagged as unconfirmed in two earlier tasks
(`docs/database-design.md` Section 7.16's discussion of role exclusivity;
`docs/service-layer.md`'s "whether one User can hold both a Worker and a
HiringParty profile simultaneously is not enforced either way... a
product decision, not a technical one"). **Task 10's product description
is that product decision**: a single account switching between Worker
Mode and Business Mode only makes sense if the same underlying user can
hold both profiles at once, using whichever one is relevant to the
currently-selected mode. Nothing was changed in the schema to make this
true - it was already true; this task just confirms and relies on it
explicitly for the first time.

### A note on `USER.role`

`role` (`String(20)`, `NOT NULL`, values undefined - `docs/database-design.md`
Section 7.3) predates this clarification and was likely originally
intended as a single fixed classifier ("this user is fundamentally a
worker" vs. "fundamentally a business"). That no longer cleanly matches a
user who can hold both profiles and switch freely. **This document does
not resolve what `role` should mean or contain now** - it's flagged here
as worth a future product decision (deprecate it? repurpose it as a
"default/last-used mode" hint? something else?), but resolving it is not
required for this task: none of the authorization logic built here reads
`User.role` at all (see Section 8/9) - **profile *existence* (a `Worker`
and/or `HiringParty` row for the user), not `role`, is what determines
what a user can do.** This sidesteps the undefined-values problem
entirely rather than guessing at it.

## 7. Where should the active application mode be stored, if anywhere?

**Nowhere in the database.** Task 10 is explicit: "The selected mode in
Flutter is primarily a UI/application-state concept. Do NOT automatically
store the selected mode in the database unless the product design
requires it." It doesn't - every protected action re-derives what the
user is allowed to do from the database (does a `Worker`/`HiringParty` row
exist for them) at request time, regardless of whatever mode the Flutter
UI happens to be showing. No `current_mode` column, table, or session
field was added anywhere. See Part 3 of this task / `docs/access-control.md`.

## 8. Which actions require authentication?

Anything that reads or writes data scoped to a specific user: viewing or
editing your own Worker/Business profile (`GET`/`POST`/`PATCH
/api/v1/workers/me` and `/businesses/me`, implemented in this task).
Per Task 10's own examples (not yet implemented - out of scope): applying
for a job, posting a job, managing posted jobs. Authentication is
`get_current_user` (Task 8/9) - verifies the Firebase ID token and resolves
the EGO `User` (currently blocked - see docs/authentication.md, unchanged
by this task).

## 9. Which actions are public?

Per Task 10's product description (not yet implemented - Jobs are out of
scope for this task): browsing jobs, viewing job details, viewing public
business information. No public endpoints were implemented in this task
(there is nothing public to expose yet in the User/Worker/Business
vertical slices, which are inherently "manage your own profile" and thus
always require authentication) - see `docs/access-control.md` for the
complete, accurate table of what actually exists today.

---

## Schema change assessment

Per this task's explicit instruction: schema changes are only made if the
existing design *cannot* support the required architecture, and any such
need must be reported, not silently implemented.

**No schema change was necessary or made.** The `USER`/`WORKER`/
`HIRING_PARTY` structure already supports: one identity, zero-or-one
Worker profile, zero-or-one Business profile, both simultaneously, and an
application-layer (not database-layer) mode concept. The one open
item (`User.role`'s meaning, Section 6 above) is a **future product/data
clarity decision**, not a blocker - authorization in this task does not
depend on it.
