# EGO Flutter Worker Discovery → Application Flow (Task 17)

The complete Worker-side job discovery and application flow. Extends
`docs/flutter-dashboard.md` (Task 16 - dashboard/mode switch) and
`docs/flutter-authentication.md` (Task 15 - auth state/flows); read those
first. Business Job Posting and Applicant Management are explicitly out
of scope - separate tasks.

---

## The complete flow

```
Dashboard (Worker mode)
      |
      v
Browse Jobs (JobsScreen / dashboard preview - GET /api/v1/jobs, public)
      |
      v
Job Details (/jobs/:id - GET /api/v1/jobs/{id}, public)
      |
      v
Apply button
      |
      +-- not signed in -----> Sign in / Register -----> back to THIS job
      |
      +-- signed in, no Worker profile -----> Worker profile setup -----> back to THIS job
      |
      +-- signed in, has Worker profile, already applied -----> disabled, shows real status
      |
      v
Apply (POST /api/v1/jobs/{id}/applications)
      |
      +-- 409 (duplicate) -----> friendly message, button resets to Apply
      |
      v
Application submitted successfully
      |
      v
My Applications (/applications - GET /api/v1/applications/me)
```

Every step communicates through the existing layered architecture -
`Widget → Controller (Riverpod) → Repository → ApiClient → FastAPI` - no
widget calls a repository or the API client directly (Step 1/8).

---

## Job Details (`/jobs/:jobId`)

`lib/features/jobs/job_details_screen.dart`, backed by
`jobDetailsProvider(jobId)` (`lib/features/jobs/job_details_controller.dart` -
a `FutureProvider.family<Job, String>`), which calls the EXISTING
`JobRepository.getJob()` (Task 14) - no new repository method needed.

Public - no sign-in required, reachable from both the dashboard's job
preview and the full `/jobs` list (Task 16), and now via a real `.push()`
navigation (see "Navigation" below).

Shows every field `JobResponse` actually returns and that's useful to a
worker: title, description, location, budget, duration (if present),
status, posted date. Does **not** show `category_id`/`hiring_party_id`
(opaque UUIDs) or any business-identifying field, because `JobResponse`
doesn't return one - not a choice to hide something, there is nothing
more to show (`lib/models/job.dart`).

### States (Step 4)

| State | Rendering |
|---|---|
| Loading | `LoadingIndicator` |
| Success | Full job content + `ApplyButton` |
| Not found (`404`) | A distinct "This job could not be found." empty state - never a generic error, never a raw exception, and never offers a pointless "Try again" (retrying a 404 just 404s again) |
| Any other error | `ErrorState` with the real `AppException.message` and a "Try again" that calls `ref.invalidate(jobDetailsProvider(jobId))` |

---

## The Apply button (`lib/features/applications/apply_button.dart`)

A single widget that derives exactly one of several real,
backend-grounded states, in priority order - never an invented status:

1. **Job not open** (`job.status != JobStatus.open`) → disabled
   "Applications closed".
2. **Not signed in** → enabled "Apply for this job"; tapping navigates to
   `/sign-in?redirect=/jobs/:id` (Step 6) - the existing `SignInScreen`
   (Task 15) already knows how to return to an arbitrary `redirectPath`
   on success, so no new sign-in logic was needed, only passing the right
   path.
3. **Signed in, no Worker profile** (`WorkerProfileStatusController` -
   reused as-is from Task 16, not duplicated) → enabled "Set up worker
   profile to apply"; tapping navigates to
   `/worker/profile?redirect=/jobs/:id` (Step 7/14) instead of
   submitting - the real Worker Profile setup screen is a future task,
   but the redirect-and-return plumbing is already wired for it, mirroring
   `SignInScreen`/`RegisterScreen`'s existing pattern exactly.
4. **Already has an application for this job** (checked against
   `myApplicationsProvider`, `lib/features/applications/my_applications_controller.dart` -
   any status, not just pending: the backend's own duplicate check
   doesn't filter by status either, so neither does this) → disabled,
   labeled with the real status ("Applied" / "Application accepted" /
   "Application not accepted" / "Application withdrawn").
5. **Otherwise** → enabled "Apply for this job"; tapping submits.

**Submission in progress** → always disabled with a spinner (Step 17),
regardless of the above - `ApplyController`'s `AsyncLoading` state is
checked first in `ApplyButton.build()`.

There is **no dedicated backend endpoint** to ask "have I already applied
to job X" - `docs/application-api.md`'s route list has no such call.
State 4 above is derived from the real `GET /api/v1/applications/me`
response (already fetched for "My Applications" anyway), not guessed.

---

## Worker authorization (Step 7)

Reuses `WorkerProfileStatusController` from Task 16 exactly as built -
no new profile-checking code. The check happens **before** allowing
submission, not after a failed attempt: `ApplyButton` never lets a
signed-in-but-profile-less user reach the actual "Apply" tap target at
all - they get "Set up worker profile to apply" instead, which is a
different button entirely. If the profile-status check itself fails
(e.g. the still-open backend gap - `docs/mvp-backend-audit.md` section
12), the button falls back to allowing an apply attempt rather than
blocking the user with no path forward - the backend's own `403` remains
the final authority either way, exactly as this task's own instruction
states ("The backend remains the final authority").

---

## Application submission (Step 8)

```
Apply button -> ApplyController.apply(jobId) -> ApplicationRepository.applyToJob(jobId)
    -> ApiClient -> POST /api/v1/jobs/{jobId}/applications -> FastAPI
```

`lib/features/applications/apply_controller.dart` - a plain
`AsyncNotifier<void>`, the exact same shape as `SignInController`/
`RegisterController` (Task 15), reused deliberately rather than inventing
a new pattern. No Worker ID is passed anywhere in this chain -
`ApplicationRepository.applyToJob(jobId)` (unchanged from Task 14) takes
only the job ID; the backend derives the applicant from the authenticated
Firebase user (`docs/application-api.md`'s Security section).

On success, `ApplyController` immediately calls
`myApplicationsProvider.refresh()` so the button's own "already applied"
check (state 4 above) and the My Applications screen both reflect the new
application without a separate manual refresh.

**No local "application submitted" object is ever fabricated.** The
success confirmation and the button's new disabled state are both derived
from the real, refreshed `myApplicationsProvider` data - if the `POST`
itself fails, nothing is shown as submitted (Step 10).

### Duplicate handling (Step 9)

A `409` from the backend maps to `ConflictException` (existing centralized
`error_mapper.dart`, Task 14 - no new error-handling code needed) and is
shown as a `SnackBar` with the backend's own friendly message ("You have
already applied to this job." - `docs/application-api.md`). The button
resets to "Apply" afterward (not stuck) - though in practice, state 4
above (the pre-check against `myApplicationsProvider`) should catch most
duplicates before the user can even tap Apply a second time; the `409`
path is what happens if that pre-check was stale or missed (e.g. two
devices, or the race condition `docs/application-api.md` already
documents as a known backend-level gap - no database `UNIQUE` constraint
yet).

---

## My Applications (`/applications`)

`lib/features/applications/my_applications_screen.dart` -
`GET /api/v1/applications/me` via the existing `ApplicationRepository`
(Task 14, unchanged) and the same `myApplicationsProvider` the Apply
button reads.

**Protected** - already in `RoutePaths.protectedPaths` since Task 14; no
new router wiring needed for the redirect-and-return itself (Step 12),
only replacing the placeholder screen that used to render there.

### What each row shows (Step 11/13)

`JobMatchResponse` (`lib/models/application.dart`) has **no job title,
location, or applied-date field at all** - only `match_id`/`job_id`/
`worker_id`/`match_score`/`status` (`docs/application-api.md`). Rather
than inventing a title or a date the backend doesn't return, each
`ApplicationCard` (`lib/features/applications/application_card.dart`)
fetches the real job via the SAME `jobDetailsProvider(jobId)` Job Details
itself uses, to show the real title/location - composing two already-real
endpoints, not fabricating a field. Status is shown exactly as the
backend returns it (`pending`/`accepted`/`rejected`/`withdrawn` -
`ApplicationStatus`, `docs/application-api.md`'s adopted, still-provisional
vocabulary - unchanged, not re-invented here). Tapping a card opens the
real Job Details screen - the card itself stays a compact summary, not a
duplicate of Job Details (Step 11).

---

## Worker Profile and profile image (Task 20)

`/worker/profile` (`lib/features/worker/worker_profile_screen.dart`) - a
real screen as of Task 20; previously a `PlaceholderScreen`. Same
loading/no-profile/found/error states as Business Profile
(`docs/flutter-business-flow.md`), backed by the already-existing
`WorkerRepository`/`WorkerProfileStatusController` (Tasks 14/16).

Includes a tappable avatar (`ProfileAvatarPicker`) that picks, validates,
uploads to Firebase Storage, and saves the resulting download URL via the
existing `PATCH /api/v1/workers/me` - full architecture, path structure,
validation rules, security rules, and error handling documented in
`docs/storage-architecture.md`. Loading/success/failure states shown
directly on the avatar and via `SnackBar`; a failed upload never breaks
the existing profile (the old image/URL is untouched until a NEW upload
actually succeeds).

---

## Navigation (Step 15)

**A real bug found and fixed during this task**: every navigation call in
this app (Tasks 14-16) used `context.go()`, which replaces the *entire*
navigation stack with just the target page. For lateral/tab-style moves
(bottom nav, sign-in redirects) that's correct and intentional - but
`JobCard`/`ApplicationCard` tapping into Job Details is a genuine
drill-down (List → Detail), and using `.go()` there meant nothing was
left to pop: no AppBar back arrow, and the Android hardware back button
would have exited the app instead of returning to the list - directly
contradicting this task's own explicit requirement ("Back button →
Returns to previous screen").

**Fixed**: both now use `context.push()` instead
(`lib/features/jobs/job_list_view.dart`, `lib/features/applications/application_card.dart`).
Verified with a real widget test that pushes into Job Details, confirms a
real back arrow (`find.byTooltip('Back')`) exists, calls
`tester.pageBack()`, and confirms landing back on the Jobs list -
`test/features/jobs/job_details_screen_test.dart`'s "Step 15" test.

---

## Network/error behavior (Step 16)

All of it reuses the centralized `lib/core/network/error_mapper.dart` and
`lib/core/errors/app_exception.dart` from Task 14 - no new
per-endpoint error handling was written.

| Condition | Handling |
|---|---|
| `401` | On the Job/Apply screens generally, surfaces as a clean `UnauthorizedException` message. **Specifically during Apply submission**, a real gap was found and fixed: the client's Firebase session can still look "signed in" locally even when the backend rejects the token - navigating straight to `/sign-in` in that state does nothing, because the router's own redirect logic immediately bounces a "signed in" user away from the sign-in screen. Fixed by forcing a real local `AuthRepository.signOut()` first, then redirecting (with a return path back to the same job) - verified with a dedicated stateful-mock test. |
| `403` | Generic "You do not have permission to do that." via `SnackBar` - the specific "no Worker profile" case is handled proactively and separately (see "Worker authorization" above), before submission is even attempted. |
| `404` | Job Details: a distinct "This job could not be found." state. During Apply itself: falls through to the generic message (jobs are never physically deleted per `docs/job-lifecycle.md`, so this path is effectively unreachable in practice). |
| `409` | "You have already applied to this job." - see "Duplicate handling" above. |
| `422` | Generic sanitized message (matches the backend's own deliberate non-leaking design for this case, `docs/mvp-backend-audit.md`) - in practice pre-empted by the client-side `job.isOpen` check before Apply is even enabled. |
| `500` / timeout / no internet | `ServerException`/`TimeoutAppException`/`NetworkException`'s existing clean messages - `ErrorState` on Job Details, `SnackBar` during Apply. |

---

## Preventing repeated submissions (Step 17)

- **While submitting**: `ApplyButton` checks `applyControllerProvider`'s
  `isLoading` first, before any other state - renders a disabled button
  with a spinner (`AppPrimaryButton`'s existing `isLoading` behavior,
  Task 14, reused as-is) regardless of what the rest of the button logic
  would otherwise show. Verified: a widget test asserts the underlying
  `ElevatedButton.onPressed` is `null` while a submission is in flight.
- **After success**: the button re-derives from the refreshed
  `myApplicationsProvider`, which now contains the new application -
  it's disabled with a real status label, not re-enabled.
- **Backend remains the actual enforcement point** (Step 17's own
  instruction) - the client-side prevention above is a UX convenience;
  the real duplicate-prevention guarantee is (and, per
  `docs/application-api.md`'s documented race-condition gap, only
  partially is) the backend's job.

---

## State management

Still exclusively Riverpod (no new library). New providers this task,
all following the exact patterns already established in Tasks 14-16:

- `jobDetailsProvider` - `FutureProvider.family<Job, String>`
  (`lib/features/jobs/job_details_controller.dart`).
- `myApplicationsProvider` - `AsyncNotifier<List<Application>>`
  (`lib/features/applications/my_applications_controller.dart`), the same
  shape as Task 16's `jobListProvider`.
- `applyControllerProvider` - `AsyncNotifier<void>`
  (`lib/features/applications/apply_controller.dart`), the same shape as
  `SignInController`/`RegisterController` (Task 15).

All three live in their own feature folder (`lib/features/jobs/`,
`lib/features/applications/`), not in `core/providers.dart` - consistent
with `docs/flutter-architecture.md`'s established rule: DI/config wiring
lives in `core/`, mutable feature state lives next to the screen that
uses it.
