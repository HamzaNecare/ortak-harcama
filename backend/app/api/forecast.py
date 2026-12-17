"""Bu haftanın harcama tahmini: her kişinin kendi geçmişinden regresyonla.

Tahmin = değişken harcamanın tahmini + bu haftaki düzenli giderler.
- Değişken harcama, elle eklenen harcamalardaki paydır. Model (app/forecast) kişinin son 8
  tamamlanmış haftasından bu haftayı tahmin eder. Hafta içinde tahmin aşıldıysa şimdiye
  kadar harcanan kullanılır: hafta, harcanmış olandan az bitemez.
- Düzenli giderlerin (kira, internet) tutarı ve günü bellidir; tahmin edilmez, bu haftaya
  düşen paylar olduğu gibi eklenir.
- Kişinin gruptaki ilk harcaması 8 haftadan yeniyse tahmin verilmez: model en az 8 haftalık
  geçmişle eğitildi.

Herkes yalnızca kendi tahminini ve grubun toplamını görür. Tahmin saklanmaz, her istekte
hesaplanır.
"""

import uuid
from datetime import timedelta

from fastapi import APIRouter
from sqlalchemy import func, select

from app.api.deps import CurrentUser
from app.core.clock import today
from app.core.db import DbSession
from app.forecast.model import weekly_model
from app.models import Expense, ExpenseShare, RecurringExpense, RecurringParticipant
from app.schemas.forecast import GroupWeekForecast, MyWeekForecast, WeekForecast
from app.services.membership import member_names, require_membership
from app.services.recurring import shares_of

router = APIRouter(prefix="/groups/{group_id}", tags=["özet"])


def _lira(kurus: float) -> int:
    """Tahmin kuruşuna kadar kesin değildir; tam liraya yuvarlanır."""
    return round(kurus / 100) * 100


@router.get("/forecast")
def get_forecast(group_id: uuid.UUID, user: CurrentUser, db: DbSession) -> WeekForecast:
    require_membership(db, group_id, user.id)
    model = weekly_model()
    w = model.window
    now = today()
    week_start = now - timedelta(days=now.weekday())  # pazartesi
    week_end = week_start + timedelta(days=6)
    history_start = week_start - timedelta(weeks=w)
    members = list(member_names(db, group_id))

    # Hafta hafta değişken paylar; son eleman bu hafta
    variable = {uid: [0] * (w + 1) for uid in members}
    recurring_added = dict.fromkeys(members, 0)
    rows = db.execute(
        select(
            ExpenseShare.user_id,
            Expense.spent_on,
            ExpenseShare.share_kurus,
            Expense.recurring_id.is_not(None),
        )
        .join(Expense, Expense.id == ExpenseShare.expense_id)
        .where(
            Expense.group_id == group_id,
            Expense.spent_on >= history_start,
            Expense.spent_on <= week_end,
        )
    )
    for uid, day, share, is_recurring in rows:
        if uid not in variable:  # gruptan ayrılmış kişi
            continue
        week = (day - history_start).days // 7
        if not is_recurring:
            variable[uid][week] += share
        elif week == w:
            recurring_added[uid] += share

    # Bu hafta günü gelecek (henüz eklenmemiş) düzenli giderler
    recurring_due = dict.fromkeys(members, 0)
    for rule in db.scalars(
        select(RecurringExpense).where(
            RecurringExpense.group_id == group_id,
            RecurringExpense.next_on >= week_start,
            RecurringExpense.next_on <= week_end,
        )
    ):
        weights = dict(
            db.execute(
                select(RecurringParticipant.user_id, RecurringParticipant.weight).where(
                    RecurringParticipant.recurring_id == rule.id
                )
            ).all()
        )
        for uid, share in shares_of(rule.split_type, rule.amount_kurus, weights).items():
            if uid in recurring_due:
                recurring_due[uid] += share

    first_spent = dict(
        db.execute(
            select(ExpenseShare.user_id, func.min(Expense.spent_on))
            .join(Expense, Expense.id == ExpenseShare.expense_id)
            .where(
                Expense.group_id == group_id,
                Expense.recurring_id.is_(None),
                ExpenseShare.share_kurus > 0,
            )
            .group_by(ExpenseShare.user_id)
        ).all()
    )

    def person(uid: uuid.UUID) -> MyWeekForecast:
        history, this_week = variable[uid][:w], variable[uid][w]
        recurring = recurring_added[uid] + recurring_due[uid]
        spent = this_week + recurring_added[uid]
        first = first_spent.get(uid)
        # Model, ilk harcaması pencerenin ilk haftasında ya da daha önce olan kişilerle eğitildi
        wait = w if first is None else min(max((first - history_start).days // 7, 0), w)
        if wait:
            return MyWeekForecast(
                available=False,
                weeks_until_available=wait,
                predicted_kurus=None,
                spent_so_far_kurus=spent,
                recurring_kurus=recurring,
                usual_kurus=None,
            )
        return MyWeekForecast(
            available=True,
            weeks_until_available=0,
            predicted_kurus=max(_lira(model.predict(history)), this_week) + recurring,
            spent_so_far_kurus=spent,
            recurring_kurus=recurring,
            usual_kurus=_lira(sum(history) / w),
        )

    people = {uid: person(uid) for uid in members}
    return WeekForecast(
        week_start=week_start,
        week_end=week_end,
        history_weeks=w,
        me=people[user.id],
        group=GroupWeekForecast(
            predicted_kurus=sum(
                p.predicted_kurus
                if p.predicted_kurus is not None
                else p.spent_so_far_kurus + recurring_due[uid]
                for uid, p in people.items()
            ),
            spent_so_far_kurus=sum(p.spent_so_far_kurus for p in people.values()),
            members_without_forecast=sum(not p.available for p in people.values()),
        ),
    )
