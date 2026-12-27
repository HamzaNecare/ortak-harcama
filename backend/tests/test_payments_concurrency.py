"""Eşzamanlılık: mükerrer ödeme HİÇ oluşmamalı (öneri formu, başarı ölçütü 3).

Bu testler geri alınan test işlemini (conftest `db`) KULLANMAZ: her iş parçacığı kendi
bağlantısıyla gerçek PostgreSQL'e yazar; kilitler ve benzersizlik kısıtları ancak
böyle sınanabilir. Oluşturulan veriler test sonunda silinir.
"""

import threading
import uuid
from collections.abc import Callable
from datetime import date

import pytest
from sqlalchemy import delete, func, select
from sqlalchemy.orm import Session, sessionmaker

from app.api.expenses import update_expense
from app.models import (
    Expense,
    ExpenseItem,
    ExpenseShare,
    Group,
    GroupMember,
    Payment,
    PaymentEvent,
    RecurringExpense,
    RecurringParticipant,
    User,
)
from app.models.enums import ExpenseCategory, MemberRole, PaymentStatus, SplitType
from app.payments.provider import SimulatedBank
from app.schemas.expense import ExpenseCreate
from app.services.payments import PaymentError, create_payment, process_event
from app.services.recurring import run_due

THREADS = 20
bank = SimulatedBank("test-gizli-anahtar")


@pytest.fixture
def world(db_engine):
    """Ayşe 300 TL ödedi; Can ve Ece Ayşe'ye 100'er TL borçlu. Commit'li, testten sonra silinir."""
    make = sessionmaker(bind=db_engine, expire_on_commit=False)
    ids = {n: uuid.uuid4() for n in ("ayse", "can", "ece")}
    gid = uuid.uuid4()
    with make() as s:
        for name, uid in ids.items():
            s.add(User(id=uid, name=name, email=f"{uid.hex[:12]}@ornek.com", password_hash="x"))
        s.flush()
        s.add(Group(id=gid, name="Eşzamanlılık", invite_code=uuid.uuid4().hex[:12].upper(),
                    created_by=ids["ayse"]))
        s.flush()
        for name, uid in ids.items():
            role = MemberRole.OWNER if name == "ayse" else MemberRole.MEMBER
            s.add(GroupMember(group_id=gid, user_id=uid, role=role))
        e = Expense(group_id=gid, payer_id=ids["ayse"], created_by=ids["ayse"], title="Market",
                    total_kurus=30000, split_type=SplitType.EQUAL)
        s.add(e)
        s.flush()
        s.add_all(ExpenseShare(expense_id=e.id, user_id=uid, share_kurus=10000)
                  for uid in ids.values())
        s.commit()

    yield make, gid, ids

    with make() as s:
        pids = select(Payment.id).where(Payment.group_id == gid)
        s.execute(delete(PaymentEvent).where(PaymentEvent.payment_id.in_(pids)))
        s.execute(delete(Payment).where(Payment.group_id == gid))
        s.execute(delete(Expense).where(Expense.group_id == gid))
        s.execute(delete(Group).where(Group.id == gid))
        s.execute(delete(User).where(User.id.in_(list(ids.values()))))
        s.commit()


def _race(make: sessionmaker, fn: Callable[[Session], object]) -> list:
    """`fn`'i THREADS iş parçacığında, her biri kendi oturumuyla AYNI ANDA çalıştırır."""
    barrier = threading.Barrier(THREADS)
    results: list = [None] * THREADS

    def run(i: int) -> None:
        with make() as s:
            barrier.wait()
            try:
                results[i] = fn(s)
            except PaymentError as e:
                s.rollback()
                results[i] = e

    threads = [threading.Thread(target=run, args=(i,)) for i in range(THREADS)]
    for t in threads:
        t.start()
    for t in threads:
        t.join(timeout=60)
    return results


def _payments(make, gid) -> list[Payment]:
    with make() as s:
        return list(s.scalars(select(Payment).where(Payment.group_id == gid)))


def test_same_key_from_many_threads_creates_one_payment(world):
    """Çift dokunma / ağ kesintisi sonrası aynı anahtarla eşzamanlı tekrarlar."""
    make, gid, ids = world
    key = uuid.uuid4().hex
    results = _race(make, lambda s: create_payment(
        s, bank, group_id=gid, payer=ids["can"], receiver=ids["ayse"], amount_kurus=None, key=key,
    ))
    payments = _payments(make, gid)
    assert len(payments) == 1
    assert {r[0].id for r in results} == {payments[0].id}  # hepsi aynı ödemeyi gördü
    assert sum(1 for r in results if r[1]) == 1  # yalnızca biri "yeni" oluşturdu


def test_different_keys_from_many_threads_create_one_pending(world):
    """Kullanıcı farklı cihazlardan/sekmelerden aynı borcu ödemeye çalışıyor."""
    make, gid, ids = world
    results = _race(make, lambda s: create_payment(
        s, bank, group_id=gid, payer=ids["can"], receiver=ids["ayse"], amount_kurus=None,
        key=uuid.uuid4().hex,
    ))
    payments = _payments(make, gid)
    assert len(payments) == 1
    assert payments[0].status is PaymentStatus.PENDING
    errors = [r for r in results if isinstance(r, PaymentError)]
    assert len(errors) == THREADS - 1
    assert {e.status_code for e in errors} == {409}


def test_duplicate_callbacks_processed_once(world):
    """Sağlayıcı aynı bildirimi defalarca ve aynı anda gönderiyor."""
    make, gid, ids = world
    with make() as s:
        payment, _ = create_payment(s, bank, group_id=gid, payer=ids["can"],
                                    receiver=ids["ayse"], amount_kurus=None, key=uuid.uuid4().hex)
    body, sig = bank.decide(payment.provider_ref, approve=True)
    event = bank.parse_callback(body, sig)

    results = _race(make, lambda s: process_event(s, event).status)
    assert set(results) == {PaymentStatus.SUCCEEDED}
    with make() as s:
        n_events = s.scalar(select(func.count()).select_from(PaymentEvent)
                            .where(PaymentEvent.payment_id == payment.id))
    assert n_events == 1


def test_conflicting_callbacks_first_wins(world):
    """Aynı ödeme için eşzamanlı 'başarılı' ve 'başarısız' bildirimleri: tek nihai durum."""
    make, gid, ids = world
    with make() as s:
        payment, _ = create_payment(s, bank, group_id=gid, payer=ids["can"],
                                    receiver=ids["ayse"], amount_kurus=None, key=uuid.uuid4().hex)
    events = [bank.parse_callback(*bank.decide(payment.provider_ref, approve=i % 2 == 0))
              for i in range(THREADS)]
    counter = iter(range(THREADS))
    lock = threading.Lock()

    def deliver(s):
        with lock:
            i = next(counter)
        return process_event(s, events[i]).status

    results = _race(make, deliver)
    assert len(set(results)) == 1  # herkes aynı nihai durumu gördü
    final = _payments(make, gid)[0]
    assert final.status in {PaymentStatus.SUCCEEDED, PaymentStatus.FAILED}
    assert results[0] == final.status


def test_due_recurring_expense_added_once(world):
    """Birden çok sunucu süreci günü gelmiş aynı düzenli harcamayı aynı anda işliyor.

    Tarihler bilerek geçmişte: geliştirme veritabanındaki gerçek kurallara dokunulmaz.
    """
    make, gid, ids = world
    with make() as s:
        rule = RecurringExpense(
            group_id=gid, payer_id=ids["ayse"], created_by=ids["ayse"], title="Kira",
            category=ExpenseCategory.HOUSING, amount_kurus=30000, split_type=SplitType.EQUAL,
            day_of_month=1, next_on=date(2020, 1, 1),
        )
        s.add(rule)
        s.flush()
        s.add_all(RecurringParticipant(recurring_id=rule.id, user_id=uid) for uid in ids.values())
        s.commit()

    _race(make, lambda s: run_due(s, date(2020, 2, 15)))
    with make() as s:
        days = s.scalars(select(Expense.spent_on).where(Expense.recurring_id == rule.id)).all()
        assert sorted(days) == [date(2020, 1, 1), date(2020, 2, 1)]
        assert s.get(RecurringExpense, rule.id).next_on == date(2020, 3, 1)


def test_concurrent_edits_do_not_mix(world):
    """Aynı harcamayı aynı anda düzenleyenlerin kalemleri ve payları birbirine karışmaz.

    Başlık ve toplam bilerek aynı: harcama satırı değişmeyince UPDATE'in örtük kilidi oluşmaz.
    """
    make, gid, ids = world
    with make() as s:
        expense_id = s.scalar(select(Expense.id).where(Expense.group_id == gid))
    counter = iter(range(1, THREADS + 1))
    lock = threading.Lock()

    def edit(s):
        with lock:
            n = next(counter)
        person = ids["can"] if n % 2 else ids["ece"]
        body = ExpenseCreate(
            title="Market", payer_id=ids["ayse"], split_type=SplitType.ITEMIZED,
            items=[{"name": f"Kalem {n}", "line_total_kurus": 30000,
                    "assignees": [{"user_id": person}]}],
        )
        return update_expense(gid, expense_id, body, s.get(User, ids["ayse"]), s)

    results = _race(make, edit)
    assert all(r is not None for r in results)  # hiçbiri hata vermedi
    with make() as s:
        items = s.scalars(select(ExpenseItem).where(ExpenseItem.expense_id == expense_id)).all()
        shares = s.scalars(select(ExpenseShare).where(ExpenseShare.expense_id == expense_id)).all()
        assert len(items) == 1
        n = int(items[0].name.split()[1])
        winner = ids["can"] if n % 2 else ids["ece"]
        assert [(x.user_id, x.share_kurus) for x in shares] == [(winner, 30000)]
