"""create payment_webhook_events table

Revision ID: 9541c7c347df
Revises: a1117e2873db
Create Date: 2026-09-26 00:20:00.000000

Post-hire lifecycle task, part 5 of 5. Idempotency ledger for inbound
Razorpay webhooks - see app/models/payment_webhook_event.py's docstring.
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '9541c7c347df'
down_revision: Union[str, None] = 'a1117e2873db'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'payment_webhook_events',
        sa.Column('event_id', sa.UUID(), nullable=False),
        sa.Column('razorpay_event_id', sa.String(length=64), nullable=False),
        sa.Column('event_type', sa.String(length=50), nullable=False),
        sa.Column('received_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('processed_at', sa.DateTime(timezone=True), nullable=True),
        sa.PrimaryKeyConstraint('event_id', name=op.f('pk_payment_webhook_events')),
        sa.UniqueConstraint('razorpay_event_id', name=op.f('uq_payment_webhook_events_razorpay_event_id')),
    )


def downgrade() -> None:
    op.drop_table('payment_webhook_events')
