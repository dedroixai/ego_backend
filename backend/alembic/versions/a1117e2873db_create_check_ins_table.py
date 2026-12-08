"""create check_ins table

Revision ID: a1117e2873db
Revises: c3d9ce381818
Create Date: 2026-09-26 00:15:00.000000

Post-hire lifecycle task, part 4 of 5. See app/models/check_in.py's
docstring for the PIN policy this table backs.
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = 'a1117e2873db'
down_revision: Union[str, None] = 'c3d9ce381818'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.create_table(
        'check_ins',
        sa.Column('check_in_id', sa.UUID(), nullable=False),
        sa.Column('match_id', sa.UUID(), nullable=False),
        sa.Column('pin_code', sa.String(length=6), nullable=False),
        sa.Column('generated_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
        sa.Column('expires_at', sa.DateTime(timezone=True), nullable=False),
        sa.Column('attempts', sa.Integer(), nullable=False),
        sa.Column('status', sa.String(length=20), nullable=False),
        sa.Column('verified_at', sa.DateTime(timezone=True), nullable=True),
        sa.CheckConstraint('attempts >= 0', name=op.f('ck_check_ins_attempts_non_negative')),
        sa.ForeignKeyConstraint(
            ['match_id'], ['job_matches.match_id'], name=op.f('fk_check_ins_match_id_job_matches')
        ),
        sa.PrimaryKeyConstraint('check_in_id', name=op.f('pk_check_ins')),
        sa.UniqueConstraint('match_id', name=op.f('uq_check_ins_match_id')),
    )


def downgrade() -> None:
    op.drop_table('check_ins')
