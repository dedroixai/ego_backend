"""Data access for PAYMENT.

Source: app/models/payment.py, docs/database-design.md Section 1.8.

`create`/`update` remain available via the inherited base methods for a
future financial service process (out of scope here - "do not implement
business logic") - there is no client-facing Create/Update schema for
Payment (see docs/api-schema-design.md).
"""

import uuid

from sqlalchemy import select

from app.models.payment import Payment
from app.repositories.base import BaseRepository


class PaymentRepository(BaseRepository[Payment]):
    model = Payment

    async def get_by_match(self, match_id: uuid.UUID) -> Payment | None:
        result = await self.session.execute(select(Payment).where(Payment.match_id == match_id))
        return result.scalar_one_or_none()

    async def get_by_order_id(self, razorpay_order_id: str) -> Payment | None:
        """Looks a payment up by Razorpay order id - what a webhook delivery
        has to key off, since it has no idea what our `match_id` is."""
        result = await self.session.execute(
            select(Payment).where(Payment.razorpay_order_id == razorpay_order_id)
        )
        return result.scalar_one_or_none()
