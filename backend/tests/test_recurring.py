import uuid
from datetime import date

import pytest
from sqlalchemy import select
from sqlalchemy.exc import IntegrityError

from app.api import recurring as recurring_api
from app.models import Expense, ExpenseShare, RecurringExpense
from app.services import recurring as service
from app.services.recurring import first_due, on_day


def _create(t, who="ayse", **changes):
    api, ids = t["api"], t["id"]
    body = {
        "title": "Kira",
        "payer_id": ids["ayse"],
        "category": "HOUSING",
        "split_type": "EQUAL",
        "amount_kurus": 1_000_000,
        "participants": [{"user_id": ids[p]} for p in ("ayse", "can", "ece")],
        "day_of_month": 1,
        **changes,
    }
    return api.client.post(
        f"/groups/{t['group']['id']}/recurring", headers=api.auth(t[who]), json=body
    )


def _get(t, path, who="ayse"):
    api = t["api"]
    r = api.client.get(f"/groups/{t['group']['id']}/{path}", headers=api.auth(t[who]))
    assert r.status_code == 200, r.text
    return r.json()


def _run(t, db, day: date) -> int:
    """Günü gelenleri işler; bu GRUBA eklenen harcama sayısını döndürür (geliştirme
    veritabanında başka gruplar olabilir)."""
    before = len(_get(t, "expenses"))
    service.run_due(db, day)
    return len(_get(t, "expenses")) - before


@pytest.fixture
def on(monkeypatch):
    """Uç noktanın gördüğü "bugün"ü sabitler."""

    def set_today(day: date):
        monkeypatch.setattr(recurring_api, "today", lambda: day)
        return day

    return set_today


@pytest.mark.parametrize(
    ("month", "day", "expected"),
    [
        (date(2026, 12, 14), 1, date(2026, 12, 1)),
        (date(2027, 2, 1), 31, date(2027, 2, 28)),
        (date(2028, 2, 1), 30, date(2028, 2, 29)),
        (date(2027, 4, 1), 31, date(2027, 4, 30)),
    ],
)
def test_on_day_uses_last_day_of_short_months(month, day, expected):
    assert on_day(month, day) == expected


@pytest.mark.parametrize(
    ("day", "today", "expected"),
    [
        (14, date(2026, 12, 14), date(2026, 12, 14)),  # bugün
        (20, date(2026, 12, 14), date(2026, 12, 20)),  # bu ay
        (1, date(2026, 12, 14), date(2027, 1, 1)),  # geçti → gelecek ay, yıl değişir
        (31, date(2027, 2, 28), date(2027, 2, 28)),  # kısa ayın son günü bugün
        (31, date(2027, 1, 31), date(2027, 1, 31)),
    ],
)
def test_first_due(day, today, expected):
    assert first_due(day, today) == expected


def test_due_today_adds_first_expense_immediately(trio, on):
    on(date(2027, 1, 1))
    r = _create(trio)
    assert r.status_code == 201, r.text
    rule = r.json()
    assert rule["next_on"] == "2027-02-01"
    assert rule["my_share_kurus"] == sum(
        s["share_kurus"] for s in _detail_of_only_expense(trio)["shares"] if s["name"] == "Ayşe"
    )

    (e,) = _get(trio, "expenses")
    assert (e["title"], e["category"], e["total_kurus"]) == ("Kira", "HOUSING", 1_000_000)
    assert e["spent_on"] == "2027-01-01"
    assert e["recurring"] is True


def _detail_of_only_expense(t):
    (e,) = _get(t, "expenses")
    d = _get(t, f"expenses/{e['id']}")
    assert sum(s["share_kurus"] for s in d["shares"]) == d["total_kurus"]
    return d


def test_future_day_waits(trio, on, db):
    on(date(2026, 12, 14))
    assert _create(trio).json()["next_on"] == "2027-01-01"
    assert _get(trio, "expenses") == []

    assert _run(trio, db, date(2026, 12, 31)) == 0
    assert _run(trio, db, date(2027, 1, 1)) == 1
    assert _run(trio, db, date(2027, 1, 1)) == 0  # aynı gün yeniden çalışınca ikinci kayıt yok
    assert _run(trio, db, date(2027, 1, 31)) == 0
    assert len(_get(trio, "expenses")) == 1


def test_catches_up_missed_months_on_their_own_dates(trio, on, db):
    on(date(2026, 12, 14))
    _create(trio, day_of_month=31)
    assert _run(trio, db, date(2027, 4, 10)) == 4  # sunucu aylarca kapalı kalmış
    assert [e["spent_on"] for e in _get(trio, "expenses")] == [
        "2027-03-31", "2027-02-28", "2027-01-31", "2026-12-31",
    ]  # fmt: skip
    assert _get(trio, "recurring")[0]["next_on"] == "2027-04-30"


def test_generated_expense_counts_in_balances(trio, on, db):
    on(date(2026, 12, 14))
    _create(trio, split_type="RATIO", amount_kurus=100_00, participants=[
        {"user_id": trio["id"]["ayse"], "weight": 1},
        {"user_id": trio["id"]["can"], "weight": 3},
    ])  # fmt: skip
    _run(trio, db, date(2027, 1, 1))
    assert _get(trio, "balances", "can")["my_net_kurus"] == -75_00
    assert _get(trio, "balances", "ayse")["my_net_kurus"] == 75_00


def test_deleted_generated_expense_does_not_come_back(trio, on, db):
    on(date(2027, 1, 1))
    _create(trio)
    api = trio["api"]
    (e,) = _get(trio, "expenses")
    api.client.delete(
        f"/groups/{trio['group']['id']}/expenses/{e['id']}", headers=api.auth(trio["ayse"])
    )
    assert _run(trio, db, date(2027, 1, 15)) == 0
    assert _get(trio, "expenses") == []


def test_database_rejects_same_rule_and_day_twice(trio, on, db):
    on(date(2027, 1, 1))
    _create(trio)
    e = db.scalar(select(Expense).where(Expense.group_id == uuid.UUID(trio["group"]["id"])))
    with pytest.raises(IntegrityError), db.begin_nested():
        db.add(Expense(
            group_id=e.group_id, payer_id=e.payer_id, created_by=e.created_by, title="Kira",
            total_kurus=1, split_type=e.split_type, spent_on=e.spent_on,
            recurring_id=e.recurring_id,
        ))  # fmt: skip
        db.flush()


def test_one_broken_rule_does_not_stop_others(trio, on, db, monkeypatch):
    on(date(2026, 12, 14))
    _create(trio, title="Bozuk")
    _create(trio, title="İnternet")
    real = service.add_due_expenses

    def flaky(db, rule, today):
        if rule.title == "Bozuk":
            raise RuntimeError("beklenmeyen")
        return real(db, rule, today)

    monkeypatch.setattr(service, "add_due_expenses", flaky)
    assert _run(trio, db, date(2027, 1, 1)) == 1
    assert [e["title"] for e in _get(trio, "expenses")] == ["İnternet"]

    monkeypatch.undo()  # hata düzelince kaçan kayıt sonraki turda eklenir
    assert _run(trio, db, date(2027, 1, 2)) == 1


def test_stop_keeps_past_expenses(trio, on, db):
    on(date(2027, 1, 1))
    rule = _create(trio).json()
    api = trio["api"]
    url = f"/groups/{trio['group']['id']}/recurring/{rule['id']}"
    assert api.client.delete(url, headers=api.auth(trio["ayse"])).status_code == 204
    assert _get(trio, "recurring") == []
    assert len(_get(trio, "expenses")) == 1
    assert _run(trio, db, date(2027, 2, 1)) == 0
    assert api.client.delete(url, headers=api.auth(trio["ayse"])).status_code == 404


def test_only_creator_or_owner_can_stop(trio):
    api = trio["api"]

    def stop(rule, who):
        url = f"/groups/{trio['group']['id']}/recurring/{rule['id']}"
        return api.client.delete(url, headers=api.auth(trio[who])).status_code

    by_can = _create(trio, who="can").json()
    assert stop(by_can, "ece") == 403
    assert stop(by_can, "can") == 204
    assert stop(_create(trio, who="can").json(), "ayse") == 204  # kurucu


@pytest.mark.parametrize(
    "changes",
    [
        {"day_of_month": 0},
        {"day_of_month": 32},
        {"amount_kurus": 0},
        {"split_type": "ITEMIZED"},
        {"participants": []},
        {"title": "  "},
    ],
)
def test_invalid_input_rejected(trio, changes):
    assert _create(trio, **changes).status_code == 422


def test_people_must_be_members(trio):
    stranger = trio["api"].register(name="Yabancı")["user"]["id"]
    assert _create(trio, payer_id=stranger).status_code == 422
    assert _create(trio, participants=[{"user_id": stranger}]).status_code == 422
    twice = [{"user_id": trio["id"]["can"]}] * 2
    assert _create(trio, participants=twice).status_code == 422


def test_rule_count_is_limited(trio, monkeypatch):
    monkeypatch.setattr(recurring_api, "MAX_PER_GROUP", 2)
    assert [_create(trio).status_code for _ in range(3)] == [201, 201, 409]


def test_outsider_and_other_group_get_404(trio, db):
    api = trio["api"]
    rule = _create(trio).json()
    stranger = api.register(name="Yabancı")
    own = api.client.post("/groups", json={"name": "Baska"}, headers=api.auth(stranger)).json()
    base = f"/groups/{trio['group']['id']}/recurring"
    h = api.auth(stranger)
    assert api.client.get(base, headers=h).status_code == 404
    assert api.client.delete(f"{base}/{rule['id']}", headers=h).status_code == 404
    # Kendi grubunun adresinden başka grubun kuralına ulaşamaz (IDOR)
    r = api.client.delete(f"/groups/{own['id']}/recurring/{rule['id']}", headers=h)
    assert r.status_code == 404
    assert db.get(RecurringExpense, uuid.UUID(rule["id"])) is not None


def test_shares_written_for_each_generated_expense(trio, on, db):
    on(date(2026, 12, 14))
    _create(trio, amount_kurus=100)  # 100 kuruş / 3 kişi: artan 1 kuruş kaybolmaz
    _run(trio, db, date(2027, 3, 1))
    expenses = _get(trio, "expenses")
    assert len(expenses) == 3
    for e in expenses:
        shares = db.scalars(
            select(ExpenseShare.share_kurus).where(ExpenseShare.expense_id == uuid.UUID(e["id"]))
        ).all()
        assert sorted(shares) == [33, 33, 34]
