"""rekey payments and completion_verifications to match_id

Revision ID: a1e6f850eae5
Revises: 5da73067c074
Create Date: 2026-09-26 00:05:00.000000

Post-hire lifecycle task, part 2 of 5. Drops `payments.job_id` and
`completion_verifications.job_id` (each was UNIQUE, one-to-one with JOB)
and replaces them with a UNIQUE `match_id` FK to job_matches.match_id -
one-to-one with a specific hire instead of the job posting as a whole, so
a job with multiple simultaneous accepted workers can have each hire paid
and verified independently. Also adds the Razorpay identifier columns to
`payments` and the confirmation-timestamp/proof columns to
`completion_verifications`.

Not a backfill migration: neither table has a real service/endpoint layer
yet (docs/service-layer.md - "no PaymentService", "zero endpoints" for
CompletionVerification), so there is no production data to preserve
across the re-key. If that's no longer true by the time this runs, STOP -
a manual, product-directed backfill decision is needed instead (one
job_id row cannot be safely auto-split across N job_matches rows for a
multi-worker job).

See app/models/payment.py and app/models/completion_verification.py
docstrings for the full reasoning.
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'a1e6f850eae5'
down_revision: Union[str, None] = '5da73067c074'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    # --- payments: job_id -> match_id ---
    op.drop_constraint(op.f('fk_payments_job_id_jobs'), 'payments', type_='foreignkey')
    op.drop_constraint(op.f('uq_payments_job_id'), 'payments', type_='unique')
    op.drop_column('payments', 'job_id')

    op.add_column('payments', sa.Column('match_id', sa.UUID(), nullable=False))
    op.create_unique_constraint(op.f('uq_payments_match_id'), 'payments', ['match_id'])
    op.create_foreign_key(
        op.f('fk_payments_match_id_job_matches'), 'payments', 'job_matches', ['match_id'], ['match_id']
    )

    op.add_column('payments', sa.Column('razorpay_order_id', sa.String(length=64), nullable=True))
    op.create_index(op.f('ix_payments_razorpay_order_id'), 'payments', ['razorpay_order_id'], unique=False)
    op.add_column('payments', sa.Column('razorpay_payment_id', sa.String(length=64), nullable=True))
    op.create_index(op.f('ix_payments_razorpay_payment_id'), 'payments', ['razorpay_payment_id'], unique=False)
    op.add_column('payments', sa.Column('razorpay_transfer_id', sa.String(length=64), nullable=True))
    op.create_index(op.f('ix_payments_razorpay_transfer_id'), 'payments', ['razorpay_transfer_id'], unique=False)

    # --- completion_verifications: job_id -> match_id ---
    op.drop_constraint(
        op.f('fk_completion_verifications_job_id_jobs'), 'completion_verifications', type_='foreignkey'
    )
    op.drop_constraint(op.f('uq_completion_verifications_job_id'), 'completion_verifications', type_='unique')
    op.drop_column('completion_verifications', 'job_id')

    op.add_column('completion_verifications', sa.Column('match_id', sa.UUID(), nullable=False))
    op.create_unique_constraint(
        op.f('uq_completion_verifications_match_id'), 'completion_verifications', ['match_id']
    )
    op.create_foreign_key(
        op.f('fk_completion_verifications_match_id_job_matches'),
        'completion_verifications', 'job_matches', ['match_id'], ['match_id'],
    )

    op.add_column(
        'completion_verifications', sa.Column('worker_confirmed_at', sa.DateTime(timezone=True), nullable=True)
    )
    op.add_column(
        'completion_verifications',
        sa.Column('hiring_party_confirmed_at', sa.DateTime(timezone=True), nullable=True),
    )
    op.add_column(
        'completion_verifications', sa.Column('worker_proof_url', sa.String(length=2048), nullable=True)
    )


def downgrade() -> None:
    op.drop_column('completion_verifications', 'worker_proof_url')
    op.drop_column('completion_verifications', 'hiring_party_confirmed_at')
    op.drop_column('completion_verifications', 'worker_confirmed_at')

    op.drop_constraint(
        op.f('fk_completion_verifications_match_id_job_matches'), 'completion_verifications', type_='foreignkey'
    )
    op.drop_constraint(
        op.f('uq_completion_verifications_match_id'), 'completion_verifications', type_='unique'
    )
    op.drop_column('completion_verifications', 'match_id')
    op.add_column('completion_verifications', sa.Column('job_id', sa.UUID(), nullable=False))
    op.create_foreign_key(
        op.f('fk_completion_verifications_job_id_jobs'), 'completion_verifications', 'jobs', ['job_id'], ['job_id']
    )
    op.create_unique_constraint(
        op.f('uq_completion_verifications_job_id'), 'completion_verifications', ['job_id']
    )

    op.drop_index(op.f('ix_payments_razorpay_transfer_id'), table_name='payments')
    op.drop_column('payments', 'razorpay_transfer_id')
    op.drop_index(op.f('ix_payments_razorpay_payment_id'), table_name='payments')
    op.drop_column('payments', 'razorpay_payment_id')
    op.drop_index(op.f('ix_payments_razorpay_order_id'), table_name='payments')
    op.drop_column('payments', 'razorpay_order_id')

    op.drop_constraint(op.f('fk_payments_match_id_job_matches'), 'payments', type_='foreignkey')
    op.drop_constraint(op.f('uq_payments_match_id'), 'payments', type_='unique')
    op.drop_column('payments', 'match_id')
    op.add_column('payments', sa.Column('job_id', sa.UUID(), nullable=False))
    op.create_foreign_key(op.f('fk_payments_job_id_jobs'), 'payments', 'jobs', ['job_id'], ['job_id'])
    op.create_unique_constraint(op.f('uq_payments_job_id'), 'payments', ['job_id'])
