"""PAYMENT_WEBHOOK_EVENT entity - idempotency ledger for inbound Razorpay
webhooks.

New table (post-hire lifecycle task, not in the original ER/class
diagrams - infrastructure for the real payment integration, not a product
entity). Razorpay (like most payment providers) may deliver the same
webhook event more than once, and delivery order is not guaranteed -
`razorpay_event_id` is UNIQUE so `PaymentService.handle_webhook` can
attempt to `create()` a row first and treat a `DuplicateRecordError` as
"already processed, no-op, return 200" before touching any business state
(see app/services/payment_service.py). Not linked to `Payment`/`JobMatch`
by FK - a webhook can reference a payment that doesn't resolve to a row we
recognize (e.g. a stale/misdirected event), and this ledger's only job is
recording "have we seen this event id," not modeling the payment itself.
"""

import uuid
from datetime import datetime

from sqlalchemy import DateTime, String, func
from sqlalchemy.dialects.postgresql import UUID as PG_UUID
from sqlalchemy.orm import Mapped, mapped_column

from app.db.base import Base


class PaymentWebhookEvent(Base):
    __tablename__ = "payment_webhook_events"

    event_id: Mapped[uuid.UUID] = mapped_column(PG_UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    razorpay_event_id: Mapped[str] = mapped_column(String(64), nullable=False, unique=True)
    event_type: Mapped[str] = mapped_column(String(50), nullable=False)
    received_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    processed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    def __repr__(self) -> str:
        return (
            f"PaymentWebhookEvent(event_id={self.event_id!r}, "
            f"razorpay_event_id={self.razorpay_event_id!r}, event_type={self.event_type!r})"
        )
