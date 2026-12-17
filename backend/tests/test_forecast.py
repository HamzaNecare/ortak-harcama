import json
import uuid
from datetime import date, timedelta

import pytest

from app.api import forecast as forecast_api
from app.api import recurring as recurring_api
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
