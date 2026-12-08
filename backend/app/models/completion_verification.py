"""COMPLETION_VERIFICATION entity - how a specific hire's completion was verified.

One-to-one with JOB_MATCH.

Source: diagrams/er_diagram.mermaid (COMPLETION_VERIFICATION),
docs/database-design.md Section 1.12.

Deviation: `otpCode` (class diagram only) is NOT implemented - see
docs/database-design.md Section 7.8 and docs/model-implementation.md.
`verifiedAt` (also class-diagram-only, also previously not implemented) IS
now implemented as the two `*_confirmed_at` timestamps below - see their
own docstring.

Re-keyed from `job_id` to `match_id` (post-hire lifecycle task), same
reasoning as `Payment` (see app/models/payment.py's docstring): a job with
multiple simultaneous accepted workers needs each hire's completion
verified independently, not one verification row shared across every
worker on the job. Safe to do as a non-backfilled migration - zero API
endpoints exist for this table today (docs/service-layer.md).

`worker_confirmed_at`/`hiring_party_confirmed_at` are new: the previous
task flagged "no timestamp field exists" as a gap. Needed by the new
payout-release flow to detect a stalled confirmation (one side confirmed,
the other hasn't, for an unreasonably long time) without any background
job - see docs/service-layer.md's staleness-check note.

`worker_proof_url` is new: the worker's "mark complete" step now requires
photo proof (product decision), stored the same way as every other
image-reference field in this codebase - a Firebase Storage download URL,
never the image binary itself (see Worker.profile_image_url / Job.image_url).
"""

import uuid
from datetime import datetime
from typing import TYPE_CHECKING

from sqlalchemy import Boolean, DateTime, ForeignKey, String, Text
from sqlalchemy.dialects.postgresql import UUID as PG_UUID
from sqlalchemy.orm import Mapped, mapped_column, relationship

from app.db.base import Base

if TYPE_CHECKING:
    from app.models.job_match import JobMatch


class CompletionVerification(Base):
    __tablename__ = "completion_verifications"

    verification_id: Mapped[uuid.UUID] = mapped_column(
        PG_UUID(as_uuid=True), primary_key=True, default=uuid.uuid4
    )
    # UNIQUE enforces one verification per hire (see module docstring).
    match_id: Mapped[uuid.UUID] = mapped_column(
        PG_UUID(as_uuid=True), ForeignKey("job_matches.match_id"), nullable=False, unique=True
    )

    method: Mapped[str] = mapped_column(String(20), nullable=False)
    qr_code: Mapped[str | None] = mapped_column(Text, nullable=True)
    worker_confirmed: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    hiring_party_confirmed: Mapped[bool] = mapped_column(Boolean, nullable=False, default=False)
    worker_confirmed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    hiring_party_confirmed_at: Mapped[datetime | None] = mapped_column(DateTime(timezone=True), nullable=True)
    worker_proof_url: Mapped[str | None] = mapped_column(String(2048), nullable=True)

    match: Mapped["JobMatch"] = relationship(back_populates="completion_verification")

    def __repr__(self) -> str:
        return f"CompletionVerification(verification_id={self.verification_id!r}, match_id={self.match_id!r})"
