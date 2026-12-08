"""API schemas for PAYMENT.

Source: app/models/payment.py, docs/database-design.md Section 1.8.

`job_id` -> `match_id` (post-hire lifecycle task): mirrors the model's
re-key to `job_matches.match_id` - see app/models/payment.py's docstring.

`PaymentCreate` takes only `match_id` - `amount` is derived server-side
from the hire's job budget (a client choosing its own payment amount is
exactly the kind of "internal status field" a request body must not
control), and `status`/`escrow_status` are set by `PaymentService`, never
client-supplied.

`PaymentOrderResponse` is what the mobile Razorpay Checkout SDK needs to
open the payment sheet - not a `Payment` row projection (it also carries
`razorpay_key_id`, which isn't a column), so it's its own schema rather
than a variant of `PaymentResponse`.

`PaymentConfirmRequest` carries the three values Razorpay Checkout hands
back to the client on success, forwarded to `PaymentService.confirm` for
signature verification. This is a fast-UX convenience path only, never the
sole source of truth for whether a payment actually captured - see
`PaymentService.confirm`'s docstring.
"""

import uuid
from datetime import datetime
from decimal import Decimal

from pydantic import Field

from app.schemas.base import ORMModel, RequestModel


class PaymentCreate(RequestModel):
    match_id: uuid.UUID


class PaymentConfirmRequest(RequestModel):
    razorpay_order_id: str = Field(min_length=1, max_length=64)
    razorpay_payment_id: str = Field(min_length=1, max_length=64)
    razorpay_signature: str = Field(min_length=1, max_length=256)


class PaymentOrderResponse(ORMModel):
    payment_id: uuid.UUID
    razorpay_order_id: str
    razorpay_key_id: str
    amount: Decimal
    currency: str = "INR"


class PaymentResponse(ORMModel):
    payment_id: uuid.UUID
    match_id: uuid.UUID
    amount: Decimal
    platform_fee: Decimal | None
    escrow_status: str
    status: str
    release_date: datetime | None
