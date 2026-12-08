"""API schemas for CHECK_IN.

Source: app/models/check_in.py.

`pin_code` is a verification secret - excluded from the general
`CheckInResponse` (same "qr_code excluded from CompletionVerificationResponse"
precedent), and included only in `CheckInGenerateResponse`, returned solely
from the business's own generate/regenerate call.
"""

import uuid
from datetime import datetime

from pydantic import Field

from app.schemas.base import ORMModel, RequestModel


class CheckInVerifyRequest(RequestModel):
    pin_code: str = Field(min_length=1, max_length=6)


class CheckInResponse(ORMModel):
    check_in_id: uuid.UUID
    match_id: uuid.UUID
    generated_at: datetime
    expires_at: datetime
    attempts: int
    status: str
    verified_at: datetime | None


class CheckInGenerateResponse(CheckInResponse):
    """Internal/backend-only (business's own generate/regenerate call) -
    includes the PIN itself. Never returned from any other route."""

    pin_code: str
