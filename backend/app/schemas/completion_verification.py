"""API schemas for COMPLETION_VERIFICATION.

Source: app/models/completion_verification.py, docs/database-design.md Section 1.12.

No `CompletionVerificationCreate`/`Update` - the row is auto-provisioned by
`CheckInService.verify_pin` (not a standalone client-initiated resource),
and the confirm action takes no body at all: which boolean flips is
determined server-side from the caller's role (hiring party vs. assigned
worker), never client-supplied - see
`CompletionVerificationService.confirm_completion`.

`qr_code` functions as a verification secret and is excluded from the
general `CompletionVerificationResponse` (Step 4/5: don't expose sensitive
fields unnecessarily). `CompletionVerificationInternal` is the
backend-only variant that includes it.

`job_id` -> `match_id` (post-hire lifecycle task): mirrors the model's
re-key to `job_matches.match_id` - see the model's docstring.
"""

import uuid

from app.schemas.base import ORMModel


class CompletionVerificationResponse(ORMModel):
    verification_id: uuid.UUID
    match_id: uuid.UUID
    method: str
    worker_confirmed: bool
    hiring_party_confirmed: bool


class CompletionVerificationInternal(CompletionVerificationResponse):
    """Internal/backend-only - includes the verification secret (`qr_code`)."""

    qr_code: str | None
