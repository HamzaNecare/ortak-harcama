"""recurring expenses

Revision ID: b3f86a21d7e9
Revises: 7d1e5b93c0a4
Create Date: 2026-12-14 19:10:00.000000
"""
from collections.abc import Sequence

import sqlalchemy as sa
from alembic import op
from sqlalchemy.dialects import postgresql

revision: str = 'b3f86a21d7e9'
down_revision: str | None = '7d1e5b93c0a4'
branch_labels: str | Sequence[str] | None = None
depends_on: str | Sequence[str] | None = None

# Türler önceki migration'larda oluşturuldu; burada yeniden oluşturulmaz
_category = postgresql.ENUM(name='expense_category', create_type=False)
_split_type = postgresql.ENUM(name='split_type', create_type=False)


def upgrade() -> None:
    op.create_table('recurring_expenses',
    sa.Column('group_id', sa.Uuid(), nullable=False),
    sa.Column('payer_id', sa.Uuid(), nullable=False),
    sa.Column('created_by', sa.Uuid(), nullable=False),
    sa.Column('title', sa.String(length=200), nullable=False),
    sa.Column('category', _category, nullable=False),
    sa.Column('amount_kurus', sa.BigInteger(), nullable=False),
    sa.Column('split_type', _split_type, nullable=False),
    sa.Column('day_of_month', sa.SmallInteger(), nullable=False),
    sa.Column('next_on', sa.Date(), nullable=False),
    sa.Column('id', sa.Uuid(), nullable=False),
    sa.Column('created_at', sa.DateTime(timezone=True), server_default=sa.text('now()'), nullable=False),
    sa.CheckConstraint('amount_kurus > 0', name=op.f('ck_recurring_expenses_amount_pos')),
    sa.CheckConstraint('day_of_month BETWEEN 1 AND 31', name=op.f('ck_recurring_expenses_day_valid')),
    sa.CheckConstraint("split_type <> 'ITEMIZED'", name=op.f('ck_recurring_expenses_not_itemized')),
    sa.ForeignKeyConstraint(['created_by'], ['users.id'], name=op.f('fk_recurring_expenses_created_by_users')),
    sa.ForeignKeyConstraint(['group_id'], ['groups.id'], name=op.f('fk_recurring_expenses_group_id_groups'), ondelete='CASCADE'),
    sa.ForeignKeyConstraint(['payer_id'], ['users.id'], name=op.f('fk_recurring_expenses_payer_id_users')),
    sa.PrimaryKeyConstraint('id', name=op.f('pk_recurring_expenses'))
    )
    op.create_index(op.f('ix_recurring_expenses_group_id'), 'recurring_expenses', ['group_id'], unique=False)
    op.create_index(op.f('ix_recurring_expenses_next_on'), 'recurring_expenses', ['next_on'], unique=False)
    op.create_table('recurring_participants',
    sa.Column('recurring_id', sa.Uuid(), nullable=False),
    sa.Column('user_id', sa.Uuid(), nullable=False),
    sa.Column('weight', sa.Integer(), server_default='1', nullable=False),
    sa.CheckConstraint('weight > 0', name=op.f('ck_recurring_participants_weight_pos')),
    sa.ForeignKeyConstraint(['recurring_id'], ['recurring_expenses.id'], name=op.f('fk_recurring_participants_recurring_id_recurring_expenses'), ondelete='CASCADE'),
    sa.ForeignKeyConstraint(['user_id'], ['users.id'], name=op.f('fk_recurring_participants_user_id_users')),
    sa.PrimaryKeyConstraint('recurring_id', 'user_id', name=op.f('pk_recurring_participants'))
    )
    op.add_column('expenses', sa.Column('recurring_id', sa.Uuid(), nullable=True))
    op.create_foreign_key(op.f('fk_expenses_recurring_id_recurring_expenses'), 'expenses', 'recurring_expenses', ['recurring_id'], ['id'], ondelete='SET NULL')
    op.create_unique_constraint('uq_expenses_recurring_day', 'expenses', ['recurring_id', 'spent_on'])


def downgrade() -> None:
    op.drop_constraint('uq_expenses_recurring_day', 'expenses', type_='unique')
    op.drop_constraint(op.f('fk_expenses_recurring_id_recurring_expenses'), 'expenses', type_='foreignkey')
    op.drop_column('expenses', 'recurring_id')
    op.drop_table('recurring_participants')
    op.drop_index(op.f('ix_recurring_expenses_next_on'), table_name='recurring_expenses')
    op.drop_index(op.f('ix_recurring_expenses_group_id'), table_name='recurring_expenses')
    op.drop_table('recurring_expenses')
