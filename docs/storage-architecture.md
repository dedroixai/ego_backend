# EGO Storage Architecture — Profile Images (Task 20)

Profile image/file handling via Firebase Storage. **Only profile images
are in scope** - KYC documents, resumes, certificates, contracts, chat
attachments, and payment receipts are explicitly deferred (they aren't
supported by the existing database/API design either - see
`docs/database-design.md`'s KYC section, unchanged by this task).

---

## Step 1 finding: no existing image field

Inspected `User`/`Worker`/`HiringParty` models, their Pydantic schemas,
`docs/database-design.md`, and both diagrams before writing any code - no
`profile_image_url`/`avatar_url`/`image_url`/`storage_path` (or
equivalent) field existed anywhere. The closest precedent,
`Worker.portfolioUrl`, is itself unimplemented (class-diagram-only,
flagged in `docs/database-design.md` Section 7.8). A new field genuinely
absent from BOTH diagrams was required - see "Schema addition" below for
how that was handled.

## Architecture (Step 2)

```
Flutter                          Firebase Storage
  │  1. picks/validates image        │  4. stores the binary
  │  2. uploads ───────────────────► │     (JPEG/PNG/WebP)
  │  3. gets a download URL ◄────────┘
  │
  │  5. PATCH /workers|businesses/me
  │     { profile_image_url: <url> }
  ▼
FastAPI                          Supabase PostgreSQL
  │  6. verifies ownership            │  7. stores ONLY the URL string
  │     (Firebase UID -> EGO User     │     (workers.profile_image_url /
  │      -> Worker/Business profile)  │      hiring_parties.profile_image_url)
  └──────────────────────────────────►┘
```

| Layer | Stores |
|---|---|
| **Firebase Authentication** | Identity - email/password credentials, Firebase UID. Unchanged by this task; this is what every ownership check below is ultimately anchored to. |
| **Firebase Storage** | The actual image binary (JPEG/PNG/WebP, ≤5 MB - Step 6). Nothing else. |
| **Supabase PostgreSQL** | `User`/`Worker`/`Business` profile data, plus ONE new nullable string column per profile table: the Firebase Storage **download URL** - never the binary, never a signed upload token, never anything requiring re-derivation. |
| **FastAPI** | Profile authorization/ownership (unchanged dependency chain: Firebase UID → EGO User → Worker/Business profile) and validates the URL is a plausible string (`max_length=2048`) - it never talks to Firebase Storage directly and never proxies the image bytes. |

**Why not PostgreSQL for the binary**: explicitly forbidden by this task,
and also the obvious architectural fit - Supabase Postgres is already the
single source of truth for structured relational data; large binary blobs
in a row bloat backups/replication and gain nothing a dedicated object
store doesn't already do better (CDN-friendly URLs, resumable uploads,
per-object access rules). Firebase Storage is the existing project's own
Firebase integration (Authentication) extended, not a new vendor.

## Schema addition (flagged, not silently invented)

`profile_image_url: VARCHAR(2048), nullable` was added to both `workers`
and `hiring_parties` (migration
`3a9b73f0c612_add_profile_image_url_to_workers_and_.py`). This is
**absent from both the ER and class diagrams** - flagged in
`docs/database-design.md` Sections 1.2/1.3 the same way every other
undiagrammed-but-necessary field has been throughout this project
(`Job.status`, the application status vocabulary, `Worker.portfolioUrl`).
Added because this task's own instructions explicitly require it ("Store
the Storage reference/path or public URL... document as an equivalent
field if one does not already exist"), not silently - see
`app/models/worker.py`/`app/models/business.py`'s doc comments for the
same reasoning inline.

No new endpoint was created to save it (Step 10) - `PATCH
/api/v1/workers/me` / `PATCH /api/v1/businesses/me` already existed
(Task 14) and already pass their request body's fields straight through
to the owning profile row; `profile_image_url` is just one more optional
field on `WorkerUpdate`/`HiringPartyUpdate`, submitted by the client only
*after* a Storage upload has already succeeded. Ownership is exactly as
strong as it already was for every other field on those endpoints: both
routes derive the target profile from `current_user.user_id` (Firebase
UID → EGO User), never from anything in the request body - there is no
`user_id`/`worker_id`/`business_id` field on either schema for a client to
even attempt to supply. Verified by 6 new backend tests, including two
that seed TWO users and confirm one's PATCH never touches the other's row
(`test_worker_cannot_set_another_workers_profile_image`,
`test_business_cannot_set_another_businesss_profile_image`).

## Necessary prerequisite: the Worker Profile screen

Step 7 ("Update the Worker Profile UI") assumed a real Worker Profile
screen already existed - it didn't (`/worker/profile` was still a
`PlaceholderScreen`; only Business Profile was built, Task 18). Confirmed
with the user before proceeding, then built as a direct mirror of the
already-established `BusinessProfileScreen` pattern -
`WorkerRepository`/`WorkerApiService`/`WorkerProfileStatusController` all
already existed (Tasks 14/16) and needed no changes beyond the new
`profileImageUrl` passthrough. See `docs/flutter-worker-flow.md`'s
updated "Worker Profile" section.

---

## Storage path structure (Step 4)

```
users/{firebase_uid}/profile/{worker|business}/avatar.{jpg|jpeg|png|webp}
```

Fixed, never random/generated - this is what lets security rules key off
`request.auth.uid` matching the `{firebase_uid}` segment, and what makes
"replace" a plain overwrite (see below). The `{worker|business}` segment
was added beyond the task's own illustrative
`users/{firebase_uid}/profile/avatar.jpg` example specifically to avoid a
subtle bug: a user with BOTH a Worker and a Business profile (the
architecture allows this) uploading a business logo would otherwise
silently overwrite their own worker photo at the same path. Still fully
owner-scoped and rule-simple - `ProfileImageOwner` (an enum, not a free
string) is the only thing that can appear in that segment
(`lib/services/storage/storage_service.dart`).

---

## Upload flow (Step 5)

```
Tap avatar -> StorageService.pickProfileImage() (OS image picker)
    -> StorageService.uploadProfileImage() (validate, THEN upload)
    -> Firebase Storage returns a download URL
    -> WorkerRepository/BusinessRepository.updateMyProfile(profileImageUrl: url)
    -> PATCH /api/v1/workers|businesses/me -> FastAPI -> Supabase
    -> profile status provider refreshed -> screen shows the new image
```

**The backend is never touched until the Storage upload has actually
succeeded** (Step 5's own requirement) - `uploadProfileImage()` either
returns a real URL or throws; the profile PATCH is the very next
statement in `WorkerProfileImageController`/`BusinessProfileImageController`,
never called speculatively. If Storage upload fails, no PATCH is sent, and
the previous profile state (including whatever image URL was already
saved) is untouched - no broken/partial URL is ever persisted.

Cancelling the OS picker is a silent no-op, not an error - `pickProfileImage()`
returning `null` short-circuits before `state` is ever touched.

### Validation (Step 6)

Before any network call, `StorageService._validate` checks, in order:
1. **Extension** - must be `jpg`/`jpeg`/`png`/`webp`.
2. **Non-empty**.
3. **Size** - ≤ 5 MB (`StorageService.maxImageBytes`).
4. **Actual content, not just the claimed extension** - a magic-byte sniff
   (JPEG `FF D8 FF`, PNG `89 50 4E 47`, WebP's `RIFF...WEBP` container) -
   this is what actually satisfies "do NOT accept arbitrary executable
   files": renaming `malware.exe` to `photo.jpg` passes the extension
   check but fails this one. Verified by a dedicated unit test.

An invalid selection throws a clean `InvalidImageException`/
`ImageTooLargeException` (`lib/core/errors/storage_exception.dart`) - a
separate, client-side-only exception hierarchy from `AppException` (Step
16: neither is ever a raw `FirebaseException`/`PlatformException`
string).

**Compression** (Step 6/19): `image_picker`'s own `maxWidth: 1024`,
`maxHeight: 1024`, `imageQuality: 85` (`StorageService.pickProfileImage`)
resize/recompress at pick time - deliberately used instead of adding a
separate image-compression package, appropriate for an MVP's "optimize
where practical" bar without extra dependency weight.

---

## Worker and Business image upload (Steps 7/8)

Identical architecture for both, sharing the ONE `StorageService` (Step
8: "Do not duplicate Storage logic unnecessarily") and the ONE
`ProfileAvatarPicker` widget (`lib/widgets/profile_avatar_picker.dart`) -
only the owning repository/status-provider and the Storage path's
`{worker|business}` segment differ, via two thin, otherwise-identical
`AsyncNotifier<void>` controllers
(`WorkerProfileImageController`/`BusinessProfileImageController`) - the
same established action-controller shape as every other write action in
this app since Task 15.

```
Widget (ProfileAvatarPicker tap)
    -> *ProfileImageController.pickAndUpload()
    -> StorageService (pick, validate, upload)
    -> *Repository.updateMyProfile(profileImageUrl: ...)
    -> ApiClient -> FastAPI -> Supabase
```

States shown (Step 7/9): idle (existing image or a placeholder icon),
loading (a spinner overlay on the avatar itself, both Accept-style
buttons/the avatar disabled while in flight), success (a `SnackBar`
confirmation + the new image visible immediately via the refreshed
profile), failure (a clean `SnackBar` error, avatar usable again - never
stuck).

---

## Public vs. private (Step 11)

**Public read**, owner-only write/delete. Profile images are meant to be
seen by people other than their owner - a Business reviewing a Worker
applicant's photo (Task 19's Applicants screen composes exactly this kind
of data already), a Worker viewing a Business's logo on a job listing.
Nothing about a profile photo is private in the way KYC documents would
be (explicitly out of scope here) - gating reads behind signed URLs would
add real complexity (URL expiry/refresh, an extra backend round-trip
just to view an already-public-facing photo) for no corresponding
product requirement. Enforced in `storage.rules`:

```
allow read: if true;
allow write: if request.auth != null && request.auth.uid == uid && ...
allow delete: if request.auth != null && request.auth.uid == uid;
```

---

## Replace / cleanup behavior (Step 12)

**There is no separate "delete the old image" step in the normal replace
flow, by design.** Because the Storage path is fixed
(`users/{uid}/profile/{owner}/avatar.{ext}`, never randomized/versioned),
uploading a new photo overwrites the exact same object Storage already
had - Firebase Storage's own `putData` is atomic (the object either fully
updates or the write fails; there is never a moment where the path exists
but is empty/corrupt). The backend PATCH that saves the new download URL
only happens *after* that overwrite succeeds, so:

- Upload fails → nothing changes (old image, old URL, both intact).
- Upload succeeds, PATCH fails → the new image now exists in Storage
  (technically "orphaned" relative to the DB, which still points at the
  old URL) but the user's profile is never left broken - this is the
  deliberately safe failure mode Step 12 asks for ("if deletion fails
  after the new image is saved, do not break the user's profile"),
  applied to the equivalent upload-side case.
- Both succeed → the new URL is saved; the "old" image at that same path
  no longer exists (it WAS the same object, now overwritten).

`StorageService.deleteProfileImage()` exists for a genuinely different
action - removing a photo entirely (going back to no-image) - not called
anywhere in the current replace flow, since replace never needs it.

---

## Security rules (Step 13) - verified against a real Storage emulator

`mobile/storage.rules`. Beyond code review, these were verified running
for real against the Firebase Storage emulator (`firebase emulators:start
--only storage`) using `@firebase/rules-unit-testing`, simulating
different authenticated/unauthenticated contexts against the actual
rules file - not just inspected by eye:

| Test | Result |
|---|---|
| User A can upload to User A's own profile path | ✅ PASS |
| User B cannot overwrite User A's profile image | ✅ PASS |
| User B cannot delete User A's profile image | ✅ PASS |
| Unauthenticated user cannot upload | ✅ PASS |
| Anyone (including unauthenticated) can read a profile image | ✅ PASS |
| A non-image content type is rejected, even for the owner | ✅ PASS |
| An oversized (>5 MB) file is rejected, even for the owner | ✅ PASS |

All 7 passed. This is genuine, tool-verified proof the rules do what this
document claims - not "reviewed by inspection."

## Backend security (Step 14)

Unchanged authorization chain, re-confirmed: `PATCH /workers/me` /
`PATCH /businesses/me` derive the target row from
`current_user.user_id` (Firebase UID → EGO User), exactly like every
other field on those endpoints - there is no code path anywhere that
reads a client-supplied `user_id`/`worker_id`/`business_id` for this or
any other field. A malicious client cannot change another user's image
URL, Storage path, or bypass profile ownership through this endpoint,
structurally (not just "checked and found fine") - the same guarantee
`docs/access-control.md` already documents for every other Worker/Business
field, now re-verified specifically for `profile_image_url` by two new
cross-user backend tests.

---

## Caching (Step 15)

`cached_network_image` - a profile image URL is fetched from the network
once and cached thereafter; navigating away and back (dashboard ↔
profile, Applicants list ↔ Application Details) never re-downloads the
same image. No custom CDN/caching layer was built (Step 15's own
instruction) - this is the standard, widely-used Flutter package for
exactly this need.

## Error handling (Step 16)

| Condition | Handling |
|---|---|
| Permission denied (Storage rules reject the write, or OS photo-access denied) | `StoragePermissionDeniedException` - "You do not have permission to do that." / "Photo access was denied. Please allow it in Settings." |
| Invalid image (wrong type, fails the magic-byte check) | `InvalidImageException` - "Please select a valid image file (JPG, PNG, or WebP)." |
| Too large | `ImageTooLargeException` - "This image is too large. Please choose one under 5 MB." |
| Upload failure (network, Storage SDK error) | `StorageNetworkException`/`StorageUnknownException` - clean generic messages, never a raw `FirebaseException` |
| Network failure | Same as above; `NetworkException` is what the FOLLOW-UP backend PATCH raises if that leg fails instead - the two hierarchies are distinguished by a Dart `switch` in each screen, both already UI-safe |
| Profile update (PATCH) failure after a successful upload | The existing `AppException` hierarchy (`error_mapper.dart`, unchanged) - the image is safely uploaded (see "Replace/cleanup" above); the screen shows the PATCH's real error |
| Missing/deleted image, invalid Storage reference | `CachedNetworkImage`'s `errorWidget` - shows the same placeholder icon a no-image profile shows, never a broken-image icon or a crash |

Nothing here ever surfaces a raw Firebase/Dart exception string - both
`StorageException` and `AppException` are UI-safe by construction, same
discipline as every prior task.

---

## Tests (Step 17)

**Worker (7/7)**: view without image, upload valid image, replace image,
invalid image rejected, oversized image rejected, upload failure
handled, profile metadata (`profile_image_url`) sent to the backend after
upload - `test/features/worker/worker_profile_screen_test.dart`.

**Business (5/5)**: view without image, upload valid logo, replace logo,
invalid image rejected, upload failure handled -
`test/features/business/business_profile_image_test.dart`.

**Security (3/3)**: covered at the layer each actually belongs to -
Storage-path ownership (User A cannot upload to/modify/delete User B's
Storage path) by the 7 real emulator tests above; backend reference
ownership (User A cannot modify User B's `profile_image_url` via the
API) by 2 new backend tests; unauthenticated upload failure by both the
emulator test suite and the existing `get_current_user` `401` behavior
(unchanged, already covered by every prior task's auth tests).

**`StorageService` unit tests (8)**
(`test/services/storage/storage_service_test.dart`): validation logic
(extension, magic-byte sniff, size, empty file) and the pick/upload
contract, independent of any screen.

Full suite: **backend 174/174 passing** (168 prior + 6 new), **Flutter
142 test groups passing** (122 prior + 20 new: 7 Worker + 5 Business + 8
`StorageService`).

---

## Manual device testing (Step 18) - sandbox constraints

**Not performed on a real Android device** - unchanged constraint from
every prior task in this project: no Android SDK/emulator and no real
Firebase project are configured in this sandbox (Firebase config files
are project-specific and never committed - see
`docs/flutter-development.md`'s "Firebase setup"). What WAS actually
verified in this environment, as faithful a substitute as is available
here:

- `flutter analyze` - clean.
- `flutter build web` - succeeds with the three new dependencies
  (`firebase_storage`, `image_picker`, `cached_network_image`) compiled in.
- The full automated test suite (above) - both backend and Flutter, real
  code paths, not mocks-all-the-way-down.
- **Real Firebase Storage emulator** - the one piece of this task that
  *can* be genuinely exercised without a real Firebase project (the
  emulator needs no live credentials), and was: `storage.rules` running
  for real, verified with actual simulated requests (Step 13's table
  above).

The literal "upload on a real device, close the app, reopen, confirm the
image persists" check requires a real Firebase project and a physical/
emulated Android device - both outside this sandbox, exactly like every
prior task's manual-testing sections. Nothing here claims otherwise.

## Storage cost awareness (Step 19)

- **Expected file size**: ≤5 MB hard cap enforced client-side
  (`StorageService.maxImageBytes`) and server-side (Storage rules,
  emulator-verified above); in practice, `image_picker`'s
  `maxWidth`/`maxHeight`/`imageQuality` settings mean a typical phone
  camera photo is re-encoded to roughly 100–400 KB before it's even
  validated, well under the cap.
- **Expected upload volume**: at most a handful of uploads per user for
  the MVP's actual use case (set a profile photo once, occasionally
  replace it) - not a per-session or high-frequency action.
- **Replacement behavior**: overwrites the same fixed path (see
  "Replace/cleanup" above) - a user who replaces their photo 10 times
  still only ever has ONE object in Storage for that profile, not 10.
  This is a direct, deliberate cost/simplicity win of the fixed-path
  design, not an afterthought.
- **Cleanup**: nothing to periodically clean up - no orphaned-object
  garbage collection job is needed for the common replace flow, since
  there's structurally only ever one live object per user per profile
  type. The one true orphan case (Storage upload succeeds, backend PATCH
  fails) is rare, bounded in size (≤5 MB), and self-resolves the next
  time that user successfully sets a profile image (same fixed path,
  overwritten again).

---

## Development configuration

Deploy the rules once a real Firebase project is configured (see
`docs/flutter-development.md`): add a `firebase.json` pointing
`storage.rules` at `mobile/storage.rules`, then
`firebase deploy --only storage`. To verify the rules locally without a
real project (as done for this task): `firebase emulators:start --only
storage` + `@firebase/rules-unit-testing` against `mobile/storage.rules`
directly - no live credentials needed.

## Out of scope (unchanged from the task instructions)

KYC documents, resumes, certificates, contracts, chat attachments,
payment receipts, notifications, AI matching, Redis, Celery, and any
admin dashboard.
