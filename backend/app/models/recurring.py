"""Düzenli harcamalar (kira, internet…): her ay kendiliğinden eklenen harcamanın kuralı.

Aynı ayın iki kez eklenmesi veritabanı düzeyinde engellenir:
expenses UNIQUE(recurring_id, spent_on).
"""

import uuid
from datetime import date

from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    Date,
    Enum,
    ForeignKey,
    Integer,
    SmallInteger,
    String,
    Uuid,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.models.base import Base, Timestamps, UUIDPk
from app.models.enums import ExpenseCategory, SplitType


class RecurringExpense(UUIDPk, Timestamps, Base):
    __tablename__ = "recurring_expenses"
    __table_args__ = (
        CheckConstraint("amount_kurus > 0", name="amount_pos"),
        CheckConstraint("day_of_month BETWEEN 1 AND 31", name="day_valid"),
        # Her ay kalemler değişeceği için ürün bazında bölüşme düzenli olamaz
        CheckConstraint("split_type <> 'ITEMIZED'", name="not_itemized"),
    )

    group_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("groups.id", ondelete="CASCADE"), index=True
    )
    payer_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"))
    created_by: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"))
    title: Mapped[str] = mapped_column(String(200))
    category: Mapped[ExpenseCategory] = mapped_column(
        Enum(ExpenseCategory, name="expense_category")
    )
    amount_kurus: Mapped[int] = mapped_column(BigInteger)
    split_type: Mapped[SplitType] = mapped_column(Enum(SplitType, name="split_type"))
    # 29–31 seçilirse kısa aylarda ayın son günü kullanılır
    day_of_month: Mapped[int] = mapped_column(SmallInteger)
    # Sıradaki ekleme günü; harcama oluşunca bir sonraki aya ilerler
    next_on: Mapped[date] = mapped_column(Date, index=True)


class RecurringParticipant(Base):
    __tablename__ = "recurring_participants"
    __table_args__ = (CheckConstraint("weight > 0", name="weight_pos"),)

    recurring_id: Mapped[uuid.UUID] = mapped_column(
        Uuid, ForeignKey("recurring_expenses.id", ondelete="CASCADE"), primary_key=True
    )
    user_id: Mapped[uuid.UUID] = mapped_column(Uuid, ForeignKey("users.id"), primary_key=True)
    weight: Mapped[int] = mapped_column(Integer, default=1, server_default="1")
