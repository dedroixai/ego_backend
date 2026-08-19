# EGO Flutter Architecture (Task 14)

This is the architecture-only foundation for the EGO mobile app - Task 14
explicitly excludes building complete screens (dashboard, job listing,
job details, application UI, business job posting, notifications, chat,
payments, matching, admin dashboard). What exists is a working, tested
skeleton: a real Flutter app that launches, routes, authenticates via
Firebase, and talks to the real FastAPI backend - verified end-to-end
during this task (see "Testing" below) - ready for future tasks to build
real screens on top of.

---

## Project structure

```
mobile/lib/
  core/
    config/       - AppConfig (API base URL resolution), AppEnvironment
    constants/     - AppSpacing (the app's spacing scale)
    errors/        - AppException hierarchy (Step 10's error vocabulary)
    network/       - ApiClient, AuthInterceptor, error_mapper (Steps 3, 5, 10)
    theme/         - AppColors, AppTheme
    providers.dart - the app's full dependency-injection graph (Riverpod)

  models/          - User, Worker, Business, Job, Application (Step 6)

  services/
    api/           - one *ApiService per backend feature slice (Step 3)
    auth/          - FirebaseAuthService, TokenProvider (Step 4)

  repositories/    - one *Repository per backend feature (Step 7)

  features/
    auth/          - sign-in screen + controller (minimal - see below)
    dashboard/     - public landing screen, Worker/Business mode (Step 9)
    worker/        - (empty - reserved for a future task's Worker screens)
    business/      - (empty - reserved for a future task's Business screens)
    jobs/          - (empty - reserved for a future task's Job screens)
    applications/  - (empty - reserved for a future task's Application screens)

  routing/         - app_router.dart (GoRouter + redirect logic), route_paths.dart

  widgets/         - reusable UI foundation (Step 12): buttons, inputs,
                     feedback (loading/error/empty), cards, PlaceholderScreen

  main.dart        - Firebase init, AppConfig load, ProviderScope, MaterialApp.router
```

`features/worker`, `features/business`, `features/jobs`,
`features/applications` exist as empty directories on purpose - the
folder-per-feature convention is established now so a future task adds
files into an already-correct location instead of first deciding where
things go. Nothing forces them to stay empty; nothing in this task needed
to put anything in them yet, since their corresponding repositories
(`WorkerRepository`, `BusinessRepository`, `JobRepository`,
`ApplicationRepository`) are fully built and tested but have no screen
consuming them yet (deliberately - "do not build complete screens").

### Why every route currently renders `PlaceholderScreen`

`lib/widgets/placeholder_screen.dart` is a single generic "coming soon"
screen, reused by every feature route (`/jobs`, `/jobs/:id`,
`/worker/profile`, `/business/profile`, `/business/jobs`,
`/applications`). This exists specifically so `lib/routing/app_router.dart`
has a real, navigable destination for every route Step 8 asks for -
proving the routing/auth-redirect/mode wiring genuinely works - without
building the actual feature UI those routes will eventually show. A
future task replaces each `PlaceholderScreen` usage with a real screen;
the route path, the redirect protection, and the repository underneath it
all already exist and don't need to change when that happens.

The one exception is `/dashboard` (a real, if minimal, screen -
`DashboardScreen`) and `/sign-in` (a real, if minimal, sign-in form -
`SignInScreen`) - both were necessary for Step 8's routing/redirect logic
to be genuinely demonstrable and testable, not just theoretical. Neither
is a "complete screen" in the sense the task excludes: the dashboard has
no real job feed (just the mode switch and navigation entry points), and
sign-in has no sign-up/password-reset/social-auth flow - both are
scaffolding, not product UI.

---

## State management

**Chosen: Riverpod (`flutter_riverpod`)**, used consistently everywhere
state exists in this app - no other state-management library is present.

### Why Riverpod

- **Testability without a `BuildContext`.** Every repository/controller in
  this app is reached via a `Provider`, which can be read directly in a
  plain Dart test (`ProviderContainer`) or overridden in a widget test
  (`ProviderScope(overrides: [...])`) - this is exactly what made
  `test/app_launch_test.dart` possible: the entire app (including
  `GoRouter`'s redirect logic) runs for real in a test with only
  `firebaseAuthProvider` swapped for a mock, no Firebase project required.
  A `setState`/`InheritedWidget`-based approach, or a library that leans
  on `BuildContext` lookups, would have made that meaningfully harder.
- **One paradigm for both DI and UI state.** `core/providers.dart` (the
  dependency graph: config, `ApiClient`, repositories) and
  `features/dashboard/app_mode_controller.dart` (actual mutable UI state)
  use the exact same `Provider`/`Notifier` vocabulary - there's no second
  "DI framework" bolted on next to the state-management library, which
  Step 2 and Step 7 together would otherwise invite.
- **No `BuildContext`-dependent lookups.** `Riverpod` (unlike `Provider`)
  doesn't require a `BuildContext` to read state, which matters directly
  for `lib/routing/app_router.dart`'s `redirect` callback and
  `go_router_refresh_stream.dart` - both need to read auth state outside
  a widget's `build` method.
- **Right-sized for this MVP.** No code generation (`riverpod_generator`/
  `build_runner`) was added - every provider in this codebase is
  hand-written (`Provider`, `StreamProvider`, `Notifier`,
  `AsyncNotifier`). `Bloc` was considered and rejected as more ceremony
  (separate event/state classes per feature) than an MVP with two real
  controllers (`SignInController`, `AppModeController`) currently needs;
  plain `Provider` (the older, non-Riverpod package) was rejected because
  it needs `BuildContext` for reads, which the router redirect logic
  above specifically doesn't have available.

### Where application state lives

`lib/core/providers.dart` - the DI graph. `AppConfig`, `ApiClient`,
every `*ApiService`, every `*Repository`, and the Firebase auth
primitives (`firebaseAuthProvider`, `firebaseAuthServiceProvider`,
`authStateProvider`) are all defined here as plain `Provider`s (or, for
`authStateProvider`, a `StreamProvider`) - created once, shared
app-wide, genuinely stateless from the app's own perspective (they don't
hold UI state; `authStateProvider` exposes Firebase's own state, it
doesn't own any). This is intentionally one file: it's a dependency graph,
not feature logic, and keeping it together makes the whole graph easy to
audit (exactly what made writing this document straightforward).

### Where feature state lives

Inside each feature's own folder, next to the screen that uses it - not
in `core/`:

- `lib/features/dashboard/app_mode_controller.dart` - the current
  `AppMode` (Worker/Business), a `Notifier<AppMode>`. See "Mode flow"
  below.
- `lib/features/auth/sign_in_controller.dart` - the sign-in form's
  loading/error state, an `AsyncNotifier<void>`.

Neither of these is read from outside its own feature except through the
provider itself (`appModeProvider`, `signInControllerProvider`) - a
future `features/jobs/` controller would follow the identical pattern:
its own file, its own provider, reading whatever repository it needs via
`ref.watch(jobRepositoryProvider)`.

---

## Data flow

```
Flutter Widget
      |
      v
State / Controller        (Riverpod Notifier/AsyncNotifier - e.g. SignInController)
      |
      v
Repository                 (e.g. JobRepository - JSON -> Dart model mapping)
      |
      v
API Service                (e.g. JobApiService - one method per backend route)
      |
      v
ApiClient                  (Dio wrapper - base URL, timeout, headers, error mapping)
      |
      v
FastAPI                    (backend/ - see docs/mvp-backend-audit.md)
```

Concretely, for "Business creates a job" (not yet wired to a real screen,
but every layer below the screen already exists and is tested):

1. A future `CreateJobScreen` widget calls
   `ref.read(jobRepositoryProvider).createJob(...)`.
2. `JobRepository.createJob` calls `JobApiService.createJob(...)`, then
   parses the returned JSON into a `Job` via `Job.fromJson`.
3. `JobApiService.createJob` calls `ApiClient.post('/api/v1/jobs', body:
   ...)` - it only knows the URL path and JSON shape, nothing about Dio.
4. `ApiClient` sends the request through its configured `Dio` instance
   (base URL/timeout from `AppConfig`, `AuthInterceptor` attaches the
   Firebase token automatically) and either returns decoded JSON or
   throws an `AppException` (never a raw `DioException`).

No layer is skipped in either direction: widgets never call `ApiClient`
or a `*ApiService` directly (verified - see "Testing" below), and
repositories never touch `Dio` directly.

---

## Authentication flow

```
Flutter
   |
   v
Firebase Auth SDK           (firebase_auth package - client-side only,
   |                         see FirebaseAuthService - the ONLY file that
   |                         imports firebase_auth directly)
   v
Firebase ID Token            (FirebaseAuthService.getIdToken() - the SDK
   |                         transparently refreshes an expired token)
   v
AuthInterceptor               (attaches "Authorization: Bearer <token>"
   |                          automatically to every ApiClient request -
   |                          no *ApiService method sets this header itself)
   v
FastAPI                       (verifies the token server-side via the
                               Firebase Admin SDK - see
                               backend/app/auth/dependencies.py)
```

One Firebase account represents the underlying EGO user, exactly as the
task specifies - there is no separate sign-in for Worker mode vs.
Business mode; `AppMode` (below) is a UI concept layered on top of a
single Firebase identity, never a second account.

**Known limitation this app inherits from the backend, not introduced
here**: every backend endpoint requiring auth currently returns `501`
because the backend cannot yet map a Firebase UID to an EGO `User` row
(no `firebase_uid` column - see `docs/mvp-backend-audit.md` section 12,
`docs/mvp-readiness.md`). This app's authentication flow (get a real
Firebase token, attach it correctly) is fully built and tested
independently of that gap - `test/integration/backend_connectivity_test.dart`
proves a bogus token is correctly rejected as `401`
(`UnauthorizedException`) by the real backend; a *valid* token would
currently also come back as `501` once past that point, through no fault
of anything in `mobile/`.

### Public vs. protected, concretely

- Public: `AuthInterceptor` simply sends no `Authorization` header when
  `TokenProvider.getIdToken()` returns `null` (signed out) - the request
  still goes out. `GET /api/v1/jobs`/`GET /api/v1/jobs/{id}` work this way.
- Protected: same request, but the backend returns `401`/`403` if the
  token is missing/invalid/insufficient - `ErrorMapper` turns that into
  `UnauthorizedException`/`ForbiddenException`, which the UI renders via
  `ErrorState`, never a raw stack trace.
- There is no separate "is this route protected" check inside `ApiClient`
  or any `*ApiService` - the backend is the single source of truth for
  what requires auth (exactly mirrored in the routing layer's own
  redirect logic - see "Route protection" below).

---

## Mode flow

```
Dashboard
   |
   v
Worker Mode  <---->  Business Mode        (AppModeController - pure UI state,
                                            see lib/features/dashboard/)
```

`AppMode` (`lib/features/dashboard/app_mode.dart`) is an in-memory-only
Riverpod `Notifier<AppMode>`, defaulting to `AppMode.worker`, reset on
every app launch. Switching modes:

- Changes which `_NavCard`s the dashboard shows (Worker: browse jobs, my
  profile, my applications; Business: browse jobs, my business profile,
  manage jobs).
- Does **not** call the backend, does **not** persist anywhere (not even
  local device storage) - Step 9's explicit instruction.
- Does **not** change what the user is authorized to do. A signed-in
  Worker-only user can freely flip to Business mode in the UI and will
  see Business-mode nav items - tapping "My business profile" still hits
  the real `GET /api/v1/businesses/me`, which still returns whatever the
  backend's actual authorization decides (a real Business profile, or a
  `404`/`403` if none exists) - the UI mode never short-circuits that
  check. See `AppMode`'s doc comment and
  `docs/mvp-backend-audit.md`'s IDOR/authorization section for the
  backend side of this same principle.

---

## Route protection

```
lib/routing/route_paths.dart   - RoutePaths.protectedPaths: the list of
                                  paths that require sign-in
lib/routing/app_router.dart    - GoRouter's `redirect` callback checks
                                  membership in that list against
                                  FirebaseAuthService.isSignedIn
```

- Public: `/dashboard`, `/jobs`, `/jobs/:jobId` - reachable with no
  sign-in, per Step 8's explicit "do not force authentication when
  opening the application."
- Protected: `/worker/profile`, `/business/profile`, `/business/jobs`,
  `/applications` - visiting one of these while signed out redirects to
  `/sign-in?redirect=<original path>`; a successful sign-in sends the
  user back to that original path (`SignInScreen`'s `redirectPath`
  parameter) - "return them to the intended action where practical."
- `refreshListenable: GoRouterRefreshStream(authService.authStateChanges)`
  means the redirect decision is re-evaluated the moment sign-in state
  actually changes (e.g. a token expires and Firebase signs the user out
  in the background), not just on the next manual navigation.
- This is a UX convenience, not a security boundary - see "Mode flow"
  above and `docs/mvp-backend-audit.md`'s authorization section. The
  backend's own `401`/`403` responses are what actually protects data;
  this redirect only avoids showing a form the user can't submit yet.

---

## Environment configuration

Full detail (including physical-device setup, Firebase project setup,
and how to run the live-backend integration test) is in
`docs/flutter-development.md`. Summary: `lib/core/config/app_config.dart`
is the single source of the API base URL, resolved from
`--dart-define=API_BASE_URL=...` (always wins) or a platform-aware
development default (`10.0.2.2` for the Android emulator, `localhost`
otherwise) - never a hardcoded string scattered through the app.
`APP_ENV=production` with no explicit `API_BASE_URL` fails fast at
startup rather than guessing a URL.

---

## Testing

See `docs/flutter-development.md` for how to run everything below.
`flutter test` (35 tests) and `flutter analyze` (`No issues found!`) both
pass as of this task. Additionally, a live-backend integration check
(`test/integration/backend_connectivity_test.dart`) was run against a
real disposable-Postgres-backed FastAPI instance during this task and
passed - a real `ApiClient` reached real FastAPI over real HTTP, a public
request worked with no auth, and an invalid token came back as a clean
`UnauthorizedException`, never a raw error.

| Task 14 Step 13 checklist item | Verified by |
|---|---|
| 1. App launches | `test/app_launch_test.dart` |
| 2. Routing works | `test/app_launch_test.dart` (public nav + protected redirect) |
| 3. Firebase auth state can be detected | `test/services/auth/firebase_auth_service_test.dart` (mocktail, no real Firebase project needed) |
| 4. API client can communicate with FastAPI | `test/core/network/api_client_test.dart` (fake adapter) + `test/integration/backend_connectivity_test.dart` (real backend, run once during this task) |
| 5. Firebase token attached to protected requests | `test/core/network/api_client_test.dart` |
| 6. Public requests work without authentication | `test/core/network/api_client_test.dart` + `test/app_launch_test.dart` + `test/integration/backend_connectivity_test.dart` |
| 7. Protected requests trigger authentication handling | `test/core/network/api_client_test.dart` (401 -> `UnauthorizedException`) + `test/app_launch_test.dart` (UI redirect) |
| 8. Worker/Business mode switching works | `test/features/dashboard/app_mode_controller_test.dart` + `test/app_launch_test.dart` |

No production credentials were used anywhere in testing - the live
backend check ran against a disposable local Postgres container (never
Supabase), and every Firebase-touching test uses `mocktail` mocks, never
a real Firebase project.
