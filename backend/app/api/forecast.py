"""Harcama tahmini: bu hafta ve önümüzdeki aylar, her kişinin kendi geçmişinden regresyonla.

Tahmin = değişken harcamanın tahmini + bu haftaki düzenli giderler.
- Değişken harcama, elle eklenen harcamalardaki paydır. Model (app/forecast) kişinin son 8
  tamamlanmış haftasından bu haftayı tahmin eder. Hafta içinde tahmin aşıldıysa şimdiye
  kadar harcanan kullanılır: hafta, harcanmış olandan az bitemez.
- Düzenli giderlerin (kira, internet) tutarı ve günü bellidir; tahmin edilmez, bu haftaya
  düşen paylar olduğu gibi eklenir.
- Kişinin gruptaki ilk harcaması 8 haftadan yeniyse tahmin verilmez: model en az 8 haftalık
  geçmişle eğitildi.

Aylık tahmin (`/forecast/months`) aynı ayrımı yapar: değişken harcama son 12 tamamlanmış aydan
Linear Regression ile (app/forecast/longterm.py), düzenli giderler ise günleri sayılarak hesaplanır.

Herkes yalnızca kendi tahminini ve grubun toplamını görür. Tahmin saklanmaz, her istekte
hesaplanır.
"""

import uuid
from datetime import date, timedelta

from fastapi import APIRouter
from sqlalchemy import func, select

from app.api.deps import CurrentUser
from app.core.clock import add_months, today
from app.core.db import DbSession
from app.forecast.longterm import WINDOW, predict_months
from app.forecast.model import weekly_model
from app.models import Expense, ExpenseShare, RecurringExpense, RecurringParticipant
from app.schemas.forecast import (
    GroupWeekForecast,
    LongForecast,
    MonthAmount,
    MonthsForecast,
    MyWeekForecast,
    WeekForecast,
)
from app.services.membership import member_names, require_membership
from app.services.recurring import on_day, shares_of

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


def _months_between(start: date, day: date) -> int:
    return (day.year - start.year) * 12 + day.month - start.month


@router.get("/forecast/months")
def get_months_forecast(group_id: uuid.UUID, user: CurrentUser, db: DbSession) -> MonthsForecast:
    """Gelecek aydan başlayarak 12 ay; geçmiş 24 ayı dolduruyorsa ondan sonraki 12 ay da."""
    require_membership(db, group_id, user.id)
    members = list(member_names(db, group_id))
    this_month = today().replace(day=1)
    start = add_months(this_month, -2 * WINDOW)
    future = [add_months(this_month, i) for i in range(1, 2 * WINDOW + 1)]

    # Son 24 tamamlanmış ay, eskiden yeniye; içinde bulunulan ay yarım olduğu için sayılmaz
    variable = {uid: [0] * (2 * WINDOW) for uid in members}
    last_year = dict.fromkeys(members, 0)  # düzenli giderler dahil
    first_month: dict[uuid.UUID, int] = {}
    for uid, day, share, is_recurring in db.execute(
        select(
            ExpenseShare.user_id,
            Expense.spent_on,
            ExpenseShare.share_kurus,
            Expense.recurring_id.is_not(None),
        )
        .join(Expense, Expense.id == ExpenseShare.expense_id)
        .where(Expense.group_id == group_id, Expense.spent_on < this_month)
    ):
        if uid not in variable:  # gruptan ayrılmış kişi
            continue
        i = _months_between(start, day)
        if i >= WINDOW:
            last_year[uid] += share
        if is_recurring or share == 0:
            continue
        first_month[uid] = min(first_month.get(uid, i), i)
        if i >= 0:
            variable[uid][i] += share

    recurring = {uid: [0] * len(future) for uid in members}
    for rule in db.scalars(select(RecurringExpense).where(RecurringExpense.group_id == group_id)):
        weights = dict(
            db.execute(
                select(RecurringParticipant.user_id, RecurringParticipant.weight).where(
                    RecurringParticipant.recurring_id == rule.id
                )
            ).all()
        )
        shares = shares_of(rule.split_type, rule.amount_kurus, weights)
        for i, month in enumerate(future):
            if on_day(month, rule.day_of_month) < rule.next_on:
                continue
            for uid, share in shares.items():
                if uid in recurring:
                    recurring[uid][i] += share

    # Geçmişi yetmeyen kişinin yalnızca düzenli giderleri bilinir
    ready = [uid for uid in members if first_month.get(uid, 2 * WINDOW) <= WINDOW]
    two_years = [uid for uid in ready if first_month[uid] <= 0]
    # Geçmiş geçen ayla biter: ilk tahmin bu aydır, gösterilenler gelecek aydan başlar
    predicted = {uid: predict_months(variable[uid][WINDOW:], len(future) + 1)[1:] for uid in ready}

    def view(uids: list[uuid.UUID]) -> LongForecast:
        """Bir kişinin ya da bütün grubun tahmini."""
        known = [uid for uid in uids if uid in predicted]
        if not known:
            wait = min(first_month.get(uid, 2 * WINDOW) for uid in uids) - WINDOW
            return LongForecast(
                available=False,
                months_until_available=wait,
                months=[],
                next_12_kurus=None,
                following_12_kurus=None,
                last_12_kurus=sum(last_year[uid] for uid in uids),
                backtest_error_percent=None,
            )
        amounts = [
            _lira(sum(predicted[u][i] for u in known) + sum(recurring[u][i] for u in uids))
            for i in range(len(future))
        ]
        long_history = all(uid in two_years for uid in known)
        # Aynı yöntem geçen yıl kullanılsaydı: önceki 12 aydan son 12 ay (yalnızca değişken kısım)
        error = None
        if long_history:
            actual = sum(sum(variable[u][WINDOW:]) for u in known)
            guess = sum(sum(predict_months(variable[u][:WINDOW], WINDOW)) for u in known)
            error = round(abs(guess - actual) / actual * 100) if actual else None
        return LongForecast(
            available=True,
            months_until_available=0,
            months=[
                MonthAmount(month=f"{m:%Y-%m}", kurus=a)
                for m, a in zip(future[:WINDOW], amounts[:WINDOW], strict=True)
            ],
            next_12_kurus=sum(amounts[:WINDOW]),
            following_12_kurus=sum(amounts[WINDOW:]) if long_history else None,
            last_12_kurus=sum(last_year[uid] for uid in uids),
            backtest_error_percent=error,
        )

    return MonthsForecast(
        history_months=WINDOW,
        me=view([user.id]),
        group=view(members),
        members_without_forecast=len(members) - len(ready),
    )
