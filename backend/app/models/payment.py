"""PAYMENT entity - escrow/payment record for a hire (one-to-one with JOB_MATCH).

Source: diagrams/er_diagram.mermaid (PAYMENT), docs/database-design.md Section 1.8.

Deviation: `paymentMethod` (class diagram only) is NOT implemented - see
docs/database-design.md Section 7.8 and docs/model-implementation.md.

Re-keyed from `job_id` to `match_id` (post-hire lifecycle task): the ER
diagram's `JOB |o--|| PAYMENT` reads naturally for a single-worker job, but
a job can have multiple simultaneous accepted workers ("2 openings" is
real, existing product copy on the job detail screen) - one `Payment` per
job would only ever let ONE of those hires be paid. Re-keying to
`job_matches.match_id` (still UNIQUE - one payment per hire) makes each
accepted worker's payment independent, which is what "pay this specific
worker for this specific hire" actually requires. Safe to do as a
non-backfilled migration: this table has no service/endpoint layer yet
(nothing writes real rows today), per docs/service-layer.md.

`razorpay_order_id`/`razorpay_payment_id`/`razorpay_transfer_id` back the
real Razorpay Route integration (order -> capture -> on-hold transfer ->
release) built in the following task; all nullable since they're populated
as the payment progresses through Razorpay's own lifecycle, not at row
creation.
"""

import uuid
from datetime import datetime
from decimal import Decimal
from typing import TYPE_CHECKING

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, Numeric, String
from sqlalchemy.dialects.postgresql import UUID as PG_UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base

if TYPE_CHECKING:
    from app.models.job_match import JobMatch


class Payment(Base):
    __tablename__ = "payments"
    __table_args__ = (
        CheckConstraint("amount >= 0", name="amount_non_negative"),
        CheckConstraint("platform_fee >= 0", name="platform_fee_non_negative"),
    )

    payment_id: Mapped[uuid.UUID] = mapped_column(PG_UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    # UNIQUE enforces one payment per hire (see module docstring for why
    # this is match_id, not job_id).
    match_id: Mapped[uuid.UUID] = mapped_column(
        PG_UUID(as_uuid=True), ForeignKey("job_matches.match_id"), nullable=False, unique=True
    )

    amount: Mapped[Decimal] = mapped_column(Numeric(10, 2), nullable=False)
    platform_fee: Mapped[Decimal | None] = mapped_column(Numeric(10, 2), nullable=True)
    escrow_status: Mapped[str] = mapped_column(String(30), nullable=False)
    status: Mapped[str] = mapped_column(String(30), nullable=False)
    release_date: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    razorpay_order_id: Mapped[str | None] = mapped_column(String(64), nullable=True, index=True)
    razorpay_payment_id: Mapped[str | None] = mapped_column(String(64), nullable=True, index=True)
    razorpay_transfer_id: Mapped[str | None] = mapped_column(String(64), nullable=True, index=True)

    match: Mapped["JobMatch"] = relationship(back_populates="payment")

    def __repr__(self) -> str:
        return f"Payment(payment_id={self.payment_id!r}, match_id={self.match_id!r}, amount={self.amount!r})"
