"""Firebase-based authentication AND authorization for the Inaivu API.

Firebase Authentication owns user identity (Flutter <-> Firebase). This
package verifies Firebase ID tokens server-side, maps the verified
identity onto Inaivu's own `User` record in Supabase PostgreSQL (which
remains the source of truth for application data), and separately
determines what that user is allowed to do (Worker/Business authorization)
from Inaivu's own database - never from a client-supplied role claim. See
docs/authentication.md and docs/user-role-architecture.md.
"""

from app.auth.dependencies import (
    get_current_business,
    get_current_firebase_user,
    get_current_user,
    get_current_worker,
)
from app.auth.exceptions import (
    AuthenticationError,
    AuthorizationError,
    BusinessProfileRequiredError,
    InaivuUserNotFoundError,
    ExpiredTokenError,
    FirebaseUserNotFoundError,
    InvalidTokenError,
    MalformedAuthorizationHeaderError,
    MissingAuthorizationHeaderError,
    RevokedTokenError,
    UserMappingNotConfiguredError,
    WorkerProfileRequiredError,
)
from app.auth.schemas import FirebaseUser

__all__ = [
    "FirebaseUser",
    "get_current_firebase_user",
    "get_current_user",
    "get_current_worker",
    "get_current_business",
    "AuthenticationError",
    "MissingAuthorizationHeaderError",
    "MalformedAuthorizationHeaderError",
    "InvalidTokenError",
    "ExpiredTokenError",
    "RevokedTokenError",
    "FirebaseUserNotFoundError",
    "InaivuUserNotFoundError",
    "UserMappingNotConfiguredError",
    "AuthorizationError",
    "WorkerProfileRequiredError",
    "BusinessProfileRequiredError",
]
