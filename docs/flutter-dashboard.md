# EGO Flutter Dashboard (Task 16)

The main Dashboard and the Worker/Business mode switch. Extends
`docs/flutter-architecture.md` (layering) and
`docs/flutter-authentication.md` (auth state/flows); read those first.

---

## Initial route / public access

`/dashboard` (`RoutePaths.dashboard`) is `goRouterProvider`'s
`initialLocation` (`lib/routing/app_router.dart`, unchanged from Task
14/15) - **the app never opens on the sign-in screen.** `DashboardScreen`
renders identically whether `authStateProvider` is `unauthenticated` or
`authenticated`; nothing redirects an unauthenticated user away from it.
Only the specific protected routes in `RoutePaths.protectedPaths`
(`/worker/profile`, `/business/profile`, `/business/jobs`,
`/applications`) trigger the router's sign-in redirect - reached either
directly or via the dashboard's own bottom navigation/capability cards.

---

## Structure

```
Scaffold
  AppBar: "EGO" title, AuthIndicator (Sign in button | avatar + email + sign-out)
  Body (SafeArea > RefreshIndicator > scrollable):
    ModeSwitch (Worker | Business segmented control)
    Mode-dependent content:
      Worker:
        - signed out -> sign-in prompt card
        - signed in  -> WorkerCapabilitiesSection (profile status + nav)
        - "Available jobs" heading + JobListView (real GET /api/v1/jobs, first 5)
      Business:
        - signed out -> sign-in prompt card
        - signed in  -> BusinessCapabilitiesSection (profile status + nav)
  Bottom navigation: DashboardBottomNav (mode-dependent destinations)
```

`lib/features/dashboard/dashboard_screen.dart` is the entry point;
`mode_switch.dart`, `auth_indicator.dart`, `dashboard_bottom_nav.dart`,
and the Worker/Business `*_capabilities_section.dart` widgets are each
their own file (Step 1: reused the existing per-feature-folder
convention, no new state-management library introduced - still
Riverpod throughout).

---

## Worker / Business mode

Unchanged mechanism from Task 14 (`lib/features/dashboard/app_mode.dart`,
`app_mode_controller.dart`) - `AppMode.worker`/`.business`, an in-memory
`Notifier<AppMode>`, never persisted (Step 5 - no Supabase column, no
local storage), reset to `AppMode.worker` on every app launch. `ModeSwitch`
is the same `SegmentedButton` from Task 14, unchanged.

**Verified this task**: switching modes never calls
`AuthRepository.signOut()` (test: "Switching mode does not log the user
out" - `test/features/dashboard/dashboard_screen_test.dart`) and never
touches the backend - it only changes which local widget subtree
renders. Still not a security mechanism: `WorkerCapabilitiesSection`/
`BusinessCapabilitiesSection` render based on the mode switch UI state,
but the "protected" routes they navigate to
(`/worker/profile`, `/business/jobs`, etc.) are gated by the router's
real `AuthRepository.isSignedIn` check, not by which mode is selected -
and whatever the user does once there is gated by FastAPI's own
`get_current_worker`/`get_current_business` regardless of anything this
app decided.

---

## Authentication-aware UI

| State | Worker mode shows | Business mode shows |
|---|---|---|
| Unauthenticated | Sign-in prompt card + public job discovery (always visible) | Sign-in prompt card only |
| Authenticated, no profile yet | "Set up your worker profile" CTA + job discovery | "Set up your business profile" CTA |
| Authenticated, has profile | "Welcome back, `<name>`" + My Profile/My Applications + job discovery | "Welcome back, `<business name>`" + My Profile/My Jobs |
| Authenticated, profile status unknown (error) | An inline banner ("couldn't check...") with Retry - nav cards still shown | Same |

**"Do not assume a user has both Worker and Business profiles" (Step 6)**
is implemented literally: `WorkerProfileStatusController`
(`lib/features/worker/worker_profile_status_controller.dart`) and
`BusinessProfileStatusController` (`lib/features/business/business_profile_status_controller.dart`)
each make their own real `GET /api/v1/workers/me`/`GET /api/v1/businesses/me`
call (via the existing `WorkerRepository`/`BusinessRepository` from Task
14) and resolve to one of four real states -
`*ProfileLoading`/`*ProfileFound`/`*ProfileMissing`/`*ProfileError` - a
`404` is treated as "no profile yet" (normal, not an error); anything
else is a real error, shown with a Retry button, never hidden (Step 7).
Both controllers are lazy - they only fetch when their mode's section is
actually built (i.e., only when that mode is selected AND the user is
signed in), so switching to Business mode never triggers a Worker-profile
network call and vice versa.

### The one thing this can't fully demonstrate yet

`docs/mvp-backend-audit.md` section 12: the backend has no
`firebase_uid` column, so **every** authenticated backend call - `GET
/users/me`, `GET /workers/me`, `GET /businesses/me` - currently returns
`501` regardless of what's actually being asked. Concretely, right now
every authenticated user will see the "couldn't check your profile
status" error banner, never the real found/missing states - not a
dashboard bug, the same pre-existing, already-documented backend gap
`docs/flutter-authentication.md` describes for `egoUserProvider`. The
banner-with-retry-and-still-show-nav behavior is exactly what Step 7
("Do NOT simply hide authorization errors") asks for, and
`test/features/dashboard/dashboard_screen_test.dart` proves the
found/missing/error paths all work correctly using realistic fake
responses shaped exactly like the real API - the logic is real and
tested, it just can't be exercised end-to-end against the live backend
until that gap closes.

---

## Navigation

`lib/features/dashboard/dashboard_bottom_nav.dart` - a bottom
`NavigationBar` on the dashboard, mode-dependent destinations:

| Worker | Business |
|---|---|
| Home | Home |
| Jobs (`/jobs`) | My Jobs (`/business/jobs`) |
| Applications (`/applications`) | Profile (`/business/profile`) |
| Profile (`/worker/profile`) | |

Business has three destinations, not four - there is no standalone
"Applicants" screen in this architecture (viewing applicants is
job-scoped, reached from "My Jobs", not a separate top-level
destination) - Step 8's example list was illustrative ("For example"),
and its own instruction ("do not create fake functionality") took
priority over matching it exactly.

Every destination routes somewhere real: `/dashboard` and `/jobs` render
actual working screens; `/worker/profile`, `/business/profile`,
`/business/jobs`, `/applications` render `PlaceholderScreen` - honestly
labeled "coming soon" (Step 8's explicit alternative to hiding a
not-yet-built destination), not faked functionality. This bottom nav is
shown on the dashboard screen only (not a persistent shell across every
route) - a deliberate scope decision to avoid restructuring the router
into `StatefulShellRoute` branches for this task; noted as a possible
future enhancement, not a regression from any existing behavior.

---

## Protected actions

Unchanged mechanism from Task 15 - `lib/routing/app_router.dart`'s
`redirect` callback. Every protected navigation (bottom nav tap, a
capability-section card, `AuthIndicator`'s profile avatar) is a plain
`context.go(RoutePaths.X)` call; the router decides whether that succeeds
or bounces to `/sign-in?redirect=X` - no widget in this task duplicates
an "am I signed in" check itself. Verified by this task's tests ("9.
Unauthenticated protected action redirects to login").

---

## Job discovery (public)

```
DashboardScreen / JobsScreen
      |
      v
JobListView (loading/empty/error/retry - lib/features/jobs/job_list_view.dart)
      |
      v
jobListProvider (AsyncNotifier<List<Job>> - lib/features/jobs/job_list_controller.dart)
      |
      v
JobRepository.listJobs() (unchanged from Task 14)
      |
      v
ApiClient -> GET /api/v1/jobs (public, no auth required)
```

No widget calls `JobRepository`/`JobApiService`/`ApiClient` directly
(Step 9). The dashboard's "Available jobs" section and the full `/jobs`
screen (`JobsScreen`, replacing Task 14's placeholder - Step 10 only
defers *Job Details*, not the list) share the exact same
`jobListProvider` state, so there's one fetch, not two, and navigating
between them never shows stale-vs-fresh inconsistency.

`JobCard` (`lib/widgets/cards/job_card.dart`) shows only what
`JobListResponse` actually returns and is useful to a browsing worker:
title, location, budget, duration (if present), status, relative posted
date. Deliberately omits `category_id`/`hiring_party_id` (opaque UUIDs,
not human-readable without a categories/business lookup this app doesn't
have). Tapping a card navigates to `/jobs/:id`, which still renders
`PlaceholderScreen` - Job Details is explicitly deferred to the next
task.

---

## Loading / empty / error / retry states

`JobListView` handles all four for job discovery (Step 13); the
Worker/Business capability sections handle the equivalent
loading/found/missing/error states for profile status. No dashboard
section is ever left blank while waiting, and no raw exception ever
reaches a `Text` widget - every error path renders `AppException.message`
(never `error.toString()`) via the same `ErrorState`/inline-banner
pattern established in Task 14/15.

---

## State management

Still exclusively Riverpod (Step 1: no second state-management library
introduced). New providers this task, all following the existing
patterns:

- `jobListProvider` (`AsyncNotifier<List<Job>>`) - public job discovery.
- `workerProfileStatusProvider`/`businessProfileStatusProvider`
  (`AsyncNotifier<WorkerProfileStatus>`/`BusinessProfileStatus`, each a
  sealed class with four states) - per-mode profile capability data.

All three are lazy (Riverpod's default) and live in their own feature
folder (`lib/features/jobs/`, `lib/features/worker/`,
`lib/features/business/`), matching `docs/flutter-architecture.md`'s
existing convention: DI/config wiring lives in `core/providers.dart`,
mutable feature state lives next to the screen that uses it.

---

## Testing

`flutter test` (67 tests, 2 skipped by design) and `flutter analyze`
(`No issues found!`) both pass. `flutter build web` completes a full real
compilation and the built output was served and confirmed to return real
`200` responses (the same manual-verification approach used in Task 15 -
no Android SDK or complete Xcode installation exists in this sandbox, so
literal on-device/emulator testing was not possible; see the final report
for the honest account of what Step 15 could and couldn't cover here).

| Step 14 checklist item | Covered by |
|---|---|
| 1. Dashboard opens without authentication | `dashboard_screen_test.dart` |
| 2. Worker mode is displayed | `dashboard_screen_test.dart` |
| 3. Business mode can be selected | `dashboard_screen_test.dart` |
| 4. Switching mode does not log the user out | `dashboard_screen_test.dart` (asserts `signOut()` never called) |
| 5. Public jobs load | `dashboard_screen_test.dart` |
| 6. Loading state appears | `dashboard_screen_test.dart` (controlled via a `Completer`) |
| 7. Empty state appears | `dashboard_screen_test.dart` |
| 8. Error state appears | `dashboard_screen_test.dart` |
| 9. Unauthenticated protected action redirects to login | `dashboard_screen_test.dart` + `app_launch_test.dart` |
| 10. Authenticated user sees appropriate profile capabilities | `dashboard_screen_test.dart` (both the has-profile and no-profile-yet cases) |

Plus a Step 12 regression check (small 320x568 screen, a long email, and
several long job titles rendered together - asserts no layout/overflow
exception) which caught and led to fixing a real bug: `AuthIndicator`'s
email text had no bounded width, so `overflow: ellipsis` wasn't actually
clipping anything - a sufficiently long email could have overflowed the
`AppBar` on a narrow phone.
