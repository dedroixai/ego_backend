"""Business logic for WITHDRAWAL.

Source: app/models/withdrawal.py, docs/database-design.md Section 1.9.

Business rule implemented: a worker may only request withdrawals for
themselves, and only list their own withdrawal history
(`Worker.withdrawEarnings()` in the class diagram). `amount > 0` is already
enforced by the Pydantic schema and a DB CHECK constraint - not re-checked
here.

No payment-processing/commission logic here at all (explicitly out of
scope - "do not implement... Payments"). `request_withdrawal` only records
a withdrawal *request*; it moves no money and decides no payout amount.

`status` has no defined default anywhere (same undefined-enum situation as
JobService) - required, caller-supplied for `request_withdrawal`. For the
system-recorded path below, the vocabulary is
`{"queued", "processing", "paid", "failed"}` - see `record_payout`.

`record_payout` (post-hire lifecycle task, new) is the other, system-only
half: called exclusively by `PaymentService.release_escrow` the instant a
hire's escrow is released, so the worker has a payout-history row to look
at (`match_id` set, distinguishing it from a `request_withdrawal` row,
which always has `match_id` null). Still records only - see
app/services/payment_service.py's `release_escrow` docstring for exactly
what "released" means today (a ledger status, not yet an automatic bank
transfer, pending Razorpay Route being enabled on the account).
"""

import uuid
from collections.abc import Sequence
from decimal import Decimal

from app.models.withdrawal import Withdrawal
from app.repositories.exceptions import RepositoryError
from app.repositories.withdrawal_repository import WithdrawalRepository
from app.repositories.worker_repository import WorkerRepository
from app.services.base import BaseService
from app.services.exceptions import ResourceNotFoundError, UnauthorizedOperationError


class WithdrawalService(BaseService):
    def __init__(self, session) -> None:  # noqa: ANN001
        super().__init__(session)
        self._withdrawals = WithdrawalRepository(session)
        self._workers = WorkerRepository(session)

    async def list_for_worker(
        self, worker_id: uuid.UUID, requester_id: uuid.UUID, *, limit: int = 100, offset: int = 0
    ) -> Sequence[Withdrawal]:
        if requester_id != worker_id:
            raise UnauthorizedOperationError("You can only view your own withdrawal history.")
        return await self._withdrawals.list_by_worker(worker_id, limit=limit, offset=offset)

    async def request_withdrawal(
        self, worker_id: uuid.UUID, requester_id: uuid.UUID, *, amount: Decimal, status: str
    ) -> Withdrawal:
        if requester_id != worker_id:
            raise UnauthorizedOperationError("You can only request withdrawals for yourself.")

        if await self._workers.get_by_id(worker_id) is None:
            raise ResourceNotFoundError("Worker", worker_id)

        try:
            withdrawal = await self._withdrawals.create(worker_id=worker_id, amount=amount, status=status)
        except RepositoryError as exc:
            await self._rollback_and_raise(exc)
        await self._commit()
        return withdrawal

    async def record_payout(self, worker_id: uuid.UUID, match_id: uuid.UUID, *, amount: Decimal) -> Withdrawal:
        """Internal use only - no requester check, no human caller. See
        module docstring."""
        try:
            payout = await self._withdrawals.create(
                worker_id=worker_id, match_id=match_id, amount=amount, status="queued"
            )
        except RepositoryError as exc:
            await self._rollback_and_raise(exc)
        await self._commit()
        return payout
