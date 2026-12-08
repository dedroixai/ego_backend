"""Business logic for CHECK_IN - the one-time PIN a worker enters to
confirm arrival at the workplace for a specific hire.

Source: app/models/check_in.py.

PIN policy (concrete numbers - flagged for product confirmation, same
"adopt a specific value, document it as provisional" precedent used
throughout this codebase for undefined vocabularies):
    - 6 digits (cryptographically random, not guessable from timing)
    - 10-minute expiry from generation/regeneration
    - 5 wrong attempts before the PIN locks; the business must regenerate

`generate_pin` is internal (called exclusively by
`PaymentService._after_payment_captured`, right after a payment
captures). `regenerate_pin` is the business-facing equivalent, for when a
PIN expires/locks/is forgotten. `verify_pin` is the worker-facing action
that, on success, both marks the hire `in_progress`
(`JobMatchService.mark_in_progress`) and auto-provisions the
`CompletionVerification` row for it
(`CompletionVerificationService.create_for_match`) - see their own
docstrings for why this replaces a separate client-initiated step.
"""

import logging
import secrets
import uuid
from datetime import datetime, timedelta, timezone

from app.models.check_in import CheckIn
from app.repositories.check_in_repository import CheckInRepository
from app.repositories.exceptions import RepositoryError
from app.repositories.job_match_repository import JobMatchRepository
from app.repositories.job_repository import JobRepository
from app.services.base import BaseService
from app.services.completion_verification_service import CompletionVerificationService
from app.services.exceptions import (
    BusinessRuleViolationError,
    InvalidStateTransitionError,
    ResourceNotFoundError,
    UnauthorizedOperationError,
)
from app.services.job_match_service import JobMatchService
from app.services.notification_service import NotificationService

logger = logging.getLogger(__name__)

NOTIFICATION_CHECK_IN_PIN_READY = "CHECK_IN_PIN_READY"
NOTIFICATION_WORKER_CHECKED_IN = "WORKER_CHECKED_IN"

_PIN_DIGITS = 6
_PIN_EXPIRY_MINUTES = 10
_MAX_ATTEMPTS = 5


def _generate_pin_code() -> str:
    return f"{secrets.randbelow(10 ** _PIN_DIGITS):0{_PIN_DIGITS}d}"


def _new_expiry() -> datetime:
    return datetime.now(timezone.utc) + timedelta(minutes=_PIN_EXPIRY_MINUTES)


class CheckInService(BaseService):
    def __init__(self, session) -> None:  # noqa: ANN001
        super().__init__(session)
        self._check_ins = CheckInRepository(session)
        self._matches = JobMatchRepository(session)
        self._jobs = JobRepository(session)
        self._job_match_service = JobMatchService(session)
        self._completion_service = CompletionVerificationService(session)
        self._notifications = NotificationService(session)

    async def _get_match_and_job(self, match_id: uuid.UUID):
        match = await self._matches.get_by_id(match_id)
        if match is None:
            raise ResourceNotFoundError("JobMatch", match_id)
        job = await self._jobs.get_by_id(match.job_id)
        if job is None:
            raise ResourceNotFoundError("Job", match.job_id)
        return match, job

    async def get_for_viewer(self, match_id: uuid.UUID, requester_id: uuid.UUID) -> tuple[CheckIn, bool]:
        """Returns `(check_in, is_hiring_party)` - the caller (the route)
        uses the flag to pick between `CheckInResponse` (no PIN, for the
        worker) and `CheckInGenerateResponse` (includes the PIN, for the
        hiring party - who needs to be able to look it up again to share
        it, not only see it once at generate/regenerate time)."""
        match, job = await self._get_match_and_job(match_id)
        is_hiring_party = requester_id == job.hiring_party_id
        is_worker = requester_id == match.worker_id
        if not (is_hiring_party or is_worker):
            raise UnauthorizedOperationError("You do not have permission to view this check-in.")
        check_in = await self._check_ins.get_by_match(match_id)
        if check_in is None:
            raise ResourceNotFoundError("CheckIn", match_id)
        return check_in, is_hiring_party

    # --- Internal: provisioning --------------------------------------------

    async def generate_pin(self, match_id: uuid.UUID) -> CheckIn:
        """Called exclusively by `PaymentService._after_payment_captured`.
        No requester check - no human caller. Idempotent: a redelivered
        capture event (see PaymentService's webhook docstring) must not
        spawn a second PIN for the same hire."""
        existing = await self._check_ins.get_by_match(match_id)
        if existing is not None:
            return existing

        try:
            check_in = await self._check_ins.create(
                match_id=match_id,
                pin_code=_generate_pin_code(),
                expires_at=_new_expiry(),
                attempts=0,
                status="pending",
            )
        except RepositoryError as exc:
            await self._rollback_and_raise(exc)
        await self._commit()

        try:
            _, job = await self._get_match_and_job(match_id)
            await self._notifications.notify(
                job.hiring_party_id,
                notification_type=NOTIFICATION_CHECK_IN_PIN_READY,
                title="Check-in PIN ready",
                message=f'Share this PIN with the worker when they arrive for "{job.title}".',
                entity_type="job_match",
                entity_id=match_id,
            )
        except Exception:
            logger.exception("Failed to send CHECK_IN_PIN_READY notification for match %s", match_id)

        return check_in

    # --- Business: regenerate ----------------------------------------------

    async def regenerate_pin(self, match_id: uuid.UUID, requester_id: uuid.UUID) -> CheckIn:
        _, job = await self._get_match_and_job(match_id)
        if requester_id != job.hiring_party_id:
            raise UnauthorizedOperationError("Only the hiring party for this hire can regenerate the check-in PIN.")

        check_in = await self._check_ins.get_by_match(match_id)
        if check_in is None:
            raise ResourceNotFoundError("CheckIn", match_id)
        if check_in.status == "verified":
            raise InvalidStateTransitionError("This hire has already been checked in.")

        try:
            updated = await self._check_ins.update(
                check_in,
                pin_code=_generate_pin_code(),
                expires_at=_new_expiry(),
                attempts=0,
                status="pending",
            )
        except RepositoryError as exc:
            await self._rollback_and_raise(exc)
        await self._commit()
        return updated

    # --- Worker: verify ------------------------------------------------

    async def verify_pin(self, match_id: uuid.UUID, requester_id: uuid.UUID, *, pin_code: str) -> CheckIn:
        match, job = await self._get_match_and_job(match_id)
        if requester_id != match.worker_id:
            raise UnauthorizedOperationError("Only the worker for this hire can check in.")

        check_in = await self._check_ins.get_by_match(match_id)
        if check_in is None:
            raise ResourceNotFoundError("CheckIn", match_id)

        if check_in.status == "verified":
            return check_in  # idempotent - already checked in

        if check_in.status == "locked":
            raise BusinessRuleViolationError(
                "Too many incorrect attempts. Ask the business to regenerate the PIN."
            )

        if datetime.now(timezone.utc) >= check_in.expires_at:
            try:
                await self._check_ins.update(check_in, status="expired")
            except RepositoryError as exc:
                await self._rollback_and_raise(exc)
            await self._commit()
            raise InvalidStateTransitionError("This PIN has expired. Ask the business to regenerate it.")

        if pin_code != check_in.pin_code:
            new_attempts = check_in.attempts + 1
            new_status = "locked" if new_attempts >= _MAX_ATTEMPTS else check_in.status
            try:
                await self._check_ins.update(check_in, attempts=new_attempts, status=new_status)
            except RepositoryError as exc:
                await self._rollback_and_raise(exc)
            await self._commit()
            if new_status == "locked":
                raise BusinessRuleViolationError(
                    "Too many incorrect attempts. Ask the business to regenerate the PIN."
                )
            remaining = _MAX_ATTEMPTS - new_attempts
            raise BusinessRuleViolationError(f"Incorrect PIN. {remaining} attempt(s) remaining.")

        try:
            updated = await self._check_ins.update(
                check_in, status="verified", verified_at=datetime.now(timezone.utc)
            )
        except RepositoryError as exc:
            await self._rollback_and_raise(exc)
        await self._commit()

        # Best-effort side effects - never allowed to undo the already-
        # committed check-in above (same "swallow, log, don't roll back"
        # precedent as every other post-commit side effect in this codebase).
        try:
            await self._job_match_service.mark_in_progress(match_id)
        except Exception:
            logger.exception("Failed to mark match %s in progress after check-in", match_id)
        try:
            await self._completion_service.create_for_match(match_id)
        except Exception:
            logger.exception("Failed to auto-provision completion verification for match %s", match_id)
        try:
            await self._notifications.notify(
                job.hiring_party_id,
                notification_type=NOTIFICATION_WORKER_CHECKED_IN,
                title="Worker checked in",
                message=f'The worker checked in for "{job.title}".',
                entity_type="job_match",
                entity_id=match_id,
            )
        except Exception:
            logger.exception("Failed to send WORKER_CHECKED_IN notification for match %s", match_id)

        return updated
