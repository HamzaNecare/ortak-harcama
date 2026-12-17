"""Düzenli harcamaları günü gelince harcamaya çevirir.

Ayrı bir zamanlayıcı hizmeti yoktur; sunucu süreci açılışta ve sonra belirli aralıklarla
`run_due` çağırır (app/main.py). Sunucu günlerce kapalı kalsa da açılınca kaçırılan her ay
kendi tarihiyle eklenir.

Mükerrer kayıt olmaması iki katmanlıdır:
- Kural satırı FOR UPDATE SKIP LOCKED ile kilitlenir: aynı anda çalışan iki süreçten yalnızca
  biri işler, diğeri beklemeden geçer. Harcama ve `next_on` aynı işlemde (transaction) yazılır.
- expenses UNIQUE(recurring_id, spent_on): kodda hata olsa bile aynı ay iki kez yazılamaz.
"""

import calendar
import logging
import uuid
from datetime import date

from sqlalchemy import select
from sqlalchemy.orm import Session

from app.core.clock import add_months
from app.models import Expense, ExpenseShare, RecurringExpense, RecurringParticipant
from app.models.enums import SplitType
from app.services.split import split_equal, split_ratio

log = logging.getLogger(__name__)


def on_day(month: date, day: int) -> date:
    """`month` ayının `day`. günü; ay o kadar uzun değilse son günü."""
    last = calendar.monthrange(month.year, month.month)[1]
    return month.replace(day=min(day, last))


def first_due(day: int, today: date) -> date:
    """Bugün ya da bugünden sonraki ilk `day`. gün."""
    this_month = on_day(today, day)
    return this_month if this_month >= today else on_day(add_months(today, 1), day)


def shares_of(
    split_type: SplitType, amount: int, weights: dict[uuid.UUID, int]
) -> dict[uuid.UUID, int]:
    if split_type is SplitType.RATIO:
        return split_ratio(amount, weights)
    return split_equal(amount, list(weights))


def add_due_expenses(db: Session, rule: RecurringExpense, today: date) -> int:
    """Kuralın `today` dahil günü gelmiş harcamalarını ekler; commit çağırana aittir."""
    weights = dict(
        db.execute(
            select(RecurringParticipant.user_id, RecurringParticipant.weight).where(
                RecurringParticipant.recurring_id == rule.id
            )
        ).all()
    )
    added = 0
    while rule.next_on <= today:
        expense = Expense(
            group_id=rule.group_id,
            payer_id=rule.payer_id,
            created_by=rule.created_by,
            title=rule.title,
            category=rule.category,
            total_kurus=rule.amount_kurus,
            split_type=rule.split_type,
            spent_on=rule.next_on,
            recurring_id=rule.id,
        )
        db.add(expense)
        db.flush()
        db.add_all(
            ExpenseShare(expense_id=expense.id, user_id=uid, share_kurus=amount)
            for uid, amount in shares_of(rule.split_type, rule.amount_kurus, weights).items()
        )
        rule.next_on = on_day(add_months(rule.next_on, 1), rule.day_of_month)
        added += 1
    db.flush()
    return added


def run_due(db: Session, today: date) -> int:
    """Günü gelmiş tüm kuralları işler; eklenen harcama sayısını döndürür."""
    due = RecurringExpense.next_on <= today
    ids = db.scalars(select(RecurringExpense.id).where(due)).all()
    db.rollback()  # okuma işlemini kapat; her kural kendi işleminde yazılır
    added = 0
    for rule_id in ids:
        try:
            rule = db.scalar(
                select(RecurringExpense)
                .where(RecurringExpense.id == rule_id, due)
                .with_for_update(skip_locked=True)
                .execution_options(populate_existing=True)
            )
            if rule is not None:  # None: silindi ya da başka bir süreç işledi/işliyor
                added += add_due_expenses(db, rule, today)
            db.commit()
        except Exception:  # bir kuralın hatası diğerlerini durdurmasın
            db.rollback()
            log.exception("Düzenli harcama eklenemedi: %s", rule_id)
    if added:
        log.info("%d düzenli harcama eklendi", added)
    return added
