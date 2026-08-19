# EGO API Contract

Formal request/response contract for every implemented EGO API endpoint.
Currently: the User/Profile vertical slice (Task 9). Updated as further
API tasks add endpoints - this document must always match the actual
implementation exactly (verified against the live OpenAPI schema at
`/openapi.json` / Swagger UI at `/docs`).

Base URL: `{API_V1_PREFIX}` (default `/api/v1`, see `app/core/config.py`).

---

## GET /api/v1/users/me

Returns the profile of the currently authenticated EGO user.

| | |
|---|---|
| **Method** | `GET` |
| **URL** | `/api/v1/users/me` |
| **Authentication** | Required |
| **Request headers** | `Authorization: Bearer <Firebase ID Token>` (required) |
| **Request body** | None |
| **Success status** | `200 OK` |
| **Success response body** | `UserResponse` (see below) |

### Response body (`UserResponse`)

```json
{
  "user_id": "3fa85f64-5717-4562-b3fc-2c963f66afa6",
  "phone": "+919876543210",
  "language": "en",
  "role": "worker",
  "kyc_status": "pending",
  "created_at": "2026-08-11T00:00:00Z",
  "dob": "1995-01-01"
}
```

`dob` is `null` if not set. No other fields are present - in particular,
no Firebase UID, no internal/sensitive fields (see docs/api-schema-design.md
Section 5 for what's excluded and why).

### Errors

| Status | Cause | Response body |
|---|---|---|
| `401` | Missing `Authorization` header | `{"detail": "Missing Authorization header."}` |
| `401` | Header present but not `Bearer <token>` shape | `{"detail": "Authorization header must be in the form 'Bearer <token>'."}` |
| `401` | Token invalid / expired / revoked | `{"detail": "Invalid authentication token."}` / `"...has expired."` / `"...has been revoked."` |
| `501` | Token valid, but no EGO user can be resolved for it (**current, expected state - see below**) | `{"detail": "No EGO account could be resolved for this Firebase identity: ..."}` |
| `500` | Unexpected server error (e.g. Firebase Admin SDK misconfigured) | `{"detail": "Internal server error"}` |

**Important - read before testing**: as of this task, `GET /api/v1/users/me`
**always returns 501**, even with a perfectly valid Firebase token. This is
not a bug - see "AUTHENTICATION SCHEMA DECISION REQUIRED" in
docs/authentication.md: the `users` table has no field to map a Firebase
UID to an EGO user yet, so this step is implemented up to exactly that
point and stops there, honestly, rather than guessing a workaround. Every
other layer (auth header parsing, Firebase token verification, response
schema, error handling) is fully implemented and tested - see
docs/user-api.md.

---

## PATCH /api/v1/users/me

Updates profile fields on the currently authenticated EGO user.

| | |
|---|---|
| **Method** | `PATCH` |
| **URL** | `/api/v1/users/me` |
| **Authentication** | Required |
| **Request headers** | `Authorization: Bearer <Firebase ID Token>` (required), `Content-Type: application/json` |
| **Request body** | `UserUpdate` (see below) |
| **Success status** | `200 OK` |
| **Success response body** | `UserResponse` (same shape as `GET`, reflecting the update) |

### Request body (`UserUpdate`)

```json
{
  "language": "hi",
  "dob": "1995-01-01"
}
```

Both fields optional - send only what you want to change (partial
update). **No other field is accepted.** `phone`, `role`, `kyc_status`,
`user_id`, `created_at` are all rejected outright if present in the body
(not silently ignored) - see Validation errors below.

### Errors

| Status | Cause | Response body |
|---|---|---|
| `401` | Same as `GET` (missing/malformed header, invalid/expired/revoked token) | Same as `GET` |
| `422` | Invalid field value (e.g. `language` too long) | FastAPI's standard validation error array |
| `422` | Body contains a field not in `UserUpdate` (e.g. `phone`, `role`, `user_id`, `kyc_status`, `created_at`) | FastAPI's standard validation error array, `"type": "extra_forbidden"` for that field |
| `422` | A business rule was violated (e.g. an unexpected database constraint) | `{"detail": "This operation could not be completed."}` - **generic on purpose**, see below |
| `501` | Token valid, but no EGO user can be resolved for it (same root cause as `GET`) | Same as `GET` |
| `500` | Unexpected server error | `{"detail": "Internal server error"}` |

**On the generic `422` "This operation could not be completed."
message**: `app/services/exceptions.py`'s `BusinessRuleViolationError` can
carry the *raw* underlying Postgres/SQLAlchemy error text (it's also used
to wrap repository-level constraint errors - see docs/service-layer.md).
`app/api/exception_handlers.py` deliberately never sends that raw text to
the client for this exception type specifically - it logs it server-side
and returns a fixed, safe message instead. Verified directly:
`tests/test_users_api.py::test_patch_me_database_failure_does_not_leak_raw_details`.

---

## Validation error shape (all endpoints)

Field-level validation failures (`422`) use FastAPI's standard shape:

```json
{
  "detail": [
    {
      "type": "string_too_long",
      "loc": ["body", "language"],
      "msg": "String should have at most 10 characters",
      "input": "this-is-way-too-long-for-the-field"
    }
  ]
}
```

Rejected/unknown fields appear with `"type": "extra_forbidden"`.

## What every error response never contains

Per Step 4/9 across Tasks 8-9: raw SQLAlchemy/asyncpg exception text,
Firebase Admin SDK internal error details, database credentials, Firebase
credentials, Python stack traces (**only** if `DEBUG=false` - see the
`DEBUG` warning in docs/authentication.md; local dev defaults to
`DEBUG=true`, which bypasses this for unhandled exceptions by design of
Starlette's debug mode).
