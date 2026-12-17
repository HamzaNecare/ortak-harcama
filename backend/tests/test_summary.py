import uuid
from datetime import date

import pytest

from app.api import summary as summary_api
from app.core.clock import add_months, today
from app.models import Expense


def _add(t, who="ayse", amount=9000, people=("ayse", "can", "ece"), **extra):
    api, ids = t["api"], t["id"]
    r = api.client.post(
        f"/groups/{t['group']['id']}/expenses",
        headers=api.auth(t[who]),
        json={
            "title": "X",
            "payer_id": ids[who],
            "split_type": "EQUAL",
            "amount_kurus": amount,
            "participants": [{"user_id": ids[p]} for p in people],
            **extra,
        },
    )
    assert r.status_code == 201, r.text
    return r.json()


def _summary(t, who="ayse", **params):
    api = t["api"]
    return api.client.get(
        f"/groups/{t['group']['id']}/summary", headers=api.auth(t[who]), params=params
    )


def _move(db, expense: dict, day: date):
    db.get(Expense, uuid.UUID(expense["id"])).spent_on = day
    db.commit()


@pytest.mark.parametrize(
    ("start", "n", "expected"),
    [
        (date(2026, 12, 14), 0, date(2026, 12, 1)),
        (date(2026, 12, 31), 1, date(2027, 1, 1)),
        (date(2026, 1, 31), -1, date(2025, 12, 1)),
        (date(2026, 12, 14), -11, date(2026, 1, 1)),
    ],
)
def test_add_months(start, n, expected):
    assert add_months(start, n) == expected


def test_category_is_saved_and_defaults_to_other(trio):
    e = _add(trio, category="GROCERIES")
    assert e["category"] == "GROCERIES"
    assert e["spent_on"] == today().isoformat()
    assert _add(trio)["category"] == "OTHER"

    api = trio["api"]
    url = f"/groups/{trio['group']['id']}/expenses"
    listed = api.client.get(url, headers=api.auth(trio["can"])).json()
    assert {x["category"] for x in listed} == {"GROCERIES", "OTHER"}


def test_unknown_category_rejected(trio):
    api, ids = trio["api"], trio["id"]
    r = api.client.post(
        f"/groups/{trio['group']['id']}/expenses",
        headers=api.auth(trio["ayse"]),
        json={
            "title": "X",
            "payer_id": ids["ayse"],
            "split_type": "EQUAL",
            "amount_kurus": 100,
            "participants": [{"user_id": ids["ayse"]}],
            "category": "KUMAR",
        },
    )
    assert r.status_code == 422


def test_empty_group_has_six_zero_months(trio):
    s = _summary(trio).json()
    assert (s["total_kurus"], s["my_share_kurus"], s["expense_count"]) == (0, 0, 0)
    assert s["by_category"] == []
    assert len(s["by_month"]) == 6
    assert s["by_month"][-1]["month"] == s["month"] == today().strftime("%Y-%m")


def test_totals_by_category_and_my_share(trio):
    _add(trio, amount=9000, category="GROCERIES")
    _add(trio, amount=3000, category="GROCERIES")
    _add(trio, amount=30000, category="HOUSING")
    # Ayşe'nin payı olmayan harcama da grubun toplamında sayılır
    _add(trio, who="can", amount=5000, people=("can",), category="LEISURE")

    s = _summary(trio).json()
    assert s["total_kurus"] == 47000
    assert s["my_share_kurus"] == 3000 + 1000 + 10000
    assert s["expense_count"] == 4
    assert [(c["category"], c["total_kurus"], c["my_share_kurus"]) for c in s["by_category"]] == [
        ("HOUSING", 30000, 10000),
        ("GROCERIES", 12000, 4000),
        ("LEISURE", 5000, 0),
    ]
    assert s["by_month"][-1]["total_kurus"] == 47000

    # Aynı ay, başka üye: toplam aynı, pay farklı
    can = _summary(trio, "can").json()
    assert can["total_kurus"] == 47000
    assert can["my_share_kurus"] == 14000 + 5000


def test_months_are_separate_and_selectable(trio, db, monkeypatch):
    monkeypatch.setattr(summary_api, "today", lambda: date(2027, 1, 10))
    _move(db, _add(trio, amount=1000), date(2027, 1, 1))
    _move(db, _add(trio, amount=2000, category="BILLS"), date(2026, 12, 31))
    _move(db, _add(trio, amount=4000), date(2026, 12, 1))
    _move(db, _add(trio, amount=8000), date(2026, 3, 15))
    _move(db, _add(trio, amount=99900), date(2026, 1, 31))  # 12 aylık pencerenin dışı

    s = _summary(trio).json()
    assert (s["month"], s["total_kurus"]) == ("2027-01", 1000)
    totals = {m["month"]: m["total_kurus"] for m in s["by_month"]}
    assert list(totals) == sorted(totals)
    # İlk harcamadan (Mart) önceki boş Şubat atılır, aradaki boş aylar 0 olarak kalır
    assert list(totals)[0] == "2026-03" and len(totals) == 11
    assert totals["2026-12"] == 6000 and totals["2026-11"] == 0 and totals["2026-03"] == 8000

    december = _summary(trio, month="2026-12").json()
    assert december["total_kurus"] == 6000
    assert [c["category"] for c in december["by_category"]] == ["OTHER", "BILLS"]
    assert december["by_month"] == s["by_month"]  # ay seçmek gidişi değiştirmez


def test_deleted_expense_leaves_summary(trio):
    api = trio["api"]
    e = _add(trio)
    api.client.delete(
        f"/groups/{trio['group']['id']}/expenses/{e['id']}", headers=api.auth(trio["ayse"])
    )
    assert _summary(trio).json()["total_kurus"] == 0


@pytest.mark.parametrize("month", ["2026-13", "2026-1", "bugün", "0001-01"])
def test_invalid_month_rejected(trio, month):
    assert _summary(trio, month=month).status_code == 422


def test_outsider_gets_404(trio):
    api = trio["api"]
    stranger = api.register(name="Yabancı")
    r = api.client.get(f"/groups/{trio['group']['id']}/summary", headers=api.auth(stranger))
    assert r.status_code == 404
