"""add shift times and lifecycle fks

Revision ID: 5da73067c074
Revises: f42070bde395
Create Date: 2026-09-26 00:00:00.000000

Post-hire lifecycle task, part 1 of 5. Adds:
- jobs.scheduled_start_at / scheduled_end_at - the shift time a hired
  worker checks in for and the "starts in HH:MM:SS" countdown is computed
  from. One pair per job posting (shared across every accepted worker on
  a multi-opening job), both nullable.
- disputes.match_id, ratings.match_id, withdrawals.match_id - nullable
  FKs to job_matches.match_id, pinpointing which specific hire each row
  is about once a job can have multiple simultaneous accepted workers.
  ratings also gets a UNIQUE (match_id, from_user_id) index (Postgres
  unique indexes allow multiple NULLs, so the legacy job_id-only rating
  path is unaffected).

See app/models/job.py, app/models/dispute.py, app/models/rating.py,
app/models/withdrawal.py docstrings for the full reasoning.
"""
from typing import Sequence, Union

from alembic import op
import sqlalchemy as sa


# revision identifiers, used by Alembic.
revision: str = '5da73067c074'
down_revision: Union[str, None] = 'f42070bde395'
branch_labels: Union[str, Sequence[str], None] = None
depends_on: Union[str, Sequence[str], None] = None


def upgrade() -> None:
    op.add_column('jobs', sa.Column('scheduled_start_at', sa.DateTime(timezone=True), nullable=True))
    op.add_column('jobs', sa.Column('scheduled_end_at', sa.DateTime(timezone=True), nullable=True))

    op.add_column('disputes', sa.Column('match_id', sa.UUID(), nullable=True))
    op.create_index(op.f('ix_disputes_match_id'), 'disputes', ['match_id'], unique=False)
    op.create_foreign_key(
        op.f('fk_disputes_match_id_job_matches'), 'disputes', 'job_matches', ['match_id'], ['match_id']
    )

    op.add_column('ratings', sa.Column('match_id', sa.UUID(), nullable=True))
    op.create_index(op.f('ix_ratings_match_id'), 'ratings', ['match_id'], unique=False)
    op.create_index(
        'uq_ratings_match_id_from_user_id', 'ratings', ['match_id', 'from_user_id'], unique=True
    )
    op.create_foreign_key(
        op.f('fk_ratings_match_id_job_matches'), 'ratings', 'job_matches', ['match_id'], ['match_id']
    )

    op.add_column('withdrawals', sa.Column('match_id', sa.UUID(), nullable=True))
    op.create_index(op.f('ix_withdrawals_match_id'), 'withdrawals', ['match_id'], unique=False)
    op.create_foreign_key(
        op.f('fk_withdrawals_match_id_job_matches'), 'withdrawals', 'job_matches', ['match_id'], ['match_id']
    )


def downgrade() -> None:
    op.drop_constraint(op.f('fk_withdrawals_match_id_job_matches'), 'withdrawals', type_='foreignkey')
    op.drop_index(op.f('ix_withdrawals_match_id'), table_name='withdrawals')
    op.drop_column('withdrawals', 'match_id')

    op.drop_constraint(op.f('fk_ratings_match_id_job_matches'), 'ratings', type_='foreignkey')
    op.drop_index('uq_ratings_match_id_from_user_id', table_name='ratings')
    op.drop_index(op.f('ix_ratings_match_id'), table_name='ratings')
    op.drop_column('ratings', 'match_id')

    op.drop_constraint(op.f('fk_disputes_match_id_job_matches'), 'disputes', type_='foreignkey')
    op.drop_index(op.f('ix_disputes_match_id'), table_name='disputes')
    op.drop_column('disputes', 'match_id')

    op.drop_column('jobs', 'scheduled_end_at')
    op.drop_column('jobs', 'scheduled_start_at')
