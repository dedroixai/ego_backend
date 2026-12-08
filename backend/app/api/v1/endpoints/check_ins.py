"""Check-in API - the one-time PIN a worker enters to confirm arrival at
the workplace for a specific hire.

    Route -> Pydantic Schema -> CheckInService -> CheckInRepository -> SQLAlchemy -> Supabase

`application_id` throughout is the JobMatch's `match_id` - "application" is
the product-facing term for the same entity everywhere else in this API
(see app/api/v1/endpoints/applications.py).
"""

import uuid
from typing import Annotated

from fastapi import APIRouter, Depends

from app.api.deps import DBSession
from app.auth.dependencies import get_current_business, get_current_user, get_current_worker
from app.models.business import HiringParty
from app.models.check_in import CheckIn
from app.models.user import User
from app.models.worker import Worker
from app.schemas.check_in import CheckInGenerateResponse, CheckInResponse, CheckInVerifyRequest
from app.services.check_in_service import CheckInService

router = APIRouter(prefix="/applications", tags=["check-ins"])


@router.post("/{application_id}/check-in/regenerate", response_model=CheckInGenerateResponse)
async def regenerate_check_in_pin(
    application_id: uuid.UUID,
    business: Annotated[HiringParty, Depends(get_current_business)],
    session: DBSession,
) -> CheckIn:
    return await CheckInService(session).regenerate_pin(application_id, business.user_id)


@router.post("/{application_id}/check-in/verify", response_model=CheckInResponse)
async def verify_check_in_pin(
    application_id: uuid.UUID,
    payload: CheckInVerifyRequest,
    worker: Annotated[Worker, Depends(get_current_worker)],
    session: DBSession,
) -> CheckIn:
    return await CheckInService(session).verify_pin(application_id, worker.user_id, pin_code=payload.pin_code)


@router.get("/{application_id}/check-in")
async def read_check_in(
    application_id: uuid.UUID,
    current_user: Annotated[User, Depends(get_current_user)],
    session: DBSession,
) -> CheckInGenerateResponse | CheckInResponse:
    """No single `response_model` - the hiring party gets `pin_code` back
    (they need to be able to look it up again to share it), the worker
    never does. See CheckInService.get_for_viewer."""
    check_in, is_hiring_party = await CheckInService(session).get_for_viewer(application_id, current_user.user_id)
    if is_hiring_party:
        return CheckInGenerateResponse.model_validate(check_in)
    return CheckInResponse.model_validate(check_in)
