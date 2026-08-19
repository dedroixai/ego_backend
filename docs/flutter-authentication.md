# EGO Flutter Authentication (Task 15, replaced with phone+OTP later)

Client-side Firebase Authentication for the EGO mobile app - sign-in
(phone number + SMS one-time code), logout, centralized auth state, and
how it connects to FastAPI. Extends the architecture
`docs/flutter-architecture.md` established (Task 14); read that first for
the layering this builds on.

Firebase Authentication owns identity. FastAPI owns authorization and
application data. Flutter never talks to Supabase directly - see
`docs/authentication.md` (backend side) for the other half of this
contract.

**This app originally shipped with email/password sign-in (Task 15,
two screens: sign-in and register). It was replaced end-to-end with
phone number + SMS OTP** - matching the backend's data model, which has
never had an `email` column at all (`phone` is the sole user identifier
- see `backend/app/schemas/user.py`). The sections below describe the
current (phone+OTP) design; nothing about the layering itself changed,
only which Firebase sign-in method sits at the bottom of it.

---

## Sign in (phone number + SMS code)

```
User enters phone number (E.164, e.g. +919876543210)
      |
      v
SignInScreen (phone step) -> PhoneAuthController.sendOtp()
      |
      v
AuthRepository.sendOtp() -> FirebaseAuthService.sendOtp()
      |
      v
FirebaseAuth.verifyPhoneNumber() - Firebase sends an SMS
      |
      v
codeSent(verificationId) -> screen switches to the code-entry step
      |
      v
User enters the 6-digit code
      |
      v
SignInScreen (code step) -> PhoneAuthController.verifyOtp()
      |
      v
AuthRepository.verifyOtp() -> FirebaseAuthService.verifyOtp()
      |
      v
PhoneAuthProvider.credential(verificationId, smsCode) -> signInWithCredential()
      |
      v
Firebase signs the user in - creating the account automatically if this
phone number has never signed in before (no separate "register" step)
      |
      v
authStateProvider -> AuthState.authenticated (Firebase identity established)
      |
      v
CurrentEgoUserController reacts automatically -> GET /api/v1/users/me
      |
      v
FastAPI verifies the ID token, looks up the EGO User
      |
      v
egoUserProvider resolves: AsyncData(User) on success, AsyncError(AppException) otherwise
```

There is **one** authentication screen, not two - `sign_in_screen.dart`
(`SignInScreen`), with two internal, widget-local steps (which
`TextEditingController`s are shown, not Riverpod state - see
`phone_auth_controller.dart`'s doc comment for why). Firebase Phone Auth
doesn't distinguish a brand-new account from a returning one: the first
successful code verification for a phone number creates the account,
exactly the same way `createUserWithEmailAndPassword` used to sign a
new account in immediately. There is no `RoutePaths.register` route and
no register screen.

`FirebaseAuthService.sendOtp()` (`lib/services/auth/firebase_auth_service.dart`
- the only file in this app that imports `package:firebase_auth`) bridges
`FirebaseAuth.verifyPhoneNumber()`'s callback-based API into a single
`Future<OtpRequestResult>`:

- `OtpCodeSent(verificationId)` - an SMS was actually sent; the screen
  advances to the code-entry step.
- `OtpAutoVerified()` - some Android devices can verify a number
  instantly with no SMS at all (Play Services SMS Retriever/instant
  verification); this signs the user in immediately with no code-entry
  step ever shown.

**No reCAPTCHA widget was built by this app.** On web,
`firebase_auth_web`'s implementation of `verifyPhoneNumber` creates its
own invisible reCAPTCHA verifier internally - confirmed by reading the
installed package source
(`firebase_auth_web-*/lib/firebase_auth_web.dart`), not assumed. The
same `verifyPhoneNumber` call works unchanged on Android, iOS, and web.

**No Worker/Business-specific fields are collected at sign-in** - a
Worker/Business profile is created later, from its own dedicated screen,
only once the user picks a mode on the dashboard and takes a protected
action that needs one.

---

## Logout

```
User taps Sign out (SignOutButton, any screen)
      |
      v
AuthRepository.signOut()
      |
      v
FirebaseAuthService.signOut() -> Firebase ends the session
      |
      v
authStateProvider -> AuthState.unauthenticated
      |
      v
CurrentEgoUserController clears egoUserProvider back to null (no API call)
      |
      v
Explicit navigation to the public dashboard (RoutePaths.dashboard)
```

`lib/features/auth/sign_out_button.dart` is the ONE place
`AuthRepository.signOut()` is called from the UI. Ending the Firebase
session is **all** this does - it never touches the EGO `User` row in
Supabase; there is no "delete my account" action anywhere in this app.

---

## Protected action

```
User taps a protected action (My worker profile, Manage jobs, etc.)
      |
      v
GoRouter's redirect() checks AuthRepository.isSignedIn
      |
      v
Not signed in -> redirect to /sign-in?redirect=<intended path>
      |
      v
User sends + verifies a code on SignInScreen
      |
      v
SignInScreen navigates to widget.redirectPath
      |
      v
User lands on the originally intended screen
      |
      v
Whatever that screen does next still goes through FastAPI's OWN
authorization (401/403) independently - this redirect is UX, not security
```

Implemented entirely in `lib/routing/app_router.dart`'s `redirect`
callback - no screen/widget checks "am I signed in" itself.
`RoutePaths.protectedPaths` (`lib/routing/route_paths.dart`) is the single
list of which paths require sign-in. See "Security" below for why this is
explicitly NOT the security boundary.

---

## Centralized authentication state

```
Firebase Auth State (FirebaseAuth.authStateChanges())
      |
      v
AuthRepository (lib/repositories/auth_repository.dart)
      |
      v
authStateProvider -> AuthState { initializing | unauthenticated | authenticated }
      |
      v
Application Router (lib/routing/app_router.dart) / UI (e.g. DashboardScreen)
```

`lib/features/auth/auth_state.dart` defines exactly three states
(`AuthStatus.initializing`, `.unauthenticated`, `.authenticated`) -
`initializing` covers the brief moment at app launch before Firebase has
reported anything yet, so the router doesn't flash a sign-in redirect for
a user who actually has a valid cached session. No screen tracks its own
"am I logged in" boolean; every consumer reads `authStateProvider`.
`AuthIndicator` (dashboard AppBar) displays `firebaseUser?.phoneNumber`
- the identifier the user actually signed in with, same principle as the
old email display, never a Firebase UID or internal database ID.

---

## Firebase ID token handling

- `FirebaseAuthService.getIdToken()` reads directly from the signed-in
  Firebase `User` on every call - **never cached or stored manually**
  anywhere in this app (no `SharedPreferences`, no file, no global
  variable).
- The Firebase SDK **transparently refreshes an expired token** when
  `getIdToken()` is called - no manual expiry tracking needed.
- `lib/core/network/auth_interceptor.dart` attaches it to every outgoing
  request automatically (`Authorization: Bearer <token>`) - no
  `*ApiService` method ever sets this header itself.
- **Never logged, never hardcoded, never entered by a user, never sent by
  the Flutter app to anyone other than this app's own configured FastAPI
  backend.**

---

## FastAPI integration

```
Flutter -> Firebase Auth -> Firebase UID -> Firebase ID Token
        -> GET /api/v1/users/me -> FastAPI verifies token -> Finds EGO User
        -> Flutter receives User
```

`lib/features/auth/current_ego_user_controller.dart` implements this,
once, centrally - triggered automatically whenever `authStateProvider`
becomes `authenticated`, regardless of whether that was a brand-new
account's first verification or a returning user's - Firebase Phone
Auth doesn't distinguish the two, and `CurrentEgoUserController` doesn't
need to either. Exposed via `egoUserProvider`.

### The backend gap this deliberately does not paper over

`GET /api/v1/users/me` still depends on `users.firebase_uid`, which does
not exist as a column - see `docs/mvp-backend-audit.md` section 12 and
`docs/authentication.md`. This gap is **unrelated to the phone/OTP
change** and predates it; switching sign-in methods does not fix it and
was never intended to.

---

## Firebase error handling

`lib/core/errors/firebase_auth_error_mapper.dart` maps
`FirebaseAuthException.code` (the SDK's stable, documented identifier) to
this app's own `AppException` vocabulary - never a raw Firebase message,
error code, or stack trace reaches a screen. `PhoneAuthController` is the
only caller (no duplication).

| Firebase code | Mapped to | User-facing message |
|---|---|---|
| `invalid-phone-number` | `ValidationAppException` | "Enter a valid phone number." |
| `missing-phone-number` | `ValidationAppException` | "Enter your phone number." |
| `invalid-verification-code` | `ValidationAppException` | "That code is incorrect. Please try again." |
| `invalid-verification-id`, `session-expired`, `code-expired` | `ValidationAppException` | "That code has expired. Request a new one." |
| `user-disabled` | `ForbiddenException` | "This account has been disabled." |
| `too-many-requests` | `UnknownAppException` | "Too many attempts. Please wait a moment and try again." |
| `quota-exceeded` | `UnknownAppException` | "Unable to send a code right now. Please try again later." (project SMS quota - see "Firebase configuration" below) |
| `captcha-check-failed`, `app-not-authorized` | `UnknownAppException` | "Verification failed. Please try again." (web's invisible reCAPTCHA, or app verification generally) |
| `network-request-failed` | `NetworkException` | "No internet connection. Check your network and try again." |
| `operation-not-allowed` | `UnknownAppException` | "Sign-in is not available right now. Please try again later." (Phone provider disabled, OR the SMS region policy hasn't allowed the number's country - see "Firebase configuration" below) |
| anything else | `UnknownAppException` | "Could not complete that request. Please try again." |

---

## Backend API error handling

Reuses the exact same centralized handling `docs/flutter-architecture.md`
already documents (`lib/core/network/error_mapper.dart`) - no
auth-specific duplicate exists.

---

## Security

**The Flutter application is NOT the security boundary. FastAPI is.**

| Check | Verified |
|---|---|
| Firebase Admin credentials NOT inside Flutter | Grepped `mobile/` for `private_key`/`service_account`/`client_email`/`BEGIN PRIVATE KEY` - none found. Admin credentials live only in `backend/.env` (gitignored). |
| Firebase ID tokens not logged | Grepped every `print`/`debugPrint`/`log(`/`LogInterceptor` call site in `lib/` - none touch a token. |
| No password to store, log, or leak | There is no password anywhere in this flow - phone number and a one-time SMS code are the only inputs, neither persisted locally (`TextEditingController`s only, cleared on screen dispose). |
| Authorization headers not logged | Same grep as tokens - `AuthInterceptor` is the only place the header is set, and it's never printed. |
| EGO user IDs not trusted from the client for ownership | Every repository method that writes derives identity from the authenticated session, never accepts a `userId` parameter to act on someone else's behalf. |
| Worker/Business permissions still enforced by FastAPI | Unchanged from the backend's own design - `get_current_worker`/`get_current_business` (`docs/access-control.md`) - nothing in Flutter can influence this. |
| UI mode switching cannot bypass backend authorization | `AppMode` (`lib/features/dashboard/app_mode.dart`) is never read by `ApiClient`/`AuthInterceptor`/any repository. |

`.gitignore` excludes `lib/firebase_options.dart`/`google-services.json`/
`GoogleService-Info.plist` (project-specific client config generated
locally via `flutterfire configure` - see `docs/flutter-development.md`
- not secrets in the traditional sense, but excluded from version control
the same way `backend/.env` is).

---

## Firebase configuration for a new developer

See `docs/flutter-development.md`'s "Firebase setup" section for the
full step-by-step. Summary:

1. **Reuse the existing Firebase project** the backend's Admin SDK
   already points at (`project_id: mvpp-5903b` - visible in
   `backend/.env`'s `FIREBASE_CREDENTIALS_JSON`, server-side only) - do
   not create a second project.
2. In the Firebase console, **Authentication -> Get started** (if
   Authentication has never been enabled for the project at all - it's a
   separate step from enabling any specific provider, and produces
   `CONFIGURATION_NOT_FOUND` from every auth call until done).
3. **Authentication -> Sign-in method -> enable Phone.**
4. **Authentication -> Settings -> SMS region policy** - by default a
   fresh project allows NO regions, so every `sendVerificationCode` call
   fails with `operation-not-allowed` ("SMS unable to be sent until this
   region enabled by the app developer") even with Phone enabled. Either
   allow all regions or explicitly add the countries you need (e.g. `IN`
   for +91) before testing with a real phone number. Test phone numbers
   (see below) bypass this entirely - no real SMS is sent for them.
5. Run `flutterfire configure` from `mobile/` (requires the FlutterFire
   CLI: `dart pub global activate flutterfire_cli`) - generates
   `lib/firebase_options.dart` for every platform you need (web needs an
   explicit config; Android/iOS can also read it from
   `google-services.json`/`GoogleService-Info.plist`, but
   `firebase_options.dart` is what `main.dart` actually passes to
   `Firebase.initializeApp()` now, so it must exist for every platform
   you plan to run).
6. **SMS costs / quota**: Firebase Phone Auth has a small free quota on
   the Spark plan; sending real SMS in volume (or in automated
   CI/testing) requires the project be on the Blaze (pay-as-you-go)
   plan. For local development, add test phone numbers under
   **Authentication -> Sign-in method -> Phone -> Phone numbers for
   testing** - each gets a fixed code you type in without Firebase ever
   sending a real SMS or touching billing.

---

## Tests performed

`flutter analyze` reports no issues. Every Firebase-touching test uses
`mocktail` mocks of `FirebaseAuth`/`User`/`PhoneAuthCredential` - no real
Firebase project, no production credentials, and no real SMS anywhere in
the automated suite.

| Case | Covered by |
|---|---|
| Sending a code for a valid phone number | `test/services/auth/firebase_auth_service_test.dart`, `test/features/auth/phone_sign_in_screen_test.dart` |
| Invalid phone number rejected client-side | `test/features/auth/phone_sign_in_screen_test.dart` |
| Invalid phone number rejected by Firebase | `test/core/errors/firebase_auth_error_mapper_test.dart`, `test/features/auth/phone_sign_in_screen_test.dart` |
| Auto-verification with no SMS signs in directly | `test/services/auth/firebase_auth_service_test.dart` |
| Correct code -> authenticated state | `test/features/auth/auth_flow_test.dart`, `test/features/auth/phone_sign_in_screen_test.dart` |
| Incorrect code -> clean error, verification ID retained for retry | `test/features/auth/auth_flow_test.dart`, `test/features/auth/phone_sign_in_screen_test.dart` |
| Resend code / edit phone number | `test/features/auth/phone_sign_in_screen_test.dart` |
| Redirect target survives the sign-in detour | `test/features/auth/phone_sign_in_screen_test.dart` |
| Successful logout -> unauthenticated state | `test/features/auth/auth_flow_test.dart` |
| Valid Firebase token reaches FastAPI | `test/core/network/api_client_test.dart` (transport layer) + `test/integration/backend_connectivity_test.dart` (live backend, manual) |
| `GET /users/me` succeeds | `test/features/auth/current_ego_user_controller_test.dart` (mocked - blocked server-side by the `firebase_uid` gap, see "FastAPI integration" above) |
| Invalid/expired auth handled appropriately | `test/features/auth/current_ego_user_controller_test.dart` + `test/integration/backend_connectivity_test.dart` |

A real bug this change's test suite found and fixed while rewriting:
none new - the phone/OTP screens reused the existing
`SingleChildScrollView` overflow fix from the original email/password
screens.
