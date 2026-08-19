# EGO Authentication (Firebase)

Documents `backend/app/auth/` and `backend/app/core/firebase.py` - Firebase
Authentication integration for the EGO FastAPI backend.

```
Flutter -> Firebase Authentication -> Firebase ID Token
              -> Authorization: Bearer <token> -> FastAPI
              -> Firebase Admin SDK verifies token -> Firebase UID
              -> [BLOCKED - see below] -> Supabase User
```

**Firebase Authentication owns identity** (sign-up/sign-in, password/OTP/
social login, token issuance). **FastAPI protects EGO's own APIs** and maps
a verified identity onto EGO's own data. **Supabase PostgreSQL remains the
source of truth for all application data** - no user/business/worker data
was moved into Firebase, and nothing here creates or reads Firebase
Firestore/Realtime Database.

## ⚠️ AUTHENTICATION SCHEMA DECISION REQUIRED

**This is the most important thing in this document.** Per Step 1/4 of
this task, `app/models/user.py` (and the ER diagram, and
`docs/database-design.md`) were inspected before writing any code. The
`USER` entity has exactly these fields: `userId, phone, language, role,
kycStatus, createdAt, dob`. **There is no field anywhere to store or query
a Firebase UID (or any other external-auth identifier).**

Per the task's explicit instruction ("If the current database design does
NOT contain a suitable field, DO NOT modify the schema automatically...
report... explain exactly what field is needed and why"), **no schema
change was made.** Instead:

- Everything that does NOT require this mapping is fully implemented and
  working: Firebase Admin SDK setup, `get_current_firebase_user()` (full
  token verification, all error cases), the protected endpoint's (now
  `/api/v1/users/me`, see the Task 9 update note below) request handling
  up to the mapping step, and all of that is tested.
- `get_current_user()` (Step 5) - which is supposed to look up "the EGO
  User for this Firebase UID" - is implemented up to exactly that point,
  and then deliberately raises a clear, dedicated
  `UserMappingNotConfiguredError` (HTTP 501) rather than either being left
  unimplemented, or silently guessing a workaround (e.g. matching on
  `phone` - which would incorrectly assume Firebase phone-auth
  specifically, when Firebase also supports email/social/anonymous login,
  and `phone` is meant to be an EGO-collected profile field, not
  necessarily identical to whatever Firebase happens to report).
- Step 6 (user creation/sync on first login) is likewise not implemented -
  it has the exact same root blocker (can't check "does a User already
  exist for this Firebase UID" without a field to check).

### What's needed to unblock this

Add one column to `users` (`app/models/user.py`), for example:

```python
firebase_uid: Mapped[str] = mapped_column(String(128), unique=True, nullable=True, index=True)
```

- **Type**: `String` - Firebase UIDs are opaque alphanumeric strings (not
  UUIDs), typically ≤128 characters.
- **`unique=True`**: one Firebase identity should map to at most one EGO
  User (mirrors how `phone` is already unique).
- **`nullable=True`**: needed if any EGO User could ever exist without a
  linked Firebase identity (e.g. admin-created records) - **or `False`
  if every User must always originate from a Firebase sign-in**; this
  choice is itself part of the decision needed, not assumed here.
- Plus an Alembic migration (`alembic revision --autogenerate`) to add the
  column - **not created in this task**, since it depends on the decision
  above.

Once that field exists, exactly two things change (both already have a
docstring at the exact spot to edit, in `app/auth/dependencies.py` and
`app/repositories/user_repository.py`):

```python
# app/repositories/user_repository.py - add:
async def get_by_firebase_uid(self, firebase_uid: str) -> User | None:
    result = await self.session.execute(select(User).where(User.firebase_uid == firebase_uid))
    return result.scalar_one_or_none()

# app/auth/dependencies.py get_current_user() - replace the raise with:
user = await UserRepository(session).get_by_firebase_uid(firebase_user.uid)
if user is None:
    raise EgoUserNotFoundError()  # or trigger Step 6's sync flow, if approved
return user
```

## Mobile authentication (Flutter side - not implemented here)

```
Flutter app -> Firebase Authentication SDK -> user signs in (phone/email/etc.)
            -> Firebase issues an ID Token (a short-lived signed JWT)
            -> Flutter attaches it to every EGO API request:
               Authorization: Bearer <Firebase ID Token>
```

Nothing on the Flutter side was implemented in this task (explicitly out
of scope) - this section documents the expected contract only.

## Backend authentication (this task)

```
Authorization: Bearer <token>
    -> app/auth/dependencies.py: get_current_firebase_user(request)
       - reads the Authorization header
       - rejects missing/malformed headers
       - verifies the token via Firebase Admin SDK (app/core/firebase.py)
       - rejects invalid/expired/revoked tokens
       - returns a FirebaseUser (uid, phone_number, email, email_verified)
    -> get_current_user(firebase_user, session)
       - BLOCKED: see "AUTHENTICATION SCHEMA DECISION REQUIRED" above
```

### Environment variables

Added to `.env.example` (Step 2) - real values are never committed:

| Variable | Purpose |
|---|---|
| `FIREBASE_CREDENTIALS_JSON` | Full Firebase service-account JSON, as a single-line string. Use on hosting platforms where you set secrets as env vars. |
| `FIREBASE_CREDENTIALS_FILE` | Filesystem path to a service-account JSON file. For local development. |

Set exactly one. Get the service-account JSON from **Firebase Console >
Project Settings > Service accounts > Generate new private key**.
`.gitignore` was updated with `firebase-service-account*.json` and
`*firebase*credentials*.json` patterns so an accidentally-placed
credentials file in the repo root won't get committed.

`app/core/firebase.py` (`get_firebase_app()`) reads whichever variable is
set and initializes the Firebase Admin SDK exactly once (`@lru_cache`),
raising a clear `RuntimeError` if neither is configured - this is a
**server misconfiguration**, and is handled as such (see Error handling
below), not disguised as a client auth failure.

### Authentication dependency: `get_current_firebase_user`

`app/auth/dependencies.py`. Reads `request.headers["Authorization"]`
directly (not FastAPI's `HTTPBearer` security utility) specifically so
"header missing" and "header malformed" can be distinguished and tested
separately, per Step 3's numbered requirements:

1. Missing header -> `MissingAuthorizationHeaderError` (401)
2. Present but not `Bearer <token>` shape (wrong scheme, empty token) ->
   `MalformedAuthorizationHeaderError` (401)
3. `firebase_admin.auth.verify_id_token(token, check_revoked=True)`:
   - `ExpiredIdTokenError` -> `ExpiredTokenError` (401)
   - `RevokedIdTokenError` -> `RevokedTokenError` (401) - only checked
     because `check_revoked=True` is passed; this makes one extra network
     call to Firebase per verification specifically to support this case
   - `InvalidIdTokenError` (base class of the two above - caught last) ->
     `InvalidTokenError` (401)
   - `CertificateFetchError` (Firebase's public-key fetch failed - a
     transient infra issue, not a bad token) -> `InvalidTokenError` with a
     "try again shortly" message (401)
4. Returns a `FirebaseUser` (`app/auth/schemas.py`) built from only the
   claims the backend actually uses (`uid`, `phone_number`, `email`,
   `email_verified`) - not the raw decoded-token dict.

**Deliberately no blanket `except Exception`.** Anything other than the
specific Firebase failures above (e.g. the SDK not being configured at
all) is a server bug, not a client auth failure - it's left to propagate
to the app's existing generic exception handler
(`app/core/exceptions.py`, Task 2), which returns a safe, generic 500.
Verified manually: with `FIREBASE_CREDENTIALS_*` unset, a request now
correctly gets a 500 (not a misleading 401 "invalid token").

### Current-user dependency: `get_current_user`

Chains off `get_current_firebase_user` via `Depends(...)`. Its final step
(the EGO User lookup) is blocked - see the callout above. Protected routes
are meant to depend on this (not `get_current_firebase_user` directly)
once unblocked, so they receive an EGO `User` ORM instance rather than
repeatedly handling Firebase tokens themselves.

### The protected endpoint (Step 8)

> **Updated in Task 9**: the temporary `GET /api/v1/auth/me` endpoint
> created in this task was superseded by the permanent
> `GET /api/v1/users/me` (and its counterpart `PATCH /api/v1/users/me`) -
> see docs/user-api.md and docs/api-contract.md. `app/api/v1/endpoints/auth.py`
> no longer exists; `app/api/v1/endpoints/users.py` is its replacement.
> Everything below about the dependency chain itself is unchanged.

`app/api/v1/endpoints/users.py`, mounted at `GET /api/v1/users/me`,
`response_model=UserResponse` (the existing Pydantic schema from Task 5 -
not a new one, and not the raw SQLAlchemy `User` model). Depends on
`get_current_user`, so hitting it today: verifies the token (proving that
part works end-to-end), then returns `501` at the mapping step. This is
the correct, honest current behavior, not a bug - see the tests below,
which assert exactly this.

## Error handling

`app/auth/exceptions.py` - every exception extends
`app.core.exceptions.AppException` (Task 2) directly, so the app's
already-registered exception handler turns them into JSON responses
without any new handler registration:

| Exception | HTTP status | Case |
|---|---|---|
| `MissingAuthorizationHeaderError` | 401 | No `Authorization` header |
| `MalformedAuthorizationHeaderError` | 401 | Header present, wrong shape |
| `InvalidTokenError` | 401 | Signature/claims invalid, or verification failed unexpectedly |
| `ExpiredTokenError` | 401 | Token past its expiry |
| `RevokedTokenError` | 401 | Token revoked (user disabled/deleted, or explicitly revoked) |
| `FirebaseUserNotFoundError` | 401 | Defined for future use - see note below |
| `EgoUserNotFoundError` | 401 | Defined for future use - raised once the schema gap is resolved |
| `UserMappingNotConfiguredError` | 501 | The server itself can't complete the mapping yet (not the client's fault) |

**Every `detail` message is a static, generic string** - never
`str(firebase_exception)` - so internal Firebase SDK details (cert URLs,
internal error codes, etc.) are never exposed to the client (Step 7/9).

**Note on `FirebaseUserNotFoundError`**: this would come from an *extra*
call to `firebase_admin.auth.get_user(uid)` after token verification, to
confirm the Firebase user record itself still exists. Not made by default:
`verify_id_token(..., check_revoked=True)` already checks Firebase's
revocation list, which is updated when a user is disabled/deleted - so the
common case is already covered by `RevokedTokenError`, and adding a second
Firebase network round-trip to every single authenticated request for a
largely-redundant guarantee wasn't judged worth the cost. The exception
class exists and is exported, ready to use if stricter guarantees are
needed later.

### A note on `DEBUG` and error responses

Discovered while testing this task, worth documenting prominently:
Starlette's debug mode (`app.debug=True`, driven by the `DEBUG` env var -
`app/main.py`, Task 2) shows a **raw Python traceback** for unhandled
exceptions, bypassing the app's registered generic-exception handler
entirely - this is intentional Starlette/FastAPI behavior for local
development, not a bug introduced here. Verified directly: with
`DEBUG=true` (the local-dev default in `.env.example`), an unconfigured
Firebase SDK produced a full traceback in the HTTP response; with
`DEBUG=false`, the same request correctly returned the safe
`{"detail": "Internal server error"}`. **`DEBUG` must be `false` in any
deployed environment** - this was already implicitly true before this
task, but authentication code is exactly the kind of code where a leaked
traceback matters most, so it's called out here explicitly.

## Security considerations (Step 9)

- Firebase Admin credentials are loaded server-side only, from environment
  variables (`FIREBASE_CREDENTIALS_JSON`/`FIREBASE_CREDENTIALS_FILE`) -
  never hardcoded, never sent to Flutter, never logged.
- Firebase ID tokens are never stored in PostgreSQL - `get_current_firebase_user`
  verifies a token and discards it; only the resulting claims
  (`FirebaseUser`) are used in-process, never persisted.
- Neither the raw Authorization header nor the token value is logged
  anywhere - checked directly:
  `tests/test_auth.py::test_valid_token_passes_verification` captures all
  log output for a request with a distinctive token value and asserts it
  never appears in any log record.
- The Firebase UID always comes from the **verified token's claims**
  (`decoded["uid"]`), never from anything client-supplied in the request
  body or query string - there is no code path anywhere that accepts a
  UID as an unverified input.
- CORS configuration (`app/main.py`, `app/core/config.py`) was **not
  touched** in this task.
- `.gitignore` covers `.env` (already, since Task 2) and now also
  Firebase service-account JSON file patterns.

## Testing (Step 10)

`tests/test_auth.py`, 13 tests, all passing - never uses real Firebase
credentials or makes real network calls:
`app.auth.dependencies.get_firebase_app` and
`app.auth.dependencies.firebase_auth.verify_id_token` are both mocked via
`unittest.mock.patch`, and every test drives the **real**
`GET /api/v1/users/me` endpoint (updated in Task 9 - see the note above)
through FastAPI's `TestClient` - so the full dependency chain (header
parsing, token verification, error translation, routing) is exercised,
not just an isolated function.

| Case (Step 10) | Test |
|---|---|
| 1. Missing Authorization header | `test_missing_authorization_header` |
| 2. Malformed Authorization header | `test_malformed_authorization_header` (5 variants) |
| 3. Invalid token | `test_invalid_token` |
| 4. Expired token | `test_expired_token` (+ `test_revoked_token`) |
| 5. Valid token | `test_valid_token_passes_verification` (also asserts the token value never appears in logs) |
| 6. Firebase UID not linked to an EGO User | `test_uid_not_linked_and_uid_linked_are_currently_indistinguishable` |
| 7. Valid token mapped to an EGO User | *(same test as #6)* - see below |
| 8. Protected endpoint without authentication | `test_protected_endpoint_without_authentication` |
| 9. Protected endpoint with authentication | `test_protected_endpoint_with_authentication_reaches_full_dependency_chain` |

**Why cases 6 and 7 are one test, not two**: they're currently
*indistinguishable* by design of the blocker - there is no field to check
"is this UID linked" one way or the other, so both a genuinely-unlinked
UID and a hypothetically-linked one produce the exact same 501. The test
documents this reality explicitly rather than pretending a distinction
exists that the code cannot make.

No Supabase-touching tests here beyond what FastAPI's normal dependency
resolution does (opening - never querying - a real `AsyncSession`, since
`get_current_user`'s signature still declares `session: DBSession` even
though it raises before using it). Verified: `public.users` row count and
table list on Supabase are unchanged before/after running this suite.

## Files created/modified

- `backend/app/core/firebase.py` (new) - Firebase Admin SDK init
- `backend/app/auth/{__init__,schemas,exceptions,dependencies}.py` (new)
- `backend/app/api/v1/endpoints/auth.py` (new) - `GET /api/v1/auth/me`
- `backend/app/api/v1/api.py` (modified) - registers the auth router
- `backend/app/core/config.py` (modified) - `FIREBASE_CREDENTIALS_JSON`/`FIREBASE_CREDENTIALS_FILE` settings
- `backend/requirements.txt` (modified) - `firebase-admin==6.6.0`
- `backend/.env.example` (modified) - Firebase placeholders
- `backend/.gitignore` (modified) - Firebase credential file patterns
- `backend/tests/test_auth.py` (new)
