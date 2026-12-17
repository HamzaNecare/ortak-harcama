"""Harcama özeti: bir grubun aylık ve kategoriye göre toplamları.

Özet saklanmaz, her istekte harcama kayıtlarından hesaplanır; harcama silinince
kendiliğinden doğru kalır. Borç kapatma ödemeleri harcama değildir, özete girmez.
"""

import uuid
from datetime import date
from typing import Annotated

from fastapi import APIRouter, Query
from sqlalchemy import and_, extract, func, select

from app.api.deps import CurrentUser
from app.core.clock import add_months, today
from app.core.db import DbSession
from app.models import Expense, ExpenseShare
from app.schemas.summary import CategoryAmounts, GroupSpending, MonthAmounts
from app.services.membership import require_membership

router = APIRouter(prefix="/groups/{group_id}", tags=["özet"])

MAX_MONTHS = 12
MIN_MONTHS = 6  # yeni bir grupta da karşılaştırma için en az bu kadar ay gösterilir

Month = Annotated[str, Query(pattern=r"^20\d{2}-(0[1-9]|1[0-2])$", examples=["2026-12"])]


def _key(d: date) -> str:
    return f"{d.year}-{d.month:02d}"


@router.get("/summary")
def get_summary(
    group_id: uuid.UUID, user: CurrentUser, db: DbSession, month: Month | None = None
) -> GroupSpending:
    require_membership(db, group_id, user.id)
    this_month = today().replace(day=1)
    selected = date.fromisoformat(f"{month}-01") if month else this_month

    def totals(*group_by, since: date, until: date):
        """[since, until) aralığında gruplanmış (…, harcama sayısı, toplam, benim payım)."""
        return db.execute(
            select(
                *group_by,
                func.count(Expense.id),
                func.sum(Expense.total_kurus),
                func.coalesce(func.sum(ExpenseShare.share_kurus), 0),
            )
            # Kişi başına tek pay satırı vardır; bu birleşim harcamayı çoğaltmaz
            .outerjoin(
                ExpenseShare,
                and_(ExpenseShare.expense_id == Expense.id, ExpenseShare.user_id == user.id),
            )
            .where(
                Expense.group_id == group_id,
                Expense.spent_on >= since,
                Expense.spent_on < until,
            )
            .group_by(*group_by)
        ).all()

    by_category = [
        (category, count, int(total), int(mine))
        for category, count, total, mine in totals(
            Expense.category, since=selected, until=add_months(selected, 1)
        )
    ]
    by_category.sort(key=lambda row: (-row[2], row[0].value))

    per_month = {
        f"{int(y)}-{int(m):02d}": (int(total), int(mine))
        for y, m, _, total, mine in totals(
            extract("year", Expense.spent_on),
            extract("month", Expense.spent_on),
            since=add_months(this_month, 1 - MAX_MONTHS),
            until=add_months(this_month, 1),
        )
    }
    months = [_key(add_months(this_month, -i)) for i in range(MAX_MONTHS - 1, -1, -1)]
    while len(months) > MIN_MONTHS and months[0] not in per_month:
        months.pop(0)  # grubun ilk harcamasından önceki boş aylar

    return GroupSpending(
        month=_key(selected),
        total_kurus=sum(row[2] for row in by_category),
        my_share_kurus=sum(row[3] for row in by_category),
        expense_count=sum(row[1] for row in by_category),
        by_category=[
            CategoryAmounts(category=c, total_kurus=total, my_share_kurus=mine)
            for c, _, total, mine in by_category
        ],
        by_month=[
            MonthAmounts(month=key, total_kurus=total, my_share_kurus=mine)
            for key in months
            for total, mine in [per_month.get(key, (0, 0))]
        ],
    )
