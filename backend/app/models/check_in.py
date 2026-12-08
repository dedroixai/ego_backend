"""CHECK_IN entity - a one-time PIN a worker enters to confirm they've
arrived at the workplace for a specific hire.

New table (post-hire lifecycle task, not in the original ER/class
diagrams - those predate the check-in step being a product requirement).
One-to-one with JOB_MATCH: a PIN is generated once escrow payment is held
for a hire, and (re)issued only for that hire.

PIN policy (service-layer constants, not enforced here - see
app/services/check_in_service.py): 6 digits, 10-minute expiry, 5 max wrong
attempts before `status` becomes `"locked"` and the business must
regenerate. `pin_code` is a verification secret - excluded from every
general response schema (same "qr_code excluded from
CompletionVerificationResponse" precedent) and only ever returned in the
one response to the business's own generate/regenerate call.
"""

import uuid
from datetime import datetime
from typing import TYPE_CHECKING

from sqlalchemy import CheckConstraint, DateTime, ForeignKey, Integer, String, func
from sqlalchemy.dialects.postgresql import UUID as PG_UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base

if TYPE_CHECKING:
    from app.models.job_match import JobMatch


class CheckIn(Base):
    __tablename__ = "check_ins"
    __table_args__ = (CheckConstraint("attempts >= 0", name="attempts_non_negative"),)

    check_in_id: Mapped[uuid.UUID] = mapped_column(PG_UUID(as_uuid=True), primary_key=True, default=uuid.uuid4)
    # UNIQUE enforces one check-in record per hire.
    match_id: Mapped[uuid.UUID] = mapped_column(
        PG_UUID(as_uuid=True), ForeignKey("job_matches.match_id"), nullable=False, unique=True
    )

    pin_code: Mapped[str] = mapped_column(String(6), nullable=False)
    generated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), nullable=False, server_default=func.now()
    )
    expires_at: Mapped[datetime] = mapped_column(DateTime(timezone=True), nullable=False)
    attempts: Mapped[int] = mapped_column(Integer, nullable=False, default=0)
    # "pending" | "verified" | "expired" | "locked" - service-layer-only
    # vocabulary, no DB CHECK, consistent with every other status-shaped
    # column in this schema.
    status: Mapped[str] = mapped_column(String(20), nullable=False, default="pending")
    verified_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)

    match: Mapped["JobMatch"] = relationship(back_populates="check_in")

    def __repr__(self) -> str:
        return f"CheckIn(check_in_id={self.check_in_id!r}, match_id={self.match_id!r}, status={self.status!r})"
