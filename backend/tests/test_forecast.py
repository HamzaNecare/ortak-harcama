import json
import uuid
from datetime import date, timedelta

import pytest

from app.api import forecast as forecast_api
from app.api import recurring as recurring_api
from app.forecast.longterm import MODEL_FILE as MONTHS_FILE
from app.forecast.longterm import predict_months
from app.forecast.model import MODEL_FILE, features, weekly_model
from app.models import Expense

WEDNESDAY = date(2026, 12, 16)
WEEK_START = date(2026, 12, 14)  # pazartesi
HISTORY_START = WEEK_START - timedelta(weeks=8)


@pytest.fixture(autouse=True)
def _fixed_today(monkeypatch):
    monkeypatch.setattr(forecast_api, "today", lambda: WEDNESDAY)
    monkeypatch.setattr(recurring_api, "today", lambda: WEDNESDAY)


def _add(t, db, day: date, amount: int, people=("ayse", "can")):
    """`people` arasında eşit bölünen harcama; tarihi `day` olur."""
    api, ids = t["api"], t["id"]
    r = api.client.post(
        f"/groups/{t['group']['id']}/expenses",
        headers=api.auth(t["ayse"]),
        json={
            "title": "Market",
            "payer_id": ids["ayse"],
            "split_type": "EQUAL",
            "amount_kurus": amount,
            "participants": [{"user_id": ids[p]} for p in people],
        },
    )
    assert r.status_code == 201, r.text
    db.get(Expense, uuid.UUID(r.json()["id"])).spent_on = day
    db.commit()


def _week(i: int, day: int = 2) -> date:
    """Geçmiş penceresinin i. haftası (0 en eski, 8 bu hafta), haftanın `day`. günü."""
    return HISTORY_START + timedelta(weeks=i, days=day)


def _forecast(t, who="ayse"):
    api = t["api"]
    r = api.client.get(f"/groups/{t['group']['id']}/forecast", headers=api.auth(t[who]))
    assert r.status_code == 200, r.text
    return r.json()


def _lira(kurus: float) -> int:
    return round(kurus / 100) * 100


# ----------------------------------------------------------------- model


def test_model_matches_training_script():
    """Sunucudaki öznitelik hesabı, deneme betiğinin (scikit-learn) sonucunu verir."""
    data = json.loads(MODEL_FILE.read_text(encoding="utf-8"))
    model = weekly_model()
    assert model.window == 8
    assert data["examples"]
    for example in data["examples"]:
        assert model.ratio(example["history"]) == pytest.approx(example["ratio"], abs=1e-5)


def test_features_of_steady_spending():
    f = features([1000] * 8)
    assert {f[f"lag{j}"] for j in range(1, 8)} == {1.0}
    assert f["std"] == 0 and f["slope"] == 0 and f["active_share"] == 1


def test_irregular_spender_is_expected_to_spend_less_than_average():
    """Modelin öğrendiği temel kural: her hafta harcayan ortalaması kadar, ara sıra
    harcayan ortalamasından az harcar."""
    model = weekly_model()
    assert model.ratio([1000] * 8) == pytest.approx(1, abs=0.05)
    assert model.ratio([0, 0, 2000, 0, 0, 3000, 0, 3000]) < 0.8
    assert model.predict([0] * 8) == 0
    with pytest.raises(ValueError):
        model.ratio([1000] * 7)


# ----------------------------------------------------------------- uç nokta


def test_new_group_has_no_forecast(trio):
    f = _forecast(trio)
    assert f["week_start"] == "2026-12-14" and f["week_end"] == "2026-12-20"
    assert f["history_weeks"] == 8
    assert f["me"] == {
        "available": False,
        "weeks_until_available": 8,
        "predicted_kurus": None,
        "spent_so_far_kurus": 0,
        "recurring_kurus": 0,
        "usual_kurus": None,
    }
    assert f["group"] == {
        "predicted_kurus": 0,
        "spent_so_far_kurus": 0,
        "members_without_forecast": 3,
    }


def test_forecast_from_own_history(trio, db):
    amounts = [40000, 0, 60000, 20000, 0, 50000, 30000, 44000]  # haftalık toplam, iki kişiye
    for i, amount in enumerate(amounts):
        if amount:
            _add(trio, db, _week(i), amount)
    _add(trio, db, WEEK_START, 10000)  # bu hafta (pazartesi)
    _add(trio, db, HISTORY_START - timedelta(days=1), 99900)  # pencere dışında, sayılmaz

    model = weekly_model()
    history = [a // 2 for a in amounts]
    expected = _lira(model.predict(history))
    mine = _forecast(trio)["me"]
    assert mine["available"] is True
    assert mine["weeks_until_available"] == 0
    assert mine["predicted_kurus"] == expected
    assert mine["spent_so_far_kurus"] == 5000
    assert mine["usual_kurus"] == _lira(sum(history) / 8)
    assert mine["recurring_kurus"] == 0
    # Ara sıra harcadığı için ortalamasından az beklenir
    assert expected < mine["usual_kurus"]

    group = _forecast(trio, "can")["group"]
    assert group["members_without_forecast"] == 1  # Ece hiç harcamadı
    assert group["predicted_kurus"] == 2 * expected  # Ece'nin şimdiye kadarki harcaması 0
    assert group["spent_so_far_kurus"] == 10000


def test_waits_until_eight_weeks_of_history(trio, db):
    _add(trio, db, _week(3), 20000)
    _add(trio, db, WEEK_START + timedelta(days=1), 8000)
    mine = _forecast(trio)["me"]
    assert mine["available"] is False
    assert mine["weeks_until_available"] == 3
    assert mine["spent_so_far_kurus"] == 4000

    _add(trio, db, _week(0, day=6), 2000)  # ilk haftanın pazarı: artık yeterli
    assert _forecast(trio)["me"]["available"] is True


def test_already_spent_more_than_predicted(trio, db):
    for i in range(8):
        _add(trio, db, _week(i), 2000)
    _add(trio, db, WEEK_START, 90000)
    mine = _forecast(trio)["me"]
    assert mine["predicted_kurus"] == 45000  # hafta, harcanmış olandan az bitemez
    assert mine["usual_kurus"] == 1000


def test_recurring_expenses_are_added_not_predicted(trio, db):
    api, ids = trio["api"], trio["id"]
    for i in range(8):
        _add(trio, db, _week(i), 20000)

    def rule(day: int, amount: int):
        r = api.client.post(
            f"/groups/{trio['group']['id']}/recurring",
            headers=api.auth(trio["ayse"]),
            json={
                "title": "Kira",
                "payer_id": ids["ayse"],
                "category": "HOUSING",
                "split_type": "EQUAL",
                "amount_kurus": amount,
                "participants": [{"user_id": ids[p]} for p in ("ayse", "can", "ece")],
                "day_of_month": day,
            },
        )
        assert r.status_code == 201, r.text

    rule(16, 30000)  # bugün: ilk harcama hemen eklenir
    rule(19, 60000)  # cumartesi: bu hafta eklenecek
    rule(25, 90000)  # gelecek hafta: sayılmaz
    # Geçmişteki bir düzenli gider değişken harcama sayılmaz
    old = (
        db.query(Expense)
        .filter(
            Expense.group_id == uuid.UUID(trio["group"]["id"]),
            Expense.recurring_id.is_not(None),
        )
        .one()
    )
    old.spent_on = _week(2)
    db.commit()
    rule(16, 30000)

    model = weekly_model()
    mine = _forecast(trio)["me"]
    assert mine["recurring_kurus"] == 10000 + 20000
    assert mine["spent_so_far_kurus"] == 10000
    assert mine["predicted_kurus"] == _lira(model.predict([10000] * 8)) + 30000

    group = _forecast(trio)["group"]
    # Ece'nin geçmişi yok: yalnızca düzenli giderlerdeki payları toplama girer
    assert group["members_without_forecast"] == 1
    assert group["spent_so_far_kurus"] == 30000
    assert group["predicted_kurus"] == 2 * mine["predicted_kurus"] + 30000


def test_outsider_gets_404(trio):
    api = trio["api"]
    stranger = api.register(name="Yabancı")
    r = api.client.get(f"/groups/{trio['group']['id']}/forecast", headers=api.auth(stranger))
    assert r.status_code == 404


# ----------------------------------------------------------------- önümüzdeki aylar


def _months(t, who="ayse"):
    api = t["api"]
    r = api.client.get(f"/groups/{t['group']['id']}/forecast/months", headers=api.auth(t[who]))
    assert r.status_code == 200, r.text
    return r.json()


def _month(back: int) -> date:
    """`back` ay önceki ayın 10'u (bugün: Aralık 2026)."""
    n = 2026 * 12 + 11 - back
    return date(n // 12, n % 12 + 1, 10)


def test_months_model_matches_training_script():
    data = json.loads(MONTHS_FILE.read_text(encoding="utf-8"))
    for e in data["examples"]:
        assert predict_months(e["history"], 12) == pytest.approx(e["next_12"], abs=0.01)


def test_months_follow_last_years_season():
    steady = predict_months([1000] * 12, 24)
    assert max(steady) - min(steady) < 50 and 900 < min(steady) < 1100
    # Geçen yazı pahalı geçen kişinin gelecek yazı da öne çıkar, ama aynen tekrarlanmaz
    summer = predict_months([1000] * 8 + [3000] + [1000] * 3, 13)
    assert max(summer) == summer[8]
    assert summer[0] < summer[8] < 3000
    assert min(predict_months([0, 0, 0, 0, 0, 9000] + [0] * 6, 24)) == 0  # eksiye düşmez
    assert predict_months([0] * 12, 3) == [0, 0, 0]
    with pytest.raises(ValueError):
        predict_months([1000] * 11, 12)


def test_months_need_a_year_of_history(trio, db):
    empty = _months(trio)
    assert empty["me"]["available"] is False and empty["me"]["months_until_available"] == 12
    assert empty["members_without_forecast"] == 3
    _add(trio, db, _month(3), 20000)
    assert _months(trio)["me"]["months_until_available"] == 9
    _add(trio, db, WEDNESDAY, 99900)  # içinde bulunulan ay yarım: hesaba girmez
    assert _months(trio)["me"]["last_12_kurus"] == 10000
    _add(trio, db, _month(12), 20000)
    f = _months(trio)
    assert f["me"]["available"] is True
    assert f["me"]["following_12_kurus"] is None  # 24 ay yok
    assert f["me"]["backtest_error_percent"] is None


def test_two_years_of_history(trio, db):
    for back in range(24, 0, -1):
        # İlk yıl ayda 200 TL, ikinci yıl 300 TL (iki kişiye)
        _add(trio, db, _month(back), 20000 if back > 12 else 30000)
    f = _months(trio)
    me = f["me"]
    assert [m["month"] for m in me["months"]][:2] == ["2027-01", "2027-02"]
    assert len(me["months"]) == 12 and me["months"][-1]["month"] == "2027-12"
    # Geçmiş kasımda biter: ilk tahmin aralık (bu ay), gösterilen ilk ay ocaktır
    expected = [_lira(v) for v in predict_months([15000] * 12, 25)[1:]]
    assert [m["kurus"] for m in me["months"]] == expected[:12]
    assert me["next_12_kurus"] == sum(expected[:12])
    assert me["following_12_kurus"] == sum(expected[12:])
    assert me["last_12_kurus"] == 180000
    guess = sum(predict_months([10000] * 12, 12))  # geçen yıl bu beklenirdi, 180.000 oldu
    assert me["backtest_error_percent"] == round((180000 - guess) / 180000 * 100)
    assert f["group"]["next_12_kurus"] == pytest.approx(2 * me["next_12_kurus"], abs=1200)
    assert f["members_without_forecast"] == 1  # Ece


def test_months_include_recurring_from_its_first_day(trio, db):
    api, ids = trio["api"], trio["id"]
    for back in range(12, 0, -1):
        _add(trio, db, _month(back), 20000)
    r = api.client.post(
        f"/groups/{trio['group']['id']}/recurring", headers=api.auth(trio["ayse"]),
        json={"title": "Kira", "payer_id": ids["ayse"], "split_type": "EQUAL",
              "amount_kurus": 90000, "day_of_month": 31,
              "participants": [{"user_id": ids[p]} for p in ("ayse", "can", "ece")]},
    )
    assert r.status_code == 201, r.text
    f = _months(trio)
    usual = predict_months([10000] * 12, 13)[1:]
    assert [m["kurus"] for m in f["me"]["months"]] == [_lira(v + 30000) for v in usual]
    assert [m["kurus"] for m in f["group"]["months"]] == [_lira(2 * v + 90000) for v in usual]
    ece = _months(trio, "ece")["me"]
    assert ece["available"] is False and ece["months"] == []


def test_months_outsider_gets_404(trio):
    api = trio["api"]
    r = api.client.get(f"/groups/{trio['group']['id']}/forecast/months",
                       headers=api.auth(api.register(name="Yabancı")))
    assert r.status_code == 404
