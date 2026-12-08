"""Business logic for PAYMENT - Razorpay order creation, capture
confirmation, and webhook handling.

Source: app/models/payment.py, docs/database-design.md Section 1.8. Builds
the first slice of the post-hire lifecycle: a business pays for a specific
accepted hire, and once Razorpay confirms the payment captured, the hire
moves from `accepted` to `payment_held` (JobMatchService.mark_payment_held).

Scope of this task: payment COLLECTION only. Creating a Razorpay Route
transfer to actually hold the money in escrow toward a specific worker
(`escrow_status: not_started -> on_hold`) is a follow-on task, once a
worker can have a payout account at all (see app/services/worker_service.py,
not yet built) - `escrow_status` stays `"not_started"` through this whole
flow for now; nothing here moves money toward a worker.

Payment.status vocabulary (service-layer only, no DB CHECK - same
precedent as Job.status/JobMatch.status):
    created         - order created, checkout not yet completed
    authorized      - Razorpay authorized the payment (some payment
                       methods emit this before capture; UPI/instant
                       methods often go straight to captured)
    captured        - payment captured; JobMatch -> payment_held
    capture_failed  - payment failed; business may retry (fresh order,
                       same Payment row)

Two trust paths lead to the same effect:
- `confirm()` - the checkout-callback path. Convenience only, NOT the
  source of truth: a client callback can be spoofed, or simply never
  arrive (app killed mid-checkout) - it exists purely for fast UX
  (skip waiting on the webhook round-trip when the client is right there).
- `handle_webhook()` - the actual source of truth. Razorpay is the only
  party that can assert a payment genuinely captured.

Both funnel through `_apply_payment_captured`, which is idempotent
(a no-op if the payment is already `"captured"`) - calling both paths for
the same payment, or the same webhook delivered twice, is always safe.

`release_escrow` (post-hire lifecycle task, completion step) is called
exclusively by `CompletionVerificationService.confirm_completion` the
instant both sides confirm for the first time. Razorpay Route (the product
that would let this actually hold funds on-hold and transfer them to a
specific worker) is NOT YET ENABLED on this account - confirmed directly
against the real Razorpay test API (`BadRequestError: Route feature not
enabled for the merchant`), a product decision pending the account owner
enabling it. Until then, `release_escrow` only flips `Payment.escrow_status`
to `"released"` and records a `Withdrawal` payout-history row
(`WithdrawalService.record_payout`) - an honest ledger entry, not an
automatic bank transfer. This is deliberately structured so the real
Razorpay Route transfer call (create the transfer with `on_hold: true` at
capture time, update it to `on_hold: false` here) can slot into
`_apply_payment_captured`/`release_escrow` later without changing any
caller - see the `TODO(razorpay-route)` markers.

Webhook idempotency/concurrency: `PaymentWebhookEventRepository.create()`
is attempted FIRST and committed on its own, keyed on Razorpay's own event
id (UNIQUE). Two concurrent deliveries of the same event both attempt this
insert; Postgres's own unique-index locking serializes them - whichever
commits second gets `DuplicateRecordError` and returns without touching
business state, never a race on the payment/match update that follows.
Known, accepted limitation (not fully solved here - see docs/service-layer.md
precedent of documenting rather than over-engineering a gap): if the
process crashes between that commit and the payment-capture commit that
follows, Razorpay never receives a 200 and will redeliver - but our
dedupe row is already in place, so the redelivery would be (wrongly)
treated as already-processed. Accepted for this task's scope; a
reconciliation job (comparing `Payment.status` against Razorpay's own
payment records) would close it, but nothing like that exists in this
codebase yet.
"""

import json
import logging
import uuid
from datetime import datetime, timezone
from decimal import Decimal

from app.core.config import get_settings
from app.integrations import razorpay_client
from app.models.payment import Payment
from app.repositories.exceptions import DuplicateRecordError, RepositoryError
from app.repositories.job_match_repository import JobMatchRepository
from app.repositories.job_repository import JobRepository
from app.repositories.payment_repository import PaymentRepository
from app.repositories.payment_webhook_event_repository import PaymentWebhookEventRepository
from app.services.base import BaseService
from app.services.check_in_service import CheckInService
from app.services.exceptions import (
    BusinessRuleViolationError,
    DuplicateOperationError,
    InvalidStateTransitionError,
    ResourceNotFoundError,
    UnauthorizedOperationError,
)
from app.services.job_match_service import JobMatchService
from app.services.notification_service import NotificationService
from app.services.withdrawal_service import WithdrawalService

logger = logging.getLogger(__name__)

NOTIFICATION_PAYMENT_HELD = "PAYMENT_HELD"
NOTIFICATION_PAYMENT_HELD_WORKER = "PAYMENT_HELD_WORKER"
NOTIFICATION_PAYMENT_FAILED = "PAYMENT_FAILED"
NOTIFICATION_PAYMENT_RELEASED = "PAYMENT_RELEASED"

_ESCROW_STATUS_NOT_STARTED = "not_started"

_PAYMENT_STATUS_TRANSITIONS: dict[str, set[str]] = {
    "created": {"authorized", "captured", "capture_failed"},
    "authorized": {"captured", "capture_failed"},
    "captured": set(),
    "capture_failed": {"created"},
}


class PaymentService(BaseService):
    def __init__(self, session) -> None:  # noqa: ANN001
        super().__init__(session)
        self._payments = PaymentRepository(session)
        self._webhook_events = PaymentWebhookEventRepository(session)
        self._matches = JobMatchRepository(session)
        self._jobs = JobRepository(session)
        self._job_match_service = JobMatchService(session)
        self._check_in_service = CheckInService(session)
        self._withdrawal_service = WithdrawalService(session)
        self._notifications = NotificationService(session)

    async def _get_match_and_job(self, match_id: uuid.UUID):
        match = await self._matches.get_by_id(match_id)
        if match is None:
            raise ResourceNotFoundError("JobMatch", match_id)
        job = await self._jobs.get_by_id(match.job_id)
        if job is None:
            raise ResourceNotFoundError("Job", match.job_id)
        return match, job

    async def get_for_match(self, match_id: uuid.UUID, requester_id: uuid.UUID) -> Payment:
        match, job = await self._get_match_and_job(match_id)
        if requester_id not in (match.worker_id, job.hiring_party_id):
            raise UnauthorizedOperationError("You do not have permission to view this payment.")
        payment = await self._payments.get_by_match(match_id)
        if payment is None:
            raise ResourceNotFoundError("Payment", match_id)
        return payment

    # --- Business: create an order, confirm/retry a payment ---------------

    async def create_order(self, match_id: uuid.UUID, requester_id: uuid.UUID) -> Payment:
        match, job = await self._get_match_and_job(match_id)
        if requester_id != job.hiring_party_id:
            raise UnauthorizedOperationError("Only the hiring party for this hire can pay for it.")
        if match.status != "accepted":
            raise InvalidStateTransitionError(
                f"Cannot create a payment for a match in '{match.status}' status."
            )
        if await self._payments.get_by_match(match_id) is not None:
            raise DuplicateOperationError(f"A payment already exists for match {match_id}")

        amount_paise = int((job.budget * 100).to_integral_value())
        order = razorpay_client.create_order(
            amount_paise=amount_paise,
            receipt=str(match_id),
            notes={"match_id": str(match_id), "job_id": str(job.job_id)},
        )

        try:
            payment = await self._payments.create(
                match_id=match_id,
                amount=job.budget,
                escrow_status=_ESCROW_STATUS_NOT_STARTED,
                status="created",
                razorpay_order_id=order["id"],
            )
        except RepositoryError as exc:
            await self._rollback_and_raise(exc)
        await self._commit()
        return payment

    async def confirm(
        self,
        payment_id: uuid.UUID,
        requester_id: uuid.UUID,
        *,
        razorpay_order_id: str,
        razorpay_payment_id: str,
        razorpay_signature: str,
    ) -> Payment:
        payment = await self._payments.get_by_id_or_raise(payment_id)
        _, job = await self._get_match_and_job(payment.match_id)
        if requester_id != job.hiring_party_id:
            raise UnauthorizedOperationError("Only the hiring party for this hire can confirm this payment.")
        if payment.razorpay_order_id != razorpay_order_id:
            raise BusinessRuleViolationError("This payment does not match the given Razorpay order.")

        if not razorpay_client.verify_checkout_signature(
            razorpay_order_id=razorpay_order_id,
            razorpay_payment_id=razorpay_payment_id,
            razorpay_signature=razorpay_signature,
        ):
            raise BusinessRuleViolationError("Payment signature verification failed.")

        updated = await self._apply_payment_captured(payment, razorpay_payment_id)
        await self._after_payment_captured(updated)
        return updated

    async def retry(self, payment_id: uuid.UUID, requester_id: uuid.UUID) -> Payment:
        payment = await self._payments.get_by_id_or_raise(payment_id)
        _, job = await self._get_match_and_job(payment.match_id)
        if requester_id != job.hiring_party_id:
            raise UnauthorizedOperationError("Only the hiring party for this hire can retry this payment.")
        if payment.status != "capture_failed":
            raise InvalidStateTransitionError(f"Cannot retry a payment in '{payment.status}' status.")

        amount_paise = int((payment.amount * 100).to_integral_value())
        order = razorpay_client.create_order(
            amount_paise=amount_paise,
            receipt=str(payment.match_id),
            notes={"match_id": str(payment.match_id), "job_id": str(job.job_id)},
        )
        try:
            updated = await self._payments.update(
                payment, status="created", razorpay_order_id=order["id"], razorpay_payment_id=None
            )
        except RepositoryError as exc:
            await self._rollback_and_raise(exc)
        await self._commit()
        return updated

    # --- Internal: idempotent state application ----------------------------

    async def _apply_payment_captured(self, payment: Payment, razorpay_payment_id: str) -> Payment:
        if payment.status == "captured":
            return payment  # idempotent - already handled (confirm() + webhook both arrived, or a redelivery)

        allowed = _PAYMENT_STATUS_TRANSITIONS.get(payment.status, set())
        if "captured" not in allowed:
            raise InvalidStateTransitionError(
                f"Cannot mark a payment in '{payment.status}' status as captured."
            )

        fee_percent = Decimal(get_settings().RAZORPAY_PLATFORM_FEE_PERCENT)
        platform_fee = (payment.amount * fee_percent / Decimal(100)).quantize(Decimal("0.01"))

        try:
            updated = await self._payments.update(
                payment,
                status="captured",
                razorpay_payment_id=razorpay_payment_id,
                platform_fee=platform_fee,
            )
        except RepositoryError as exc:
            await self._rollback_and_raise(exc)
        await self._commit()
        return updated

    async def _after_payment_captured(self, payment: Payment) -> None:
        """Best-effort side effects of a capture - never allowed to undo the
        already-committed capture above. Same "notify after commit, swallow
        failures" precedent as every other service in this codebase."""
        try:
            await self._job_match_service.mark_payment_held(payment.match_id)
        except Exception:
            logger.exception("Failed to mark payment held for match %s after capture", payment.match_id)

        try:
            await self._check_in_service.generate_pin(payment.match_id)
        except Exception:
            logger.exception("Failed to generate check-in PIN for match %s after capture", payment.match_id)

        try:
            match, job = await self._get_match_and_job(payment.match_id)
        except ResourceNotFoundError:
            return

        try:
            await self._notifications.notify(
                job.hiring_party_id,
                notification_type=NOTIFICATION_PAYMENT_HELD,
                title="Payment secured",
                message=f'Payment for "{job.title}" is secured. Share the check-in PIN when the worker arrives.',
                entity_type="job_match",
                entity_id=payment.match_id,
            )
        except Exception:
            logger.exception("Failed to send PAYMENT_HELD notification for match %s", payment.match_id)

        try:
            await self._notifications.notify(
                match.worker_id,
                notification_type=NOTIFICATION_PAYMENT_HELD_WORKER,
                title="Payment secured",
                message=f'Payment is secured for "{job.title}".',
                entity_type="job_match",
                entity_id=payment.match_id,
            )
        except Exception:
            logger.exception("Failed to send PAYMENT_HELD_WORKER notification for match %s", payment.match_id)

    async def _apply_payment_failed(self, payment: Payment) -> Payment:
        if payment.status in ("captured", "capture_failed"):
            return payment  # idempotent / already terminal for this attempt

        try:
            updated = await self._payments.update(payment, status="capture_failed")
        except RepositoryError as exc:
            await self._rollback_and_raise(exc)
        await self._commit()
        return updated

    async def _after_payment_failed(self, payment: Payment) -> None:
        try:
            _, job = await self._get_match_and_job(payment.match_id)
        except ResourceNotFoundError:
            return
        try:
            await self._notifications.notify(
                job.hiring_party_id,
                notification_type=NOTIFICATION_PAYMENT_FAILED,
                title="Payment failed",
                message=f'Payment for "{job.title}" failed. You can retry from the application.',
                entity_type="job_match",
                entity_id=payment.match_id,
            )
        except Exception:
            logger.exception("Failed to send PAYMENT_FAILED notification for match %s", payment.match_id)

    # --- System-only: called exclusively by CompletionVerificationService -

    async def release_escrow(self, match_id: uuid.UUID) -> Payment:
        """See module docstring's `release_escrow` section - this is
        currently a ledger-only release (no Route transfer exists to
        update yet), not an automatic bank transfer. No requester check -
        no human caller."""
        payment = await self._payments.get_by_match(match_id)
        if payment is None:
            raise ResourceNotFoundError("Payment", match_id)
        if payment.escrow_status == "released":
            return payment  # idempotent
        if payment.status != "captured":
            raise InvalidStateTransitionError(
                f"Cannot release escrow for a payment in '{payment.status}' status."
            )

        # TODO(razorpay-route): once Route is enabled on this account,
        # update the real on-hold transfer here (on_hold: false) instead of
        # only flipping our own ledger status.
        try:
            updated = await self._payments.update(
                payment, escrow_status="released", release_date=datetime.now(timezone.utc)
            )
        except RepositoryError as exc:
            await self._rollback_and_raise(exc)
        await self._commit()

        try:
            match, job = await self._get_match_and_job(match_id)
        except ResourceNotFoundError:
            return updated

        payout_amount = updated.amount - (updated.platform_fee or Decimal("0"))
        try:
            await self._withdrawal_service.record_payout(match.worker_id, match_id, amount=payout_amount)
        except Exception:
            logger.exception("Failed to record payout for match %s after escrow release", match_id)

        try:
            await self._notifications.notify(
                match.worker_id,
                notification_type=NOTIFICATION_PAYMENT_RELEASED,
                title="Payment released",
                message=f'Your payment for "{job.title}" has been released.',
                entity_type="job_match",
                entity_id=match_id,
            )
        except Exception:
            logger.exception("Failed to send PAYMENT_RELEASED notification for match %s", match_id)

        return updated

    # --- Webhook (no Firebase auth - verified by Razorpay signature) ------

    async def handle_webhook(self, *, raw_body: bytes, signature: str, event_id_header: str | None) -> None:
        if not razorpay_client.verify_webhook_signature(raw_body=raw_body, signature=signature):
            raise BusinessRuleViolationError("Invalid webhook signature.")

        payload = json.loads(raw_body)
        event_type = payload.get("event", "")
        payment_entity = payload.get("payload", {}).get("payment", {}).get("entity", {})
        razorpay_payment_id = payment_entity.get("id")
        razorpay_order_id = payment_entity.get("order_id")

        # Prefer Razorpay's own delivery id (guards concurrent redeliveries
        # atomically via the UNIQUE index - see module docstring); fall back
        # to a synthesized key if a given Razorpay account/version ever
        # omits it, so at least exact-duplicate payloads still dedupe.
        event_id = event_id_header or f"{event_type}:{razorpay_payment_id}:{payment_entity.get('created_at')}"

        try:
            await self._webhook_events.create(razorpay_event_id=event_id, event_type=event_type)
        except RepositoryError as exc:
            if isinstance(exc, DuplicateRecordError):
                logger.info("Ignoring already-processed Razorpay webhook event %s", event_id)
                await self.session.rollback()
                return
            await self._rollback_and_raise(exc)
        await self._commit()

        if not razorpay_order_id:
            logger.info("Ignoring Razorpay webhook event %s with no order id (type=%s)", event_id, event_type)
            return

        payment = await self._payments.get_by_order_id(razorpay_order_id)
        if payment is None:
            logger.warning("Razorpay webhook for unknown order %s (event=%s)", razorpay_order_id, event_type)
            return

        if event_type == "payment.captured":
            updated = await self._apply_payment_captured(payment, razorpay_payment_id)
            await self._after_payment_captured(updated)
        elif event_type == "payment.failed":
            updated = await self._apply_payment_failed(payment)
            await self._after_payment_failed(updated)
        else:
            logger.info("Ignoring unhandled Razorpay webhook event type %s", event_type)
