"""Completion API - both sides confirming a specific hire's work is done.

    Route -> Pydantic Schema -> CompletionVerificationService -> CompletionVerificationRepository -> SQLAlchemy -> Supabase

`application_id` throughout is the JobMatch's `match_id` - "application" is
the product-facing term for the same entity everywhere else in this API
(see app/api/v1/endpoints/applications.py). The confirm route takes no
body: which side of the confirmation flips is derived server-side from
whether the caller is the hiring party or the assigned worker for this
hire, never client-supplied - see CompletionVerificationService.confirm_completion.
"""

import uuid
from typing import Annotated

from fastapi import APIRouter, Depends

from app.api.deps import DBSession
from app.auth.dependencies import get_current_user
from app.models.completion_verification import CompletionVerification
from app.models.user import User
from app.schemas.completion_verification import CompletionVerificationResponse
from app.services.completion_verification_service import CompletionVerificationService

router = APIRouter(prefix="/applications", tags=["completion"])


@router.get("/{application_id}/completion", response_model=CompletionVerificationResponse)
async def read_completion(
    application_id: uuid.UUID,
    current_user: Annotated[User, Depends(get_current_user)],
    session: DBSession,
) -> CompletionVerification:
    return await CompletionVerificationService(session).get_for_match(application_id, current_user.user_id)


@router.post("/{application_id}/completion/confirm", response_model=CompletionVerificationResponse)
async def confirm_completion(
    application_id: uuid.UUID,
    current_user: Annotated[User, Depends(get_current_user)],
    session: DBSession,
) -> CompletionVerification:
    return await CompletionVerificationService(session).confirm_completion(application_id, current_user.user_id)
