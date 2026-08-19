# EGO Flutter Business Applicant Management (Task 19)

The Business-side applicant review flow that completes the core Worker ↔
Business marketplace interaction. Extends
`docs/flutter-business-flow.md` (Task 18 - My Jobs/Job Management) and
`docs/flutter-worker-flow.md` (Task 17 - the Worker's Apply flow, whose
`ApplyController`/`myApplicationsProvider` this task reuses and extends).
Matching, AI ranking, notifications, chat, and payments are explicitly
out of scope - separate future tasks.

---

## The complete flow

```
Business Mode -> My Jobs -> Job -> Job Management -> "View applicants"
      |
      v
Applicants (/business/jobs/:jobId/applications - GET /jobs/{jobId}/applications)
      |
      v
Application (/business/applications/:applicationId - GET /applications/{id})
      |
      v
Accept / Reject (confirm -> PATCH /applications/{id})
      |
      v
Worker opens My Applications (GET /applications/me) -> sees the new status
```

Every step communicates through the existing layered architecture -
`Widget -> Controller (Riverpod) -> Repository -> ApiClient -> FastAPI` -
no widget calls a repository or the API client directly.

---

## Step 1 finding: every application endpoint already existed

Unlike Task 18 (which found two missing routes), re-inspecting the actual
backend source (`app/api/v1/endpoints/jobs.py`,
`app/api/v1/endpoints/applications.py`) confirmed every endpoint this task
needed was already implemented, tested, and documented
(`docs/application-api.md`, `docs/access-control.md`) since backend Task
12: `GET /jobs/{job_id}/applications`, `GET/PATCH /applications/{id}`,
`GET /applications/me`. No new route was needed for any of the core
navigation.

## One real gap found and fixed: worker info in applicant responses

`JobMatchResponse` (what those endpoints returned) has only
`match_id`/`job_id`/`worker_id`/`match_score`/`status` - `worker_id` is an
opaque UUID, and there was no endpoint at all for a business to look up a
worker's profile by ID (only `GET /workers/me`, self-only). Step 4
explicitly requires showing the applicant's name and profile info, which
was impossible with the existing API surface.

Confirmed with the user before implementing (three options presented: embed
a worker summary in the existing application responses, add a standalone
`GET /workers/{id}/summary` endpoint with a new authorization rule, or skip
showing worker info entirely). **Chose the first, minimal option**:

- `JobMatchWithWorkerResponse` (`backend/app/schemas/job_match.py`) - the
  same fields as `JobMatchResponse` plus a nested `worker: WorkerSummary`.
  Reuses the existing, previously-unwired `WorkerSummary` schema (name,
  skills, rating, availability, verified badge - no bank details, no
  sensitive fields) rather than inventing a new one.
- `GET /jobs/{job_id}/applications` and `GET /applications/{id}` now
  return this enriched shape. **No new authorization rule was introduced** -
  both endpoints already required "business owns this job" /
  "worker or owning business" before this field existed; embedding
  `worker` just returns more of what the caller was already allowed to see.
- Implementation: `JobMatch.worker` already existed as a SQLAlchemy
  relationship (`app/models/job_match.py`) but was never eager-loaded, so
  `AsyncSession` couldn't read it without a `MissingGreenlet` error.
  `JobMatchRepository.get_by_id`/`list_by_job` now eager-load it via
  `selectinload` (one extra batched query, not N+1) - every other existing
  caller of those two methods is unaffected, since `JobMatchResponse` has
  no `worker` field to accidentally leak it through.

Backend tests: 2 new tests verify the enriched shape and confirm
`bank_details` never appears.

---

## Applicants (`/business/jobs/:jobId/applications`)

`lib/features/business/applicants_screen.dart`, backed by
`applicantsProvider(jobId)` (`FutureProvider.family`, same shape as
Task 17's `jobDetailsProvider`) -> `ApplicationRepository.listApplicationsForJob()`
-> `GET /jobs/{jobId}/applications`.

Reached from a new "View applicants" button on the Job Management screen
(Task 18). Business authorization is enforced entirely server-side (Step
3: "Do not rely only on Flutter UI restrictions") - a non-owner reaching
this route (e.g. a stale/guessed link) gets a real `403` from the backend,
which the existing centralized error mapper already turns into a clean
"You do not have permission to do that." `ErrorState` - no separate
client-side ownership pre-check duplicates that here (unlike Job
Management's client-side check, which exists because that screen also
needs to decide which lifecycle buttons to show; this screen has no such
extra decision to make).

`ApplicantCard` (`lib/widgets/cards/applicant_card.dart`) shows only real
`WorkerSummary` fields - name, skills, rating, verified badge - and the
application's real status. No `worker_id`/`match_id` (opaque UUIDs), no
invented "applied date" (`JobMatchResponse` has no such field - inventing
one would violate this project's standing "do not invent fields" rule).

Full state coverage: loading, empty ("No applications yet."), populated,
error+retry - the same `RefreshIndicator` + `ListView.separated` pattern
as every other list screen in this app.

## Application list filtering (Step 11)

**Not implemented.** `GET /jobs/{job_id}/applications`'s actual signature
(`limit`/`offset` only, no `status` query parameter) has no backend
support for status filtering - Step 11 only asks for filters "if the
backend supports" them, and any filter added here would have to be a
purely client-side one Step 11 explicitly forbids ("Any sensitive
filtering must remain backend-controlled").

---

## Application details (`/business/applications/:applicationId`)

`lib/features/business/application_details_screen.dart`, backed by
`applicationDetailsProvider(applicationId)` ->
`ApplicationRepository.getApplication()` -> `GET /applications/{id}`.

This endpoint is shared (worker or owning business, per
`docs/access-control.md`) - the response is always worker-enriched now,
which is harmless when the viewer is the applicant themselves (it's just
their own summary). This app only ever links here from the Business
Applicants list, so authorization is - same as Applicants - handled
entirely by the existing centralized error display, not a redundant
client-side check.

Shows the worker's skills, availability, and rating (whichever
`WorkerSummary` fields are present), the application's real status, and -
only while `status == "pending"` - Accept/Reject actions.

---

## Application status vocabulary (Step 6 - inspected, not assumed)

Read directly from `docs/application-api.md` /
`JobMatchService`'s `_BUSINESS_TRANSITIONS`/`_WORKER_TRANSITIONS`
(`backend/app/services/job_match_service.py`) - the actual adopted (still
product-provisional) vocabulary, not the `PENDING`/`ACCEPTED`/`REJECTED`
example the task prompt itself warned not to assume:

```
pending -> accepted   (Business only)
pending -> rejected   (Business only)
pending -> withdrawn  (Worker only)
accepted/rejected/withdrawn -> (nothing - all three are terminal)
```

`lib/models/application.dart`'s existing `ApplicationStatus` constants
(`pending`/`accepted`/`rejected`/`withdrawn`, unchanged since Task 14)
already matched this exactly - no model change was needed. The
Application Details screen only ever shows Accept/Reject when
`status == pending`; once accepted or rejected, both buttons disappear
(nothing here invents a way out of a terminal state, matching the
backend's own deliberately conservative choice).

---

## Accept / Reject (Steps 7-9)

```
Accept/Reject button -> confirmation dialog -> ReviewApplicationController.review()
    -> ApplicationRepository.reviewApplication() -> ApiClient
    -> PATCH /api/v1/applications/{id} -> FastAPI
```

`lib/features/business/review_application_controller.dart` - the same
established `AsyncNotifier<void>` action-controller shape as
`JobStatusController`/`ApplyController` (Tasks 17-18). Only ever called
with `ApplicationStatus.accepted`/`.rejected` - the only two values the
backend's business transition table allows; an already-terminal
application still gets a real `409` here (see `docs/application-api.md`),
this UI just never offers the buttons once accepted/rejected.

### Confirmation (Step 8)

A plain `AlertDialog` - "Accept applicant?" / "Reject applicant?", each
with its own concise body naming the worker, Cancel and a confirm action.
No confirmation dialog anywhere else in this task's flow (Step 8:
"Do not create confirmation dialogs for every harmless navigation
action") - navigating to Applicants/Application Details is just
navigation, not a state change.

### Loading/error states (Step 9)

While a review request is in flight: both Accept and Reject are disabled
(`AppPrimaryButton`'s existing `isLoading` spinner behavior for Accept;
`OutlinedButton.onPressed: null` for Reject) - verified by a widget test
that taps Accept once, confirms both buttons are unusable, then resolves
the request and confirms only one `reviewApplication` call was ever made.

On success: invalidates both `applicantsProvider(jobId)` and
`applicationDetailsProvider(applicationId)` so the new status is visible
immediately, matching the existing "refresh from the source of truth,
never fabricate the new state locally" discipline
(`ApplyController`/`CreateJobController`, Tasks 17-18) - a failed request
never shows a fake "accepted" state; the screen stays exactly as it was,
with a clean error message and both buttons usable again.

---

## Worker-side status synchronization (Steps 10, 14)

**No new notification system** - Step 10's own instruction: "The MVP can
simply retrieve the latest application status from the backend."

A real gap was found and fixed here: `MyApplicationsScreen`
(`lib/features/applications/my_applications_screen.dart`) was a plain
`ConsumerWidget` watching a normally-cached `myApplicationsProvider` -
re-entering the screen after a Business reviewed an application
elsewhere would keep showing the stale cached list, since nothing
triggered a re-fetch. Fixed by converting it to a `ConsumerStatefulWidget`
that calls `myApplicationsProvider.notifier.refresh()` (post-frame, since
Riverpod disallows touching provider state synchronously during
`initState`/`build`) every time the screen is newly mounted - "The Worker
should NOT need to manually refresh" is satisfied by re-fetching on
entry, not by requiring a manual pull-to-refresh gesture (which still
also works, unchanged).

Verified end to end, at both layers:
- **Backend** (`backend/tests/test_applications_api.py`,
  `test_end_to_end_business_reviews_worker_application`): a single test
  chains the real journey - business creates a job, worker applies,
  business lists applicants, business views the application, business
  accepts, **worker re-fetches `GET /applications/me` and sees
  `"accepted"`** - against the real disposable Postgres, with a final
  direct database-row check (not just API response bodies).
- **Flutter** (`test/features/applications/my_applications_screen_test.dart`,
  case 17): simulates a Business review happening between two visits to
  My Applications and confirms the status shown updates on re-entry with
  no manual refresh gesture.

---

## Navigation (Step 15)

```
Business:  Dashboard -> My Jobs -> Job -> Job Management -> "View applicants"
           -> Applicants -> tap applicant -> Application Details -> Accept/Reject
Worker:    Dashboard -> My Applications -> (status visible directly in the list)
```

Every new navigation uses `.push()`, not `.go()` - Applicants and
Application Details are both genuine drill-downs from their parent list
(the Task 17 lesson: `.go()` replaces the whole stack and breaks the
back button/AppBar back arrow for drill-down navigation). No duplicate
screens were created: the Worker side reuses `MyApplicationsScreen`'s
existing status chip (Task 17) rather than adding a separate Worker
"Application Details" screen - tapping a `ApplicationCard` still opens
the real Job Details screen, exactly as before; the status is already
visible in the list itself without an extra tap.

`RoutePaths.protectedPrefixes` gained a second entry,
`/business/applications/` (alongside the existing `/business/jobs/`), so
`/business/applications/:applicationId` is redirect-and-return protected
the same way every other business-management route is.

---

## Network/error behavior (Step 13)

All of it reuses the centralized `lib/core/network/error_mapper.dart` and
`lib/core/errors/app_exception.dart` - no new per-endpoint error handling
was written.

| Condition | Handling |
|---|---|
| `401` | Same stale-local-session fix applied consistently across the Business flow since Task 18 - a submission-time `401` forces a real local sign-out before redirecting to sign-in, applied here to the review action too. |
| `403` | Generic "You do not have permission to do that." - covers both a non-owner business viewing applicants/an application, and (defense in depth, backend-enforced) a worker attempting the business-only endpoint. |
| `404` | Application Details: a distinct "This application could not be found." state, matching Job Details' (Task 17) established pattern. |
| `409` | An invalid/already-terminal review transition - the backend's own specific message (e.g. "Cannot transition application from 'rejected' to 'accepted'.") shown via `SnackBar`, verified by a widget test. |
| `422` | Generic sanitized message (e.g. an unexpected field on the review body) - pre-empted in practice by the app never sending anything but `{"status": "accepted"|"rejected"}`. |
| `500` / timeout / no internet | `ServerException`/`TimeoutAppException`/`NetworkException`'s existing clean messages. |

---

## State management

Still exclusively Riverpod. New providers/controllers this task, all
following the exact patterns already established:

- `applicantsProvider` - `FutureProvider.family<List<ApplicantApplication>, String>`
  (`lib/features/business/applicants_controller.dart`), same shape as
  Task 17's `jobDetailsProvider`.
- `applicationDetailsProvider` - `FutureProvider.family<ApplicantApplication, String>`
  (`lib/features/business/application_details_controller.dart`).
- `reviewApplicationControllerProvider` - `AsyncNotifier<void>`
  (`lib/features/business/review_application_controller.dart`), the same
  shape as `JobStatusController`/`ApplyController`.

New models: `WorkerSummary` (`lib/models/worker_summary.dart`, mirrors
the backend schema of the same name) and `ApplicantApplication`
(`lib/models/applicant_application.dart`, composition - not inheritance -
of the existing `Application` plus a `WorkerSummary`, since
`Application.fromJson` already parses every shared field from the same
JSON object `JobMatchWithWorkerResponse` returns).

---

## Tests

17 widget test cases across three files - Applicant list (6,
`test/features/business/applicants_screen_test.dart`), Application
details + Accept/Reject (10,
`test/features/business/application_details_screen_test.dart`), Worker
sync (1, appended to the existing
`test/features/applications/my_applications_screen_test.dart`) - all
reaching their screen the real way a user would (sign in -> Business mode
-> My Jobs -> job -> View applicants -> ...), exercising the real
`Widget -> Controller -> Repository -> ApiClient` chain against mocked
`*ApiService`s.

Backend: 5 new tests in `backend/tests/test_applications_api.py` - the
enriched-response shape (2), a Worker-cannot-reach-the-business-endpoint
security test (1), a reject-persists-correctly test (1) mirroring the
existing accept test (now itself extended with a direct database-row
check), and the full end-to-end journey test described above (1). Full
backend suite: **168/168 passing**. Full Flutter suite: **122 test groups
passing** (the 3 new live-backend integration tests below skip without
`EGO_API_BASE_URL`, as designed).

---

## Manual and real-API verification

No Android/iOS toolchain in this sandbox (unchanged constraint, every
prior task). Substituted with `flutter analyze` (clean) plus a real
disposable-Postgres-backed FastAPI instance, exercised two ways:

- `test/integration/backend_connectivity_test.dart` gained 3 new live
  tests (real `ApiClient`, real HTTP, real running server, no mocks)
  confirming `GET /jobs/{id}/applications`, `GET /applications/{id}`, and
  `PATCH /applications/{id}` all genuinely require authentication - all
  pass against the live server.
- `curl` against the same live server confirmed the same three routes
  return `401` with no token, and that route registration didn't regress
  `GET /jobs/{id}` itself.

**Full real-Firebase-account manual testing (Step 17's literal two-device
recipe) could not be performed** - the same pre-existing, previously
documented gap blocks it: `users.firebase_uid` doesn't exist, so
`get_current_user` unconditionally returns `501` for any real Firebase
token, on every task since it was first found. The backend end-to-end
test (`test_end_to_end_business_reviews_worker_application`) is the
closest faithful substitute available in this environment - it drives
the exact same nine-step journey Step 17 describes, through real HTTP
requests against a real Postgres database, using the established
dependency-override substitute for a real Firebase-authenticated request
(the same substitute every prior task's backend verification has used).
Not silently worked around; not claimed as equivalent to real two-account
testing.

---

## Out of scope (unchanged from the task instructions)

AI matching, applicant ranking, recommendation, notifications, Firebase
Cloud Messaging, chat, payments, KYC, Firebase Storage, Analytics,
Crashlytics, Redis, Celery, and any admin dashboard.
