# EGO Flutter Business Profile → Job Management Flow (Task 18)

The complete Business-side profile and job-management flow. Extends
`docs/flutter-dashboard.md` (Task 16 - dashboard/mode switch) and
`docs/flutter-worker-flow.md` (Task 17 - the Worker-side equivalent,
whose patterns this task reuses throughout); read those first. Applicant
Management, application review, and Accept/Reject are explicitly out of
scope - separate future tasks.

---

## The complete flow

```
Dashboard (Business mode)
      |
      v
Business Profile (/business/profile - GET/POST/PATCH /api/v1/businesses/me)
      |
      v
My Jobs (/business/jobs - GET /api/v1/jobs/me)
      |
      +-----------------------------+
      |                             |
      v                             v
Create Job                   Job Management (/business/jobs/:id)
(/business/jobs/create              |
 - POST /api/v1/jobs)               +-- Edit (/business/jobs/:id/edit - PATCH)
      |                             |
      v                             +-- Change status (PATCH, backend-exact transitions only)
Job Management (new job)
```

Every step communicates through the existing layered architecture -
`Widget → Controller (Riverpod) → Repository → ApiClient → FastAPI` - no
widget calls a repository or the API client directly (Step 1/8, unchanged
from every prior task).

---

## Backend gaps found and fixed (Step 1)

Re-inspecting the actual backend (not assuming it matched Task 17's
worker-side endpoints) surfaced two missing routes. Both were
service/repository-layer-complete but had **zero HTTP exposure** - the
same "written but never wired to a route" situation Task 17 never hit,
because the worker-side endpoints it needed already existed. Both were
confirmed with the user before implementing, and both are minimal,
read-scoped additions - no new business logic invented.

### 1. `GET /api/v1/jobs/me` (business-only "My Jobs")

Step 8 requires "ONLY the authenticated business's own jobs... via a
proper backend-authorized endpoint. Do NOT retrieve every job and filter
them locally." No such endpoint existed - the public `GET /api/v1/jobs`
defaults to `status=open` and has no per-business filter, so it cannot
show a business its own drafts/closed jobs, and filtering the public list
client-side would violate Step 8 outright (any other business's open jobs
would leak into "My Jobs" too).

`JobService.list_by_hiring_party(business_id)` already existed
(backend Task 7) but had no route. Added `GET /api/v1/jobs/me` in
`backend/app/api/v1/endpoints/jobs.py`, registered **before**
`GET /jobs/{job_id}` - FastAPI/Starlette match routes in registration
order, and a `{job_id}: uuid.UUID` route registered first would have
caught `/jobs/me` and failed UUID parsing with a `422`. Business-only
(`get_current_business` dependency, same `403` semantics as every other
business-scoped endpoint); returns every status, not just `open` - proven
by a dedicated backend test that seeds a draft and a closed job for the
signed-in business plus an open job for a *different* business, and
asserts only the two owned jobs (including the non-open ones) come back.

### 2. `GET /api/v1/job-categories` (public, read-only)

`JobCreate` (`backend/app/schemas/job.py`) requires a real `category_id`
(a UUID), and there was no way for a client to discover which categories
exist - the Create Job form would otherwise have to ask a business to
type or guess a raw UUID, which the task explicitly forbids inventing
around. `JobCategoryService.list_categories()` already existed (backend
Task 7) with zero route exposure - the identical situation to gap 1.
Added `GET /api/v1/job-categories`, public and read-only (categories are
shared reference data, same treatment as the public job listing); no
`POST`/`PATCH`/`DELETE` - `JobCategoryService`'s own docstring already
flags category management as Admin-only and deferred, so adding a
write endpoint here would invent authorization the design doesn't define.

Both additions have backend integration tests
(`backend/tests/test_jobs_api.py`, `backend/tests/test_job_categories_api.py`)
and the full backend suite (163 tests) passes with them in place.

---

## Business Profile (`/business/profile`)

`lib/features/business/business_profile_screen.dart`, backed by the
EXISTING `businessProfileStatusProvider`
(`lib/features/business/business_profile_status_controller.dart`, built
in Task 16 - not duplicated). Four real states (Step 3):

| State | Rendering |
|---|---|
| Loading | `LoadingIndicator` |
| No profile (`404`) | `_BusinessProfileForm` in **create** mode - a profile is never auto-created (there's no backend auto-creation to defer to either: `POST /businesses/me` is always an explicit action) |
| Found | `_BusinessProfileView` (read-only) + "Edit profile", which swaps in the same form pre-populated |
| Error | `ErrorState` with the real message + retry |

Fields are exactly `HiringPartyResponse`'s writable subset -
`business_name`/`address` only. `account_type` is fixed to `"business"`
in `BusinessProfileFormController.create`, not a form field - no other
value has ever been established anywhere in this project. Never shown:
Firebase UID, `user_id`, `verified_badge` internals, `created_at`, or any
other ownership/internal field - `Business` (`lib/models/business.dart`)
mirrors `HiringPartyResponse` exactly and simply has no such field to
accidentally render.

```
Form -> BusinessProfileFormController.create()/.updateProfile()
    -> BusinessRepository.createMyProfile()/.updateMyProfile()
    -> ApiClient -> POST/PATCH /api/v1/businesses/me -> FastAPI
```

On success, refreshes `businessProfileStatusProvider` so the profile
screen and the dashboard's `BusinessCapabilitiesSection` (same provider)
both reflect the change without a second manual fetch.

### Business logo / profile image (Task 20)

The profile view includes a tappable avatar (`ProfileAvatarPicker`) for
the business's logo/profile image - pick, validate, upload to Firebase
Storage, then save the resulting download URL via the SAME
`PATCH /api/v1/businesses/me` used for every other field above (no
separate endpoint). Shares the exact same `StorageService`/architecture
Worker Profile uses (`docs/storage-architecture.md` has the full path
structure, validation rules, security rules, and error handling - not
duplicated here). `BusinessProfileImageController`
(`lib/features/business/business_profile_image_controller.dart`) is the
one Business-specific piece - a thin action controller, same shape as
`BusinessProfileFormController`, that calls `StorageService` then
`BusinessRepository.updateMyProfile(profileImageUrl: ...)`.

---

## Create Job (`/business/jobs/create`)

`lib/features/business/create_job_screen.dart` +
`create_job_controller.dart`. Built only from `JobCreate`'s actual fields
(`backend/app/schemas/job.py`): `category_id` (dropdown, populated from
the new `jobCategoriesProvider`), `title`, `description`, `budget`,
`location`, `duration` (optional). **No `status` field** - every new job
starts as `draft` server-side; the form never sets or offers one.

### Business-profile-required check (mirrors Task 17 Step 6)

Before rendering the form at all, the screen checks
`businessProfileStatusProvider`. A missing profile shows "You need a
business profile before you can post a job." with a button to
`/business/profile`, instead of letting the user fill out the whole form
and then hit a `403` on submit - the same "don't blind submit-and-fail"
principle Task 17 established for the Worker Apply flow, applied here
too even though Task 18 didn't restate it explicitly.

### Submission

```
Create job -> CreateJobController.submit() -> JobRepository.createJob()
    -> ApiClient -> POST /api/v1/jobs -> FastAPI
```

No `hiring_party_id` is ever passed - the backend derives the owning
business from the authenticated user. On success: refreshes both
`myJobsProvider` (so the new job appears in My Jobs immediately) and
`jobListProvider` (so it also appears in the public listing once
published), shows a "Job created as a draft" confirmation, and navigates
straight to that job's Job Management screen
(`context.pushReplacement` - replacing Create Job in the stack, since
"go back" from here should return to My Jobs, not to an empty form).

### States (Step 6/7)

Validation errors (empty/over-length fields, matching the backend's own
`min_length`/`max_length` constraints exactly), disabled-while-submitting
(prevents duplicate submissions - verified: the button's `onPressed` is
`null` and only one `createJob` call is ever recorded even if tapped
again), and server errors (`AppException.message` via `SnackBar`, form
state preserved - nothing is lost on failure).

---

## My Jobs (`/business/jobs`)

`lib/features/business/my_jobs_screen.dart` +
`my_jobs_controller.dart`, backed by `GET /api/v1/jobs/me` (the new
endpoint above) via `JobRepository.listMyJobs()`. Shows **every** status
- draft, open, and closed - not just `open`, which is exactly what
distinguishes this from the public job list and is proven by a dedicated
widget test (case 15) that seeds a draft and a closed job and asserts
both render.

Uses `BusinessJobCard` (`lib/widgets/cards/business_job_card.dart`), a
Business-mode variant of the public `JobCard` (Task 16) with status as
the most prominent element (color-coded chip: open=success,
closed=neutral, draft/other=warning) - a business cares whether a
listing is live more than a browsing worker does. Deliberately shows no
application count: `JobListResponse` has no such field, and aggregating
one would be Applicant Management, out of scope here.

A `FloatingActionButton.extended` ("Create job") is the entry point to
Create Job - not a second dashboard nav card, since that would just
duplicate this one destination.

Full state coverage: loading, empty ("You haven't posted any jobs
yet..."), populated, error+retry - same `RefreshIndicator` +
`ListView.separated` pattern as every other list screen in this app.

Tapping a card uses `context.push()`, not `.go()` - the Task 17
drill-down lesson (List → Detail needs something to pop, or the back
button/AppBar back arrow doesn't work) applied here from the start.

---

## Job Management (`/business/jobs/:jobId`)

`lib/features/business/job_management_screen.dart`. Reuses the EXISTING
`jobDetailsProvider(jobId)` (Task 17) for the underlying data -
`GET /api/v1/jobs/{id}` is public and already returns every field this
screen needs, regardless of the job's status, so no new fetch was
needed.

### Ownership check (Step 12)

The router protects `/business/jobs/*` for "signed in", not "signed in
as the business that owns job X" - a static redirect table can't express
per-resource ownership. So this screen performs the check itself,
client-side: compares `job.hiringPartyId` against the current business's
`userId` (from the already-cached `businessProfileStatusProvider`). A
mismatch shows a clean "You don't have permission to manage this job."
message - not just hiding the Edit/status buttons, and no internal detail
leaked (no IDs, no "expected X got Y").

**This is a UX guard only, never the security boundary** - exactly like
`app_router.dart`'s own redirect logic. A `PATCH` from a non-owner still
gets a real `403` from the backend regardless of what this screen shows;
the client-side check exists purely so a legitimate non-owner (who could
reach this URL by, e.g., guessing another business's job ID) sees a
clean message instead of a confusing state or a raw backend error.

### Job lifecycle UI (Step 13 - inspected, not assumed)

The backend's actual transition table, read directly from
`JobService._VALID_TRANSITIONS` (`backend/app/services/job_service.py`):

```python
{"draft": {"open", "closed"}, "open": {"closed"}, "closed": set()}
```

This is **not** the naive `draft → open → closed` reading Step 13 warns
against - `open` can only ever go to `closed`, never back to `draft`, and
`closed` is terminal (no reopening). `job_management_screen.dart` encodes
this exact table (`_validTransitions`) and only ever renders buttons for
the transitions valid from the job's *current* status:

| Current status | Buttons shown |
|---|---|
| `draft` | "Publish (Open)", "Close job" |
| `open` | "Close job" only |
| `closed` | none (terminal) |

Transitions go through a new `JobStatusController`
(`lib/features/business/job_status_controller.dart`, `AsyncNotifier<void>`,
the same shape as every other action controller in this app) →
`JobRepository.updateJob(jobId, status: ...)` (already existed, Task 14 -
no new repository method needed) → `PATCH /api/v1/jobs/{id}`. The backend
remains the actual authority - an attempted invalid transition still gets
a real `409`/`422` from the backend, this UI just never offers the button
for one in the first place.

### Edit Job (`/business/jobs/:jobId/edit`)

`lib/features/business/edit_job_screen.dart` +
`edit_job_controller.dart`. Same field set and validation as Create Job
(same `JobUpdate` schema), pre-populated from the job's current values
(fetched via the same `jobDetailsProvider(jobId)`). Submits via
`PATCH /api/v1/jobs/{id}` (content fields only, no `status` - lifecycle
transitions stay a separate action, matching Step 10/13 treating "Edit"
and "Change Status" as distinct UI actions). Ownership is verified
server-side on submit, same as everywhere else - a non-owner's edit still
gets a real backend `403`.

---

## Business navigation (Steps 14-15)

`DashboardBottomNav`'s Business-mode destinations (Home / My Jobs /
Profile, Task 16) and `BusinessCapabilitiesSection`'s dashboard nav cards
now point at real screens - the `/business/profile` and `/business/jobs`
placeholders they used to route to are gone. No new fake destinations
were added: "Post a job" isn't a separate dashboard entry, since My Jobs
already has that action (its FAB); there is still no Applicant Management
entry anywhere, matching this task's explicit scope boundary.

Auth-aware behavior:
- **Redirect-and-return**: `RoutePaths.protectedPaths` gained
  `businessProfile`/`businessJobs`; a new `RoutePaths.protectedPrefixes`
  (`['/business/jobs/']`) was added and wired into `app_router.dart`'s
  redirect logic (`isProtected = protectedPaths.contains(...) ||
  protectedPrefixes.any((p) => targetPath.startsWith(p))`) because the
  dynamic-segment routes (`/business/jobs/:jobId`,
  `/business/jobs/:jobId/edit`, `/business/jobs/create`) can't be
  exact-string-matched by the existing `protectedPaths` list.
- **Guided to profile creation**: both the dashboard
  (`BusinessCapabilitiesSection`, Task 16, unchanged) and Create Job
  (new, this task) show a "set up your business profile" prompt rather
  than a dead-end or a doomed `403` submission.

---

## Network/error behavior (Step 16)

All of it reuses the centralized `lib/core/network/error_mapper.dart`
and `lib/core/errors/app_exception.dart` (Task 14) - no new
per-endpoint error handling was written.

| Condition | Handling |
|---|---|
| `401` | A real gap from Task 17 (session looks locally "signed in" but the backend rejects the token) applies equally to every write action in this task - Business Profile save, Create Job, Edit Job, and status transitions all now force a real local `AuthRepository.signOut()` before redirecting to sign-in (with a return path), exactly like `ApplyButton`'s Task 17 fix. Applied consistently across all four controllers during this task's own Step 16 audit, not left as a one-off. |
| `403` | Generic "You do not have permission to do that." - the specific "no Business profile" case (Create Job) and "wrong owner" case (Job Management) are both handled proactively and separately, before the action is even attempted. |
| `404` | Job Management/Edit Job: `AppException.message` ("Not found.") via the same not-found handling Job Details established (Task 17). |
| `409`/`422` | Generic sanitized message via `SnackBar`/`ErrorState` - an invalid lifecycle transition (Step 13) would surface here if the backend table above changes without this UI being updated. |
| `500` / timeout / no internet | `ServerException`/`TimeoutAppException`/`NetworkException`'s existing clean messages. |

---

## State management

Still exclusively Riverpod (no new library). New providers/controllers
this task, all following the exact patterns already established:

- `jobCategoriesProvider` - plain `FutureProvider<List<JobCategory>>`
  (`lib/features/business/job_categories_provider.dart`) - shared,
  public reference data, nothing to mutate.
- `myJobsProvider` - `AsyncNotifier<List<Job>>`
  (`lib/features/business/my_jobs_controller.dart`), the same shape as
  Task 16's `jobListProvider`.
- `businessProfileFormControllerProvider`,
  `createJobControllerProvider`, `editJobControllerProvider`,
  `jobStatusControllerProvider` - all plain `AsyncNotifier<void>` action
  controllers, the same shape as `SignInController`/`ApplyController`
  (Tasks 15/17).

All live in `lib/features/business/`, not `core/providers.dart` -
consistent with `docs/flutter-architecture.md`'s rule: DI/config wiring
lives in `core/`, mutable feature state lives next to the screen that
uses it. `businessProfileStatusProvider` and `jobDetailsProvider` are
reused as-is from Tasks 16/17 - not duplicated.

---

## Tests

22 widget test cases across four files
(`test/features/business/{business_profile,create_job,my_jobs,job_management}_screen_test.dart`),
all reaching their screen the real way a user would (sign in → switch to
Business mode → navigate), exercising the real
`Widget → Controller → Repository → ApiClient` chain against mocked
`*ApiService`s, not the screens in isolation - same testing philosophy as
Tasks 16/17.

A real testing pitfall found and fixed during this task: `pumpAndSettle()`
called while an intentionally-unresolved `Completer`-backed fetch is in
flight times out, because the loading state's indeterminate
`CircularProgressIndicator`/`LinearProgressIndicator` animates forever
and never "settles". Every loading-state test in this task instead uses
bounded `pump()` calls until the assertion, then resolves the completer
and calls `pumpAndSettle()` only after.

Backend: 4 new tests for `GET /jobs/me`, 2 new tests for
`GET /job-categories` - full backend suite (163 tests) passes.

---

## Manual and real-API verification

No Android/iOS toolchain is available in this sandbox (carried over from
every prior task) - substituted with `flutter analyze` (clean across all
new/changed files) and `flutter test` (full suite green) plus, where
useful, a `flutter build web` + serve check. Backend endpoints were
exercised against a real disposable local Postgres (never production
Supabase), not just unit-tested in isolation. Both new backend routes
remain blocked end-to-end against a real Firebase-authenticated request
by the same pre-existing, previously-documented gap: the `users` table
has no `firebase_uid` column, so `get_current_user` (and everything
downstream, including `get_current_business`) unconditionally returns
`501` - this is not new to this task and was not silently worked around.

---

## Out of scope (unchanged from the task instructions)

Applicant Management, application review, Accept/Reject, AI matching,
notifications, chat, payments, Firebase Storage, Analytics, Crashlytics,
Redis, Celery, and any admin dashboard.
