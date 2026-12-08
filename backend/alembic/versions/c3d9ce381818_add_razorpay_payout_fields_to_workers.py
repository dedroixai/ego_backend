"""add razorpay payout fields to workers

Revision ID: c3d9ce381818
Revises: a1e6f850eae5
Create Date: 2026-09-26 00:10:00.000000

Post-hire lifecycle task, part 3 of 5. Payout prerequisite: a worker needs
a Razorpay Route linked account before escrow can be released to them.
See app/models/worker.py's docstring for why only the account id and a
masked display value are stored - never raw bank/UPI details.
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'c3d9ce381818'
down_revision: Union[str, None] = 'a1e6f850eae5'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('workers', sa.Column('razorpay_account_id', sa.String(length=64), nullable=True))
    op.add_column('workers', sa.Column('payout_method', sa.String(length=10), nullable=True))
    op.add_column('workers', sa.Column('payout_account_status', sa.String(length=20), nullable=True))
    op.add_column('workers', sa.Column('payout_last4', sa.String(length=4), nullable=True))


def downgrade() -> None:
    op.drop_column('workers', 'payout_last4')
    op.drop_column('workers', 'payout_account_status')
    op.drop_column('workers', 'payout_method')
    op.drop_column('workers', 'razorpay_account_id')
