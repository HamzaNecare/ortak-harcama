"""expense item position

Revision ID: e81c5d2f4a96
Revises: b3f86a21d7e9
Create Date: 2026-12-26 17:00:00.000000
"""
from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = 'e81c5d2f4a96'
down_revision: str | None = 'b3f86a21d7e9'
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None


def upgrade() -> None:
    op.add_column('expense_items', sa.Column('position', sa.Integer(), server_default='0', nullable=False))


def downgrade() -> None:
    op.drop_column('expense_items', 'position')
