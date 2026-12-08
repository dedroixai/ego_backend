"""Payment API - Razorpay order creation, capture confirmation, retry, and
the inbound Razorpay webhook.

    Route -> Pydantic Schema -> PaymentService -> PaymentRepository -> SQLAlchemy -> Supabase
                                       |
                                       v
                              app/integrations/razorpay_client.py -> Razorpay

Every route except the webhook requires `get_current_business` - only the
hiring party for a hire may create/confirm/retry a payment for it (checked
again inside the service - never trust the route alone). The webhook has
no Firebase auth dependency at all (Razorpay is not an EGO user); it's
authenticated by verifying Razorpay's own request signature instead - see
PaymentService.handle_webhook.
"""

import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, Request

from app.api.deps import DBSession, SettingsDep
from app.auth.dependencies import get_current_business, get_current_user
from app.models.business import HiringParty
from app.models.payment import Payment
from app.models.user import User
from app.schemas.payment import PaymentConfirmRequest, PaymentCreate, PaymentOrderResponse, PaymentResponse
from app.services.payment_service import PaymentService

router = APIRouter(tags=["payments"])


def _order_response(payment: Payment, settings) -> PaymentOrderResponse:  # noqa: ANN001
    return PaymentOrderResponse(
        payment_id=payment.payment_id,
        razorpay_order_id=payment.razorpay_order_id,
        razorpay_key_id=settings.RAZORPAY_KEY_ID or "",
        amount=payment.amount,
    )


@router.post("/payments", response_model=PaymentOrderResponse, status_code=201)
async def create_payment(
    payload: PaymentCreate,
    business: Annotated[HiringParty, Depends(get_current_business)],
    session: DBSession,
    settings: SettingsDep,
) -> PaymentOrderResponse:
    payment = await PaymentService(session).create_order(payload.match_id, business.user_id)
    return _order_response(payment, settings)


@router.post("/payments/{payment_id}/confirm", response_model=PaymentResponse)
async def confirm_payment(
    payment_id: uuid.UUID,
    payload: PaymentConfirmRequest,
    business: Annotated[HiringParty, Depends(get_current_business)],
    session: DBSession,
) -> Payment:
    return await PaymentService(session).confirm(
        payment_id,
        business.user_id,
        razorpay_order_id=payload.razorpay_order_id,
        razorpay_payment_id=payload.razorpay_payment_id,
        razorpay_signature=payload.razorpay_signature,
    )


@router.post("/payments/{payment_id}/retry", response_model=PaymentOrderResponse)
async def retry_payment(
    payment_id: uuid.UUID,
    business: Annotated[HiringParty, Depends(get_current_business)],
    session: DBSession,
    settings: SettingsDep,
) -> PaymentOrderResponse:
    payment = await PaymentService(session).retry(payment_id, business.user_id)
    return _order_response(payment, settings)


@router.get("/applications/{application_id}/payment", response_model=PaymentResponse)
async def read_payment_for_application(
    application_id: uuid.UUID,
    current_user: Annotated[User, Depends(get_current_user)],
    session: DBSession,
) -> Payment:
    """`application_id` is the JobMatch's `match_id` - "application" is the
    product-facing term for the same entity everywhere else in this API
    (see app/api/v1/endpoints/applications.py)."""
    return await PaymentService(session).get_for_match(application_id, current_user.user_id)


@router.post("/payments/webhook/razorpay", include_in_schema=False)
async def razorpay_webhook(request: Request, session: DBSession) -> dict[str, str]:
    raw_body = await request.body()
    signature = request.headers.get("X-Razorpay-Signature", "")
    event_id_header = request.headers.get("X-Razorpay-Event-Id")

    await PaymentService(session).handle_webhook(
        raw_body=raw_body, signature=signature, event_id_header=event_id_header
    )
    return {"status": "ok"}
