from pydantic import BaseModel

from app.models.enums import ExpenseCategory


class Amounts(BaseModel):
    total_kurus: int  # grubun toplam harcaması
    my_share_kurus: int  # bunun içinde isteği yapanın payı


class MonthAmounts(Amounts):
    month: str  # "2026-12"


class CategoryAmounts(Amounts):
    category: ExpenseCategory


class GroupSpending(MonthAmounts):
    """Seçilen ayın özeti + ay ay gidiş."""

    expense_count: int
    by_category: list[CategoryAmounts]  # çoktan aza
    by_month: list[MonthAmounts]  # eskiden yeniye, harcamasız aylar 0
