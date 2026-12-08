"""Razorpay integration - order creation and signature verification.

Test-mode credentials only for now (RAZORPAY_KEY_ID/RAZORPAY_KEY_SECRET,
see app/core/config.py). This is the ONLY module that imports the
`razorpay` SDK - every service that needs Razorpay goes through the
functions here, same "one place, not scattered" precedent already used
for Firebase (app/core/firebase.py) and FCM (app/services/push_service.py).

Route transfer/refund calls (escrow hold + release, worker payout) are
added here once the follow-on tasks that need them (worker payout account
setup, escrow) are built - not included yet, to keep this module scoped to
what PaymentService's capture-only flow actually uses today.
"""

import logging
from functools import lru_cache
from typing import Any

import razorpay
from razorpay.errors import SignatureVerificationError

from app.core.config import get_settings

logger = logging.getLogger(__name__)


class RazorpayNotConfiguredError(RuntimeError):
    """Raised when a Razorpay operation is attempted without
    RAZORPAY_KEY_ID/RAZORPAY_KEY_SECRET set in the environment."""


@lru_cache
def get_razorpay_client() -> razorpay.Client:
    settings = get_settings()
    if not settings.RAZORPAY_KEY_ID or not settings.RAZORPAY_KEY_SECRET:
        raise RazorpayNotConfiguredError(
            "Razorpay is not configured - set RAZORPAY_KEY_ID and RAZORPAY_KEY_SECRET "
            "in the environment. See .env.example."
        )
    return razorpay.Client(auth=(settings.RAZORPAY_KEY_ID, settings.RAZORPAY_KEY_SECRET))


def create_order(*, amount_paise: int, receipt: str, notes: dict[str, str]) -> dict[str, Any]:
    """Creates a Razorpay Order for the mobile Checkout SDK to pay against.

    `payment_capture: 1` - auto-capture on successful authorization, no
    separate manual capture step. This is what lets a `payment.captured`
    webhook fire on its own once the payer completes checkout.
    """
    client = get_razorpay_client()
    return client.order.create(
        {
            "amount": amount_paise,
            "currency": "INR",
            "receipt": receipt,
            "payment_capture": 1,
            "notes": notes,
        }
    )


def verify_checkout_signature(*, razorpay_order_id: str, razorpay_payment_id: str, razorpay_signature: str) -> bool:
    """Verifies the signature Razorpay Checkout hands back to the client on
    success.

    NOT the source of truth for "was this payment actually captured" - see
    PaymentService.confirm's docstring. A spoofable or dropped client
    callback must never unilaterally move money state; this is a fast-UX
    convenience only, always funneled through the same idempotent capture
    handler the webhook uses.
    """
    client = get_razorpay_client()
    try:
        client.utility.verify_payment_signature(
            {
                "razorpay_order_id": razorpay_order_id,
                "razorpay_payment_id": razorpay_payment_id,
                "razorpay_signature": razorpay_signature,
            }
        )
        return True
    except SignatureVerificationError:
        return False


def verify_webhook_signature(*, raw_body: bytes, signature: str) -> bool:
    """Verifies the `X-Razorpay-Signature` header against the raw request
    body. Must be called with the exact raw bytes Razorpay sent - a
    re-serialized/parsed-and-re-dumped body will not match."""
    settings = get_settings()
    if not settings.RAZORPAY_WEBHOOK_SECRET:
        logger.error("Received a Razorpay webhook but RAZORPAY_WEBHOOK_SECRET is not set - rejecting.")
        return False
    client = get_razorpay_client()
    try:
        client.utility.verify_webhook_signature(
            raw_body.decode("utf-8"), signature, settings.RAZORPAY_WEBHOOK_SECRET
        )
        return True
    except SignatureVerificationError:
        return False


def fetch_payment(razorpay_payment_id: str) -> dict[str, Any]:
    return get_razorpay_client().payment.fetch(razorpay_payment_id)
