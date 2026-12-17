"""expense category and spent_on

Revision ID: 7d1e5b93c0a4
Revises: 2a24b7520e75
Create Date: 2026-12-14 18:30:00.000000
"""
from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op

revision: str = '7d1e5b93c0a4'
down_revision: str | None = '2a24b7520e75'
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

_category = sa.Enum(
    'GROCERIES', 'DINING', 'HOUSING', 'BILLS', 'TRANSPORT', 'TRAVEL', 'LEISURE', 'OTHER',
    name='expense_category',
)


def upgrade() -> None:
    # add_column enum türünü kendisi oluşturmaz
    _category.create(op.get_bind())
    op.add_column('expenses', sa.Column('category', _category, server_default='OTHER', nullable=False))
    # Mevcut satırlar: eklendikleri gün (Türkiye takvimi)
    op.add_column('expenses', sa.Column('spent_on', sa.Date(), nullable=True))
    op.execute("UPDATE expenses SET spent_on = (created_at AT TIME ZONE 'Europe/Istanbul')::date")
    op.alter_column('expenses', 'spent_on', nullable=False)
    op.create_index('ix_expenses_group_id_spent_on', 'expenses', ['group_id', 'spent_on'], unique=False)


def downgrade() -> None:
    op.drop_index('ix_expenses_group_id_spent_on', table_name='expenses')
    op.drop_column('expenses', 'spent_on')
    op.drop_column('expenses', 'category')
    _category.drop(op.get_bind())
