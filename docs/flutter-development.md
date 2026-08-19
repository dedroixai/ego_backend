# EGO Flutter Development Setup (Task 14, Step 11)

Covers environment configuration (dev vs. production API URLs) and how to
actually run this app against a local backend. See
`docs/flutter-architecture.md` for the broader architecture this
configuration plugs into.

## Prerequisites

- Flutter SDK 3.44.x (installed via `brew install --cask flutter` for this
  project - `flutter --version` to confirm).
- The EGO backend (`backend/`) runnable locally - see
  `docs/database-operations.md` and the backend's own `README.md` for how
  to stand up a disposable local Postgres and run
  `uvicorn app.main:app`.
- A Firebase project, for anything past the public dashboard/jobs routes
  (see "Firebase setup" below) - not required to run the app at all, only
  to sign in.

## Environment configuration (`lib/core/config/app_config.dart`)

There is exactly one place the API base URL is resolved -
`AppConfig.load()`, called once in `main.dart` before `runApp`. Nothing
else in the app reads an environment variable or hardcodes a URL.

Resolution order:

1. `--dart-define=API_BASE_URL=...` - always wins when provided.
2. A platform-aware development default (only when `APP_ENV` is
   `development`, the default) - for convenience only.
3. `APP_ENV=production` with no `API_BASE_URL` throws immediately at
   startup, on purpose - there is no safe guessed default for production
   (see `AppConfig._resolve()`'s doc comment).

### Running against a local backend

```bash
# Web / macOS desktop / iOS simulator - localhost reaches your machine directly:
flutter run -d chrome --dart-define=API_BASE_URL=http://localhost:8000

# Or just rely on the platform-aware default (same result, dev-only):
flutter run -d chrome
```

**Android emulator**: `10.0.2.2` is the emulator's special alias for the
host machine's `localhost` - this is already the platform default for
Android in `AppConfig`, so no `--dart-define` is needed:

```bash
flutter run -d <android-emulator-id>
```

**A physical Android/iOS device (Step 11's explicit warning)**:
`localhost` on a physical device means the device itself, not your
development machine - there is no platform default that can work
automatically. Find your development machine's LAN IP
(`ipconfig getifaddr en0` on macOS Wi-Fi, or similar) and pass it
explicitly:

```bash
flutter run -d <physical-device-id> --dart-define=API_BASE_URL=http://192.168.1.23:8000
```

Both the device and your development machine must be on the same
network, and the backend must be listening on `0.0.0.0` (or the specific
LAN interface), not just `127.0.0.1` - `uvicorn app.main:app --host
0.0.0.0 --port 8000` from `backend/`.

### Building for production

```bash
flutter build apk --dart-define=APP_ENV=production --dart-define=API_BASE_URL=https://your-production-api.example.com
```

There is no real production URL yet (the backend has not been deployed -
see `docs/database-operations.md` section 5's "no CI/CD pipeline, hosting
platform" note) - `AppConfig` deliberately throws a clear `StateError`
rather than silently building against a guessed/wrong URL if this is
omitted.

## Firebase setup

No Firebase project has been created for this app yet - that's a
product/infrastructure decision outside this task's scope (Task 14 is
architecture only). Only the standard CLIENT-SIDE Firebase configuration
belongs in this app (Step 4) - to actually enable sign-in once a project
exists:

1. Create a Firebase project in the Firebase console (or reuse the one
   the backend's Firebase Admin SDK already points at - see
   `backend/.env`'s `FIREBASE_CREDENTIALS_JSON`/`FIREBASE_CREDENTIALS_FILE` -
   client and server must be configured against the SAME Firebase
   project for ID tokens issued to the app to verify successfully against
   the backend).
2. If Authentication has never been enabled for the project at all,
   **Authentication -> Get started** first (a separate step from
   enabling any specific provider - skipping it makes every auth call
   fail with `CONFIGURATION_NOT_FOUND`, not a provider-specific error).
   Then enable the **Phone** sign-in provider (Authentication -> Sign-in
   method) - this is the only provider `FirebaseAuthService` wires up
   (phone number + SMS one-time code; see its doc comment and
   `docs/flutter-authentication.md`). For local development without
   sending real SMS or touching billing, add test phone numbers under
   **Sign-in method -> Phone -> Phone numbers for testing** - each gets
   a fixed code you type in. Sending real SMS beyond a small free quota
   requires the project be on the Blaze (pay-as-you-go) plan.
3. **Authentication -> Settings -> SMS region policy** - a fresh project
   allows NO regions by default, so real (non-test) phone numbers fail
   with `operation-not-allowed` ("SMS unable to be sent until this
   region enabled by the app developer") even with Phone enabled and
   billing set up. Allow all regions, or explicitly add the countries
   you need (e.g. `IN` for +91), before testing with a real number.
4. Run `flutterfire configure` from `mobile/` (requires the FlutterFire
   CLI: `dart pub global activate flutterfire_cli`) - this generates
   `lib/firebase_options.dart` and the platform config files
   (`android/app/google-services.json`,
   `ios/Runner/GoogleService-Info.plist`). **These files are
   project-specific and are not included in this repository** - generate
   them locally against your own Firebase project.
5. Until step 4 is done, `main.dart`'s `Firebase.initializeApp()` call
   fails on launch with a clear console message (not a crash) - the
   public dashboard/jobs routes still work with no Firebase dependency at
   all; only sign-in (and anything behind it) won't.

**Never commit real Firebase config files or Admin credentials to this
app.** `google-services.json`/`GoogleService-Info.plist`/
`firebase_options.dart` contain only public client identifiers (safe to
have on-device, but still excluded from version control here since
they're project-specific, not because they're secret) - Firebase Admin
credentials (service-account JSON/private keys) must NEVER appear
anywhere in `mobile/` at all; those belong only in the backend's `.env`
(gitignored - see `backend/.env.example` and
`docs/mvp-backend-audit.md`).

## Verifying backend connectivity

`test/integration/backend_connectivity_test.dart` makes a REAL HTTP
request from the real `ApiClient` to a real running backend - the
strongest available proof the networking layer actually works end to end
(not just against mocks). It's skipped by default (so `flutter test`
passes with no backend running) and only runs when pointed at one:

```bash
# Terminal 1 - start a disposable local backend (see docs/database-operations.md):
cd backend
docker run -d --name ego-test-pg -e POSTGRES_PASSWORD=postgres -e POSTGRES_DB=ego_test -p 55433:5432 postgres:16
export DATABASE_URL="postgresql+asyncpg://postgres:postgres@localhost:55433/ego_test"
export DB_SSL_REQUIRE=false
.venv/bin/alembic upgrade head
.venv/bin/uvicorn app.main:app --host 127.0.0.1 --port 8099

# Terminal 2 - run the Flutter integration test against it:
cd mobile
EGO_API_BASE_URL=http://127.0.0.1:8099 flutter test test/integration/backend_connectivity_test.dart
```

Expected output: both tests pass - a real `GET /api/v1/jobs` succeeds
with no auth, and a real `GET /api/v1/users/me` with a bogus token comes
back as a clean `UnauthorizedException` (never a raw `DioException` or
stack trace). This was run and verified during Task 14 itself; see the
final report for that task.

## Running the full test suite

```bash
cd mobile
flutter test              # unit + widget tests, no backend needed
flutter analyze           # static analysis - should report "No issues found!"
```
