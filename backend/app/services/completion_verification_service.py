"""Business logic for COMPLETION_VERIFICATION.

Source: app/models/completion_verification.py, docs/database-design.md
Section 1.12. Models the `markJobComplete()` (worker) /
`confirmCompletion()` (hiring party) actions from the class diagram.

Business rules implemented:
- A verification row is created exactly once per hire (mandatory 1:1 with
  JobMatch) - a second attempt is a duplicate operation.
- `confirm_completion` determines the caller's role from data that already
  exists (the job's `hiring_party_id`, and the match's own `worker_id`)
  rather than a passed-in role flag, so a caller cannot claim a role they
  don't have.
- **Transactional multi-repository example (Step 7)**: when confirming
  completion causes *both* `worker_confirmed` and `hiring_party_confirmed`
  to become true, this service also records the completed job against the
  Worker<->HiringParty `CONNECTION` (get-or-create the pair, increment
  `jobs_completed`) - CONNECTION's entire documented purpose is "tracking
  their repeat-work history" (docs/database-design.md Section 1.13). Both
  writes are flushed in the same session and committed together; if either
  fails, both roll back.

Re-keyed from job_id to match_id (post-hire lifecycle task) - see
app/models/completion_verification.py's docstring for why. This also
resolves what was previously documented as a deliberate approximation:
"the assigned worker" no longer needs to be guessed as "any worker with
any JobMatch row for this job" (undefined status vocabulary made that
ambiguous) - since this row is now 1:1 with one specific `JobMatch`, that
match's own `worker_id` *is* the assigned worker, unambiguously.

`create_for_match` (post-hire lifecycle task, check-in step) replaces the
earlier client-facing `initiate_verification`: a verification row is now
auto-provisioned the instant a hire reaches `in_progress` (called
exclusively by `CheckInService.verify_pin`, right after a correct PIN),
not requested by the hiring party as a separate step - removes a
previously-possible race where a worker could confirm before the hiring
party had "initiated" anything. `method` is a fixed constant
(`"dual_confirmation"`) rather than caller-supplied, since there is now
only one way a hire's completion is ever verified.

The instant both sides confirm for the first time, this now also (see
`confirm_completion` below): transitions the match to `"completed"`
(`JobMatchService.mark_completed`), releases escrow
(`PaymentService.release_escrow` - see its own docstring for exactly what
"released" means today, pending Razorpay Route), and notifies both sides.
All three are best-effort, post-commit side effects (same "never undo an
already-committed confirmation" precedent as every other service here) -
none of them can fail the confirmation that already succeeded.

Still NOT implemented in this task: proof photo upload and the dispute
cross-cutting guard.
"""

import logging
import uuid

from app.models.completion_verification import CompletionVerification
from app.repositories.completion_verification_repository import CompletionVerificationRepository
from app.repositories.connection_repository import ConnectionRepository
from app.repositories.exceptions import RepositoryError
from app.repositories.job_match_repository import JobMatchRepository
from app.repositories.job_repository import JobRepository
from app.services.base import BaseService
from app.services.exceptions import DuplicateOperationError, ResourceNotFoundError, UnauthorizedOperationError
from app.services.job_match_service import JobMatchService
from app.services.notification_service import NotificationService

logger = logging.getLogger(__name__)

METHOD_DUAL_CONFIRMATION = "dual_confirmation"
NOTIFICATION_JOB_COMPLETED = "JOB_COMPLETED"


class CompletionVerificationService(BaseService):
    def __init__(self, session) -> None:  # noqa: ANN001
        super().__init__(session)
        self._verifications = CompletionVerificationRepository(session)
        self._jobs = JobRepository(session)
        self._matches = JobMatchRepository(session)
        self._connections = ConnectionRepository(session)
        self._job_match_service = JobMatchService(session)
        self._notifications = NotificationService(session)

    async def get_for_match(self, match_id: uuid.UUID, requester_id: uuid.UUID) -> CompletionVerification:
        match, job = await self._get_match_and_job(match_id)
        if requester_id not in (match.worker_id, job.hiring_party_id):
            raise UnauthorizedOperationError("You do not have permission to view this completion status.")
        verification = await self._verifications.get_by_match(match_id)
        if verification is None:
            raise ResourceNotFoundError("CompletionVerification", match_id)
        return verification

    async def _get_match_and_job(self, match_id: uuid.UUID):
        match = await self._matches.get_by_id(match_id)
        if match is None:
            raise ResourceNotFoundError("JobMatch", match_id)
        job = await self._jobs.get_by_id(match.job_id)
        if job is None:
            raise ResourceNotFoundError("Job", match.job_id)
        return match, job

    async def create_for_match(self, match_id: uuid.UUID) -> CompletionVerification:
        """Internal use only - no requester/ownership check, since there is
        no human caller: `CheckInService.verify_pin` is the only caller.
        See module docstring."""
        if await self._verifications.get_by_match(match_id) is not None:
            raise DuplicateOperationError(f"Completion verification already exists for match {match_id}")

        try:
            verification = await self._verifications.create(match_id=match_id, method=METHOD_DUAL_CONFIRMATION)
        except RepositoryError as exc:
            await self._rollback_and_raise(exc)
        await self._commit()
        return verification

    async def confirm_completion(self, match_id: uuid.UUID, requester_id: uuid.UUID) -> CompletionVerification:
        match, job = await self._get_match_and_job(match_id)

        verification = await self._verifications.get_by_match(match_id)
        if verification is None:
            raise ResourceNotFoundError("CompletionVerification", match_id)

        is_hiring_party = requester_id == job.hiring_party_id
        is_assigned_worker = requester_id == match.worker_id

        if not is_hiring_party and not is_assigned_worker:
            raise UnauthorizedOperationError(
                "Only the hiring party or the assigned worker for this hire can confirm completion."
            )

        was_already_complete = verification.worker_confirmed and verification.hiring_party_confirmed

        try:
            if is_hiring_party:
                verification = await self._verifications.update(verification, hiring_party_confirmed=True)
            else:
                verification = await self._verifications.update(verification, worker_confirmed=True)

            now_complete = verification.worker_confirmed and verification.hiring_party_confirmed
            if now_complete and not was_already_complete:
                connection = await self._connections.get_by_pair(match.worker_id, job.hiring_party_id)
                if connection is None:
                    await self._connections.create(
                        worker_id=match.worker_id, hiring_party_id=job.hiring_party_id, jobs_completed=1
                    )
                else:
                    await self._connections.update(
                        connection, jobs_completed=connection.jobs_completed + 1
                    )
        except RepositoryError as exc:
            await self._rollback_and_raise(exc)

        await self._commit()

        now_complete = verification.worker_confirmed and verification.hiring_party_confirmed
        if now_complete and not was_already_complete:
            # Best-effort side effects - never allowed to undo the
            # already-committed confirmation above (same "swallow, log,
            # don't roll back" precedent as every other post-commit side
            # effect in this codebase).
            try:
                await self._job_match_service.mark_completed(match_id)
            except Exception:
                logger.exception("Failed to mark match %s completed after dual confirmation", match_id)

            # Imported lazily to avoid a circular import (PaymentService
            # itself composes JobMatchService/CheckInService, not this
            # service - this is the one direction of the dependency graph
            # that would otherwise cycle back here).
            from app.services.payment_service import PaymentService

            try:
                await PaymentService(self.session).release_escrow(match_id)
            except Exception:
                logger.exception("Failed to release escrow for match %s after dual confirmation", match_id)

            for user_id in {match.worker_id, job.hiring_party_id}:
                try:
                    await self._notifications.notify(
                        user_id,
                        notification_type=NOTIFICATION_JOB_COMPLETED,
                        title="Job completed",
                        message=f'"{job.title}" is marked complete.',
                        entity_type="job_match",
                        entity_id=match_id,
                    )
                except Exception:
                    logger.exception("Failed to send JOB_COMPLETED notification for match %s", match_id)

        return verification
