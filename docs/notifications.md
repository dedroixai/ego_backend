# EGO Firebase Cloud Messaging Notifications (Task 21)

Event-driven push notifications for the three MVP events: a worker
applies, a business accepts, a business rejects. Chat, email/SMS/WhatsApp
notifications, AI matching, and an admin dashboard are explicitly out of
scope - separate future tasks.

---

## 1. Architecture

```
Business/Worker Action (Flutter)
    |
    v
FastAPI route (jobs.py / applications.py - unchanged)
    |
    v
JobMatchService (apply_to_job / review_application)
    |
    v
Database transaction - COMMITTED first (Step 9)
    |
    v
NotificationService.notify() - persists a Notification row,
    then delegates to PushService
    |
    v
PushService -> firebase_admin.messaging -> FCM -> device(s)
```

**Flutter never decides who gets notified or when** - it only obtains a
device token, hands it to the backend, and displays/routes whatever
arrives. Every notification is triggered by a real, already-committed
backend business action - never by a client-side guess.

| Layer | Responsibility |
|---|---|
| Flutter | Obtain FCM token, request permission, register the token, receive/display/route notifications |
| FastAPI | Decide WHEN, decide WHO, generate content, send via Firebase Admin SDK |
| Supabase PostgreSQL | `device_tokens` (who to reach) + `notifications` (in-app history) |
| Firebase Cloud Messaging | Actual push delivery |

## Step 1 finding: no duplicate Firebase initialization

`app/core/firebase.py`'s `get_firebase_app()` (an `lru_cache`d singleton,
built in an earlier task for Firebase ID-token verification) is reused
as-is for `firebase_admin.messaging` too - **no second Firebase Admin SDK
initialization was created**. Same credentials, same app, a different
module (`firebase_admin.messaging`) of the same already-installed
`firebase-admin` Python package - no new dependency.

Also found during Step 1: a `Notification` model/repository/service
**already existed** (an earlier task built the persistence/read side -
list, mark-read, dismiss - but explicitly deferred creation logic and
route exposure, by its own module docstring). This task is what that
prior task deferred - `NotificationService.notify()` is the creation
logic, and `GET/PATCH/DELETE /api/v1/notifications` is the first route
exposure.

---

## 2. Device-token architecture (Step 3)

No device-token table existed before this task - added, following this
project's standing "flag clearly, adopt provisionally" discipline for
anything absent from both diagrams (same treatment as
`Worker.profile_image_url` - see docs/storage-architecture.md).

`device_tokens` (`app/models/device_token.py`):

| Column | Type | Notes |
|---|---|---|
| `device_token_id` | UUID (PK) | |
| `user_id` | UUID (FK -> `users.user_id`) | plain FK, NOT unique |
| `token` | `VARCHAR(4096)`, UNIQUE | |
| `platform` | `VARCHAR(20)` | `android`/`ios`/`web` in practice; not an enforced enum (same "no invented enum" discipline as `Job.status`) |
| `created_at` / `updated_at` | `TIMESTAMPTZ` | |

**ONE USER -> MANY DEVICE TOKENS** (Step 3's explicit requirement): `user_id`
is a plain foreign key, not unique - a user signed in on two phones has
two rows. `token` itself IS unique - the same physical device/app-install
maps to exactly one row, so re-registering (a fresh launch, or a
token-refresh event) updates that row rather than accumulating
duplicates.

---

## 3. Token registration (Step 4)

```
Flutter: NotificationService.getToken()
    -> DeviceTokenRepository.registerToken(token, platform)
    -> POST /api/v1/device-tokens { token, platform }
    -> FastAPI: get_current_user (Firebase UID -> EGO User)
    -> DeviceTokenService.register(user_id, token, platform)
    -> Supabase
```

`DeviceTokenRegister` (the request schema) has **no `user_id` field at
all** - ownership is always derived from the authenticated Firebase
identity (`current_user.user_id`), the same pattern every other
write endpoint in this API already uses. There is no code path by which
a client could register a token for someone else (Step 4/17).

`DeviceTokenService.register` is an **upsert by token value**: if the
token already exists (regardless of which user previously owned it - the
same physical device could later sign in as a different EGO account), it
is reassigned to the current requester; otherwise a new row is created.
The end state is always exactly one row per physical device/token.

Registration itself is triggered from `main.dart`'s app root
(`NotificationRegistrationController`, watched inside `EgoApp.build()`)
so it activates for the whole app session, not from any individual
screen (Step 19: "Do not put notification logic inside individual
screens").

## 4. Token refresh (Step 5)

FCM can invalidate a token at any time. `NotificationService.onTokenRefresh`
(a thin proxy over `FirebaseMessaging.instance.onTokenRefresh`) is
subscribed to right after the initial registration succeeds; every new
value is registered via the exact same `POST /device-tokens` call
(the upsert above). There is no API to learn the OLD token's value -
Firebase's own SDK doesn't expose it - so the old row is left to be
cleaned up naturally the next time a push actually targets it and FCM
reports it `Unregistered` (Step 15's invalid-token cleanup, below) -
this is the standard, expected FCM lifecycle, not a gap.

## 5. Notification permissions (Step 6)

`NotificationService.permissionStatus()` checks
`FirebaseMessaging.instance.getNotificationSettings()` FIRST, WITHOUT
prompting. `requestPermission()` (which actually shows the OS dialog) is
only called when that status is `notDetermined`. An already-decided
`authorized`/`denied`/`provisional` is never re-prompted - satisfies "do
not repeatedly request permission every time the app opens" structurally,
not by remembering a flag.

A `denied` result stops registration silently - no token is sent, no
error is shown anywhere, and nothing else in the app is blocked or
degraded (verified by a dedicated widget test: the dashboard renders
normally with notifications denied).

---

## 6. Notification events (Step 7) - exactly three, MVP only

All three live in `JobMatchService` (`backend/app/services/job_match_service.py`)
- the same service that already owns the underlying business action, not
duplicated into a router:

| Event | Trigger | Recipient | Type | Message |
|---|---|---|---|---|
| Worker applies | `apply_to_job` | The job's owning business | `APPLICATION_RECEIVED` | `A worker applied to your job "{job.title}".` |
| Business accepts | `review_application(status="accepted")` | The applicant worker | `APPLICATION_ACCEPTED` | `Your application for "{job.title}" was accepted.` |
| Business rejects | `review_application(status="rejected")` | The applicant worker | `APPLICATION_REJECTED` | `Your application status for "{job.title}" was updated.` (Step 7's own suggested wording) |

`job.title` is the only "extra" detail included - it's already public
information (browsable via `GET /jobs` with no auth), never the other
party's name/identity/phone/financial details (Step 7/10: "Do not expose
sensitive information").

---

## 7. Notification service (Step 8)

Two collaborating classes, both server-side only:

- **`NotificationService`** (`app/services/notification_service.py`) -
  the single entry point every business-action service calls. `notify()`:
  1. Persists a `Notification` row (`is_read=False`) - the in-app
     history `/notifications` reads.
  2. Delegates actual delivery to `PushService`.
- **`PushService`** (`app/services/push_service.py`) - the ONLY file
  that imports `firebase_admin.messaging` anywhere in this codebase
  (Step 8: "Do NOT put FCM sending logic directly inside... routers" -
  applied to mean "inside any router OR scattered across services," not
  just literally routers). Finds every device token for the recipient,
  builds one `messaging.Message` per token, sends via
  `messaging.send_each` (one batched call, not one request per device),
  and handles invalid-token responses (Step 15, below).

```
JobMatchService.apply_to_job/.review_application
    -> NotificationService.notify()
    -> [persist Notification row]
    -> PushService.send_to_user()
    -> firebase_admin.messaging.send_each()
    -> FCM
```

No router ever imports `firebase_admin.messaging` or `PushService`
directly - `jobs.py`/`applications.py` are completely unchanged by this
task except for what `JobMatchService` does internally.

## 8. Notification payload (Step 10)

```json
{
  "type": "APPLICATION_RECEIVED",
  "entity_type": "job_match",
  "entity_id": "<uuid>"
}
```

This is FCM's **data payload** (`RemoteMessage.data` in Flutter) -
alongside a separate `notification` block (`title`/`body`) that's what
the OS displays in the tray. Exactly the three fields Step 10 asks for,
nothing more - no worker/business name, no job budget, no phone number.
`type` is one of the three constants in section 6; `entity_type` is
always `"job_match"` today (the only entity these three events are ever
about).

---

## 9. Foreground behavior (Step 12)

`PushNotificationListener` (`lib/features/notifications/push_notification_listener.dart`)
wraps the whole app (`main.dart`'s `MaterialApp.router` `builder`) and
listens to `FirebaseMessaging.onMessage`. On a foreground message, shows
a non-blocking `SnackBar` (via a root-level `scaffoldMessengerKey`, so it
works regardless of which screen is currently showing) with a "View"
action that reuses the same tap-navigation logic a real OS-tray tap uses.

iOS's own foreground banner is explicitly suppressed
(`NotificationService.initialize()` ->
`setForegroundNotificationPresentationOptions(alert: false, ...)`) so
this in-app `SnackBar` is the only foreground UI - never a duplicate
notification. Android has no equivalent OS-tray foreground display to
suppress (a `notification`-payload FCM message shown while the app has
an active `onMessage` listener is never separately surfaced by the OS on
Android).

## 10. Background behavior (Step 13)

Handled automatically by the FCM SDK for backgrounded/terminated apps -
every message this backend sends includes BOTH a `notification` block
(title/body) and the `data` payload, and the OS displays the
`notification` block in the system tray with no custom Flutter code
required for that display itself. No background message handler
(`FirebaseMessaging.onBackgroundMessage`) was registered - one is only
needed for background DATA processing (e.g. silently updating local
state before the user opens the app), which isn't required for this
MVP's three events; adding one would be complexity with no corresponding
requirement.

## 11. Notification tap navigation (Step 11)

One pure function, `notificationRoutePath()`
(`lib/features/notifications/notification_route_mapper.dart`), used by
BOTH tap paths so there's exactly one mapping to keep correct:

| Type | Route |
|---|---|
| `APPLICATION_RECEIVED` | `/business/applications/:id` (Task 19's Application Details screen) |
| `APPLICATION_ACCEPTED` / `APPLICATION_REJECTED` | `/applications` (Worker's My Applications - the status is already visible directly in that list, Task 17/19) |

Two entry points, one mapper:
- **App already running** (backgrounded or foregrounded) -
  `FirebaseMessaging.onMessageOpenedApp`.
- **App launched from terminated by the tap** -
  `FirebaseMessaging.instance.getInitialMessage()`, checked once at
  startup.

**Graceful fallback** (Step 11's "if the relevant entity no longer
exists"): satisfied by REUSING existing error handling, not duplicating
it - `ApplicationDetailsScreen` (Task 19) already renders a clean "This
application could not be found." state for a `404`, so navigating there
with a stale `entity_id` degrades gracefully for free. An unrecognized
`type` (or a required `entity_id` missing) makes the mapper return `null`,
which both callers treat as "do nothing" - never a crash.

---

## 12. Notification center (Step 14)

`/notifications` (`lib/features/notifications/notifications_screen.dart`) -
built because the underlying `notifications` table, repository, and
service **already existed** before this task (Step 14's own conditional:
"if the architecture already has a notifications table, implement
`/notifications`"). Deliberately minimal per Step 14's other half ("do
NOT build a complex notification system"): one list, unread indicator,
tap to mark-read-and-navigate (reusing the same route mapper as a push
tap), pull to refresh. No filtering UI, no pagination controls, no bulk
actions. Reached via a bell icon in the dashboard's AppBar, shown only
when signed in.

---

## 13. Invalid token cleanup (Step 15)

`PushService._send` inspects every `SendResponse` in FCM's
`BatchResponse`. When a response's `exception` is a
`messaging.UnregisteredError`, that ONE token is deleted
(`DeviceTokenRepository.delete_by_token`) - never every token belonging
to that user. Any other delivery failure is logged and left alone (not
treated as invalid - a transient FCM error shouldn't delete a
potentially-still-valid token). Verified by a backend test that seeds
two tokens for one user, makes one of them fail as `Unregistered`, and
confirms only that one is removed.

## 14. Failure handling (Steps 9/18)

**Notification dispatch only ever happens AFTER the triggering
transaction has committed** - `apply_to_job`/`review_application` both
call `self._commit()` first; the `notify()` call is the next statement,
wrapped in its own `try/except Exception` that logs and never re-raises.
`PushService` itself never raises at all (every failure mode - FCM
unreachable, a malformed token, an unexpected library error - is caught
and logged internally). Verified by a backend test that makes
`messaging.send_each` raise `RuntimeError("FCM is down")` entirely and
confirms the application was still created successfully (`201`, `status:
"pending"`, persisted in the database) despite the notification layer
failing completely.

---

## 15. Multi-device (Step 16)

`PushService.send_to_user` fetches EVERY token for a user
(`DeviceTokenRepository.list_by_user`) and sends one `Message` per token
in a single `send_each` batch call - never just the most-recently
registered one. Registering a second device's token never overwrites the
first (see section 2 - `user_id` is a plain, non-unique FK).

---

## 16. Security (Step 17)

- Firebase Admin credentials are loaded server-side only
  (`FIREBASE_CREDENTIALS_JSON`/`FIREBASE_CREDENTIALS_FILE`, never
  committed - unchanged from the existing auth setup) and **never
  referenced anywhere in `mobile/`** - Flutter only ever talks to
  `firebase_messaging` (the client SDK, public config only) and this
  app's own FastAPI backend.
- A user cannot register a device token for anyone else -
  `DeviceTokenRegister` has no `user_id` field; ownership is always
  `current_user.user_id`.
- There is no client-facing "send a notification" endpoint anywhere -
  the only way a notification is ever created is as a side effect of a
  real, authorized business action inside `JobMatchService`.
- Recipients are always derived from real backend relationships
  (`job.hiring_party_id`, `match.worker_id`) - never anything
  client-supplied.
- The push payload contains only `type`/`entity_type`/`entity_id` plus a
  message referencing the job's already-public title - no names, phone
  numbers, or financial data.

---

## Tests

**Backend** (`backend/tests/test_notification_events.py`, 7 tests - `firebase_admin.messaging.send_each`
mocked; no FCM emulator exists, unlike Firebase Storage's real emulator
verification in Task 20): application creation notifies the owning
business with the right type/entity/message; a different business never
receives it; acceptance/rejection each notify the worker with the right
type; an `Unregistered` token is removed while a valid sibling token is
untouched; a total notification-layer failure (`send_each` raising)
never rolls back the already-committed application; an end-to-end test
chains apply -> accept through the real HTTP routes (including
`GET /api/v1/notifications`), confirming both of a business's registered
devices receive the push and the worker sees the acceptance afterward.
Full backend suite against the disposable test Postgres: **179 passed**
(the 2 pre-existing `test_database_connection.py` cases that dial the
real Supabase pooler directly are unrelated to this feature - they fail
in this sandbox from lack of network egress to Supabase, not from
anything introduced here).

**Flutter**: `NotificationService` unit tests (8, mocked
`FirebaseMessaging`) - initialize/permission/token/refresh/initial-message
delegation. `notification_route_mapper_test.dart` (5) - the pure tap
-> route mapping, including the "unknown type" and "missing entity id"
null-fallback cases. `notification_registration_controller_test.dart`
(4) - already-authorized registers immediately (a real bug was found and
fixed here: `ref.listen` alone never fires for the auth state a
controller inherits at build time, only for later transitions - the
exact same pitfall `CurrentEgoUserController`, Task 15, already had to
avoid); not-yet-determined prompts once then registers; denied leaves
the app fully usable; a token-refresh event re-registers.
`push_notification_listener_test.dart` (3) - a foreground message shows
the in-app `SnackBar`; a tap while running navigates; a tap that
cold-started the app (`getInitialMessage`) navigates too. Both of these
last two files depend on `test/test_support/test_app.dart`'s `TestApp`
actually mirroring `main.dart`'s real `EgoApp` root wiring
(`notificationRegistrationControllerProvider` watched,
`PushNotificationListener` wrapping the router) - `TestApp` was a
stand-in that had NOT been updated for this task's app-root changes, so
these controllers were silently never exercised by any widget test
until that gap was fixed. Full Flutter suite: **162 passed, 7 skipped**
(the skipped cases are the pre-existing live-backend integration tests
gated on `EGO_API_BASE_URL`, unrelated to this task), **0 failed** - the
`TestApp` fix introduced no regressions across the rest of the suite.

## Manual and end-to-end verification

Not performed with two real devices/accounts - the same sandbox
constraint as every prior task (no Android/iOS toolchain, no real
Firebase project configured here - see docs/flutter-development.md).
Additionally, and specifically for this task: the pre-existing
`users.firebase_uid` gap (documented since early backend tasks, still
unresolved) blocks `get_current_user` for any REAL Firebase-authenticated
request, which would block device-token registration itself end to end,
not just the notification-triggering actions. What WAS verified: the
full backend test suite against a real disposable Postgres (never
Supabase), and the full Flutter suite - both exercising the real code
paths this feature depends on, with only the external FCM call itself
mocked (there is no FCM emulator to verify against for real, unlike
Firebase Storage's rules in Task 20).

## Out of scope (unchanged from the task instructions)

Chat, email/SMS/WhatsApp notifications, AI matching, recommendation
engine, payments, KYC, Redis, Celery, and any admin dashboard.
