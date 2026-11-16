"""Harcama tabloları.

Tüm tutarlar KURUŞ cinsinden tamsayıdır (BigInteger). float kullanılmaz.
"""

import uuid

from sqlalchemy import (
    BigInteger,
    CheckConstraint,
    Enum,
    ForeignKey,
    Integer,
    Numeric,
    String,
    Uuid,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.models.base import Base, Timestamps, UUIDPk
from app.models.enums import SplitType


class Expense(UUIDPk, Timestamps, Base):
    __tablename__ = "expenses"
    __table_args__ = (
        CheckConstraint("total_kurus >= 0", name="total_nonneg"),
        CheckConstraint("discount_kurus >= 0", name="discount_nonneg"),
        CheckConstraint("service_kurus >= 0", name="service_nonneg"),
    )

    group_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("groups.id", ondelete="CASCADE"), index=True
    )
    payer_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"))
    # Harcamayı uygulamaya giren kişi (ödeyen başkası olabilir)
    created_by: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"))
    title: Mapped[str] = mapped_column(String(200))
    total_kurus: Mapped[int] = mapped_column(BigInteger)
    discount_kurus: Mapped[int] = mapped_column(BigInteger, default=0, server_default="0")
    service_kurus: Mapped[int] = mapped_column(BigInteger, default=0, server_default="0")
    split_type: Mapped[SplitType] = mapped_column(Enum(SplitType, name="split_type"))
    receipt_id: Mapped[uuid.UUID | None] = mapped_column(
        ForeignKey("receipts.id", ondelete="SET NULL"), nullable=True
    )


class ExpenseItem(UUIDPk, Base):
    __tablename__ = "expense_items"

    expense_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("expenses.id", ondelete="CASCADE"), index=True
    )
    name: Mapped[str] = mapped_column(String(200))
    # Adet tamsayı olmayabilir (ör. 0,750 KG)
    qty: Mapped[float] = mapped_column(Numeric(10, 3), default=1, server_default="1")
    unit_price_kurus: Mapped[int] = mapped_column(BigInteger)
    line_total_kurus: Mapped[int] = mapped_column(BigInteger)


class ItemAssignment(Base):
    """Bir kalemi hangi kişilerin, hangi ağırlıkla paylaştığı."""

    __tablename__ = "item_assignments"
    __table_args__ = (CheckConstraint("weight > 0", name="weight_pos"),)

    item_id: Mapped[uuid.UUID] = mapped_column(
        Uuid, ForeignKey("expense_items.id", ondelete="CASCADE"), primary_key=True
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        Uuid, ForeignKey("users.id"), primary_key=True
    )
    weight: Mapped[int] = mapped_column(Integer, default=1, server_default="1")


class ExpenseShare(Base):
    """Bölüşme motorunun hesapladığı nihai pay. Σ share_kurus == total_kurus olmalıdır."""

    __tablename__ = "expense_shares"

    expense_id: Mapped[uuid.UUID] = mapped_column(
        Uuid, ForeignKey("expenses.id", ondelete="CASCADE"), primary_key=True
    )
    user_id: Mapped[uuid.UUID] = mapped_column(
        Uuid, ForeignKey("users.id"), primary_key=True, index=True
    )
    share_kurus: Mapped[int] = mapped_column(BigInteger)
