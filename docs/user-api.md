# EGO User/Profile API

The first complete API vertical slice through the whole backend
architecture - proves every layer built in Tasks 2-8 actually connects
end to end. Covers `GET`/`PATCH /api/v1/users/me` only; formal
request/response contract lives in `docs/api-contract.md` (kept in sync
with this document and the actual implementation).

## Purpose

Lets an authenticated EGO user (worker or hiring party) read and update
their own core profile - the `USER` entity (`app/models/user.py`):
`phone`, `language`, `role`, `kyc_status`, `created_at`, `dob`. Nothing
about Worker-specific or HiringParty-specific profile data (`app/models/worker.py`/
`business.py`) is touched here - explicitly out of scope for this task
("Do NOT implement Worker APIs, Business APIs...").

## Relationship to Firebase Authentication

```
Flutter -> Firebase Auth SDK -> Firebase ID Token
        -> Authorization: Bearer <token> -> FastAPI
        -> get_current_user() dependency (app/auth/dependencies.py, Task 8)
           1. Verify the Firebase ID token (Firebase Admin SDK)
           2. Extract the Firebase UID from the verified token
           3. [BLOCKED] Look up the EGO User for that UID
        -> User/Profile route (this task)
```

Both endpoints depend on `get_current_user`, **not** `get_current_firebase_user`
directly - the route handlers never see a raw Firebase token or UID, only
(once step 3 above is unblocked) a resolved `User` ORM instance. The
client never supplies a user ID anywhere - not in the URL, not in the
body, not in a header. See docs/authentication.md for the full picture,
including exactly why step 3 is blocked and what's needed to unblock it.

## Complete request flow (verified, no shortcuts - Step 6 of this task)

```
Flutter
  -> Firebase ID Token (Authorization: Bearer ...)
  -> FastAPI route (app/api/v1/endpoints/users.py)
  -> get_current_user dependency (app/auth/dependencies.py)
  -> Pydantic request schema (UserUpdate, for PATCH - app/schemas/user.py)
  -> UserService (app/services/user_service.py)
  -> UserRepository (app/repositories/user_repository.py)
  -> SQLAlchemy (app/models/user.py)
  -> Supabase PostgreSQL
  -> (response) Pydantic UserResponse -> FastAPI -> Flutter
```

`app/api/v1/endpoints/users.py` imports only `UserService`, the Pydantic
schemas, `get_current_user`, and `DBSession` - no repository import, no
SQLAlchemy import, no raw SQL, no Supabase SDK. Verified by inspection of
the file (11 lines of actual logic) and by the fact that every DB-backed
test in `tests/test_users_api.py` goes through a real Postgres instance -
if the route bypassed the service/repository layers, mocking
`get_current_user`/`get_db` the way those tests do wouldn't produce
correct, persisted results.

## Authentication

Required on both endpoints. See docs/authentication.md for the full
mechanism. Summary: `Authorization: Bearer <Firebase ID Token>`, verified
server-side via the Firebase Admin SDK, never trusting a client-supplied
UID.

**Current limitation** (not introduced by this task - inherited from Task
8, propagates here): the EGO-user-lookup step is not yet possible (no
`firebase_uid` column exists on `users`). Both endpoints are fully
implemented and correctly wired, but currently always return `501` once
authentication itself succeeds. See "AUTHENTICATION SCHEMA DECISION
REQUIRED" in docs/authentication.md - unchanged by this task, just now
also blocking these two endpoints specifically.

## GET /api/v1/users/me

Returns the caller's own profile. No request body, no query parameters.

### Example request

```bash
curl -X GET https://api.example.com/api/v1/users/me \
  -H "Authorization: Bearer <Firebase ID Token>"
```

### Example response (200 - once unblocked)

```json
{
  "user_id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
  "phone": "+919876543210",
  "language": "en",
  "role": "worker",
  "kyc_status": "pending",
  "created_at": "2026-08-11T00:00:00Z",
  "dob": null
}
```

### Example response today (501 - see limitation above)

```json
{
  "detail": "No EGO account could be resolved for this Firebase identity: the database has no field mapping Firebase users to EGO users yet. See docs/authentication.md."
}
```

## PATCH /api/v1/users/me

Partially updates the caller's own profile. Only `language` and `dob` are
writable (Task 5's existing `UserUpdate` schema - reused as-is, not
modified for this task). `phone`, `role`, `kyc_status` are identity/system
fields and cannot be changed through this endpoint at all (see
docs/api-schema-design.md Section 5 for why, unchanged here).

### Example request

```bash
curl -X PATCH https://api.example.com/api/v1/users/me \
  -H "Authorization: Bearer <Firebase ID Token>" \
  -H "Content-Type: application/json" \
  -d '{"language": "hi"}'
```

### Example response (200 - once unblocked)

```json
{
  "user_id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
  "phone": "+919876543210",
  "language": "hi",
  "role": "worker",
  "kyc_status": "pending",
  "created_at": "2026-08-11T00:00:00Z",
  "dob": null
}
```

### Example: rejected field (422)

```bash
curl -X PATCH https://api.example.com/api/v1/users/me \
  -H "Authorization: Bearer <Firebase ID Token>" \
  -H "Content-Type: application/json" \
  -d '{"phone": "+15559999999"}'
```

```json
{
  "detail": [
    {
      "type": "extra_forbidden",
      "loc": ["body", "phone"],
      "msg": "Extra inputs are not permitted",
      "input": "+15559999999"
    }
  ]
}
```

## Errors

Full table in docs/api-contract.md. Summary: `401` (auth failures),
`422` (validation / rejected fields / business-rule violations - the last
of these always returns a generic message, never raw DB error text),
`501` (the documented mapping gap), `500` (unexpected server errors, never
with a leaked stack trace when `DEBUG=false`).

## Manual verification (Step 7)

- **Swagger UI**: `http://localhost:8000/docs` - both endpoints appear
  under the "users" tag, fully documented (request/response schemas,
  the `Authorize` button accepts a bearer token). Verified working
  (`GET /docs` → `200`) during this task.
- **Postman**: no Postman collection exists yet in this project (checked -
  none found), so per this task's instructions ("if Postman is already
  configured...") nothing was added. Swagger/OpenAPI (`/openapi.json`)
  is the current source of truth for manually exploring the API.

## Testing

`tests/test_users_api.py` (9 tests) + updated `tests/test_auth.py` (13
tests, now pointed at `/api/v1/users/me` since it supersedes the old
temporary `/api/v1/auth/me`). See docs/api-contract.md for the full
error/status table these tests verify, and the module docstring in
`tests/test_users_api.py` for why two different HTTP client strategies
(mocked-Firebase vs. dependency-override-with-real-test-database) are
used for different test cases.
