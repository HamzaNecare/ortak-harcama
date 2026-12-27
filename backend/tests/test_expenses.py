import uuid
from datetime import date, timedelta

import pytest

from app.core.clock import today
from app.models import Expense


def _post(t, who, payload):
    api = t["api"]
    return api.client.post(
        f"/groups/{t['group']['id']}/expenses", json=payload, headers=api.auth(t[who])
    )


def _shares(detail) -> dict[str, int]:
    return {s["name"]: s["share_kurus"] for s in detail["shares"]}


def test_equal_split_ten_lira_three_ways(trio):
    ids = trio["id"]
    r = _post(trio, "ayse", {
        "title": "Ekmek",
        "payer_id": ids["ayse"],
        "split_type": "EQUAL",
        "amount_kurus": 1000,
        "participants": [{"user_id": ids[n]} for n in ("ayse", "can", "ece")],
    })
    assert r.status_code == 201, r.text
    d = r.json()
    assert d["total_kurus"] == 1000
    assert sorted(_shares(d).values(), reverse=True) == [334, 333, 333]
    assert d["payer"]["name"] == "Ayşe"
    assert d["created_by"]["name"] == "Ayşe"


def test_ratio_split(trio):
    ids = trio["id"]
    r = _post(trio, "can", {
        "title": "Kira",
        "payer_id": ids["ayse"],  # Can giriyor ama Ayşe ödedi
        "split_type": "RATIO",
        "amount_kurus": 1_500_000,
        "participants": [
            {"user_id": ids["ayse"], "weight": 2},
            {"user_id": ids["can"], "weight": 1},
        ],
    })
    assert r.status_code == 201, r.text
    d = r.json()
    assert _shares(d) == {"Ayşe": 1_000_000, "Can": 500_000}
    assert d["created_by"]["name"] == "Can"


def test_itemized_split_with_discount_and_service(trio):
    ids = trio["id"]
    one = lambda n: [{"user_id": ids[n]}]  # noqa: E731
    r = _post(trio, "ayse", {
        "title": "Akşam yemeği",
        "payer_id": ids["can"],
        "split_type": "ITEMIZED",
        "items": [
            {"name": "Lahmacun", "qty": 2, "unit_price_kurus": 6000,
             "line_total_kurus": 12000, "assignees": one("ayse")},
            {"name": "Ayran", "line_total_kurus": 2500, "assignees": one("ayse")},
            {"name": "Kebap", "line_total_kurus": 28000, "assignees": one("can")},
            {"name": "Salata", "line_total_kurus": 9000,
             "assignees": [{"user_id": ids["ayse"]}, {"user_id": ids["can"]}]},
        ],
        "discount_kurus": 5150,
        "service_kurus": 3000,
    })
    assert r.status_code == 201, r.text
    d = r.json()
    assert d["total_kurus"] == 51500 - 5150 + 3000
    assert _shares(d) == {"Ayşe": 19000 - 1900 + 1107, "Can": 32500 - 3250 + 1893}
    assert sum(_shares(d).values()) == d["total_kurus"]
    # Kalemler fişteki sırayla döner
    assert [i["name"] for i in d["items"]] == ["Lahmacun", "Ayran", "Kebap", "Salata"]
    lahmacun = next(i for i in d["items"] if i["name"] == "Lahmacun")
    assert lahmacun["qty"] == 2 and lahmacun["unit_price_kurus"] == 6000
    assert [a["name"] for a in lahmacun["assignees"]] == ["Ayşe"]
    # Ece hiçbir kalemi paylaşmadı → payı yok
    assert "Ece" not in _shares(d)


def test_item_unit_price_follows_quantity(trio):
    ids = trio["id"]
    base = {"line_total_kurus": 963, "assignees": [{"user_id": ids["ayse"]}]}
    body = {"title": "Pazar", "payer_id": ids["ayse"], "split_type": "ITEMIZED"}
    r = _post(trio, "ayse", {**body, "items": [
        {"name": "Kabak", "qty": 0.644, **base},
        {"name": "Biber", "qty": 3, **base},
        {"name": "Ada çayı", **base},
    ]})
    assert r.status_code == 201, r.text
    assert [(i["name"], i["qty"], i["unit_price_kurus"]) for i in r.json()["items"]] == [
        ("Kabak", 0.644, 1495), ("Biber", 3, 321), ("Ada çayı", 1, 963),
    ]
    # Üç basamağa yuvarlanınca sıfır olacak adet kabul edilmez
    r = _post(trio, "ayse", {**body, "items": [{"name": "Toz", "qty": 0.0001, **base}]})
    assert r.status_code == 422


def test_list_shows_my_share(trio):
    ids = trio["id"]
    _post(trio, "ayse", {
        "title": "Su", "payer_id": ids["ayse"], "split_type": "EQUAL",
        "amount_kurus": 900, "participants": [{"user_id": ids["ayse"]}, {"user_id": ids["can"]}],
    })
    api = trio["api"]
    url = f"/groups/{trio['group']['id']}/expenses"
    can_view = api.client.get(url, headers=api.auth(trio["can"])).json()
    ece_view = api.client.get(url, headers=api.auth(trio["ece"])).json()
    assert [(e["title"], e["my_share_kurus"], e["payer"]["name"]) for e in can_view] == [
        ("Su", 450, "Ayşe")
    ]
    assert ece_view[0]["my_share_kurus"] == 0  # Ece katılmadı ama grubu görüyor


@pytest.mark.parametrize(
    ("payload_patch", "fragment"),
    [
        ({"amount_kurus": None}, "Tutar"),
        ({"participants": []}, "En az bir kişi"),
        ({"amount_kurus": 0}, None),
        ({"discount_kurus": 100}, "yalnızca ürün bazında"),
        ({"participants": "dup"}, "aynı kişi"),
    ],
)
def test_equal_validation(trio, payload_patch, fragment):
    ids = trio["id"]
    payload = {
        "title": "X", "payer_id": ids["ayse"], "split_type": "EQUAL",
        "amount_kurus": 1000, "participants": [{"user_id": ids["ayse"]}],
    }
    if payload_patch.get("participants") == "dup":
        payload_patch = {"participants": [{"user_id": ids["can"]}, {"user_id": ids["can"]}]}
    payload.update(payload_patch)
    r = _post(trio, "ayse", payload)
    assert r.status_code == 422
    if fragment:
        assert fragment in r.text


def test_itemized_discount_larger_than_subtotal(trio):
    ids = trio["id"]
    r = _post(trio, "ayse", {
        "title": "X", "payer_id": ids["ayse"], "split_type": "ITEMIZED",
        "items": [{"name": "A", "line_total_kurus": 100, "assignees": [{"user_id": ids["ayse"]}]}],
        "discount_kurus": 101,
    })
    assert r.status_code == 422
    assert "İndirim" in r.json()["detail"]


def test_non_member_cannot_be_payer_or_participant(trio, api):
    outsider = api.register(name="Yabancı")
    ids = trio["id"]
    for payload in (
        {"payer_id": outsider["user"]["id"], "participants": [{"user_id": ids["ayse"]}]},
        {"payer_id": ids["ayse"], "participants": [{"user_id": outsider["user"]["id"]}]},
    ):
        r = _post(trio, "ayse", {
            "title": "X", "split_type": "EQUAL", "amount_kurus": 100, **payload,
        })
        assert r.status_code == 422
        assert "Grup üyesi olmayan" in r.json()["detail"]


def test_non_member_cannot_read_or_write_expenses(trio, api):
    mallory = api.register(name="Mallory")
    gid = trio["group"]["id"]
    ids = trio["id"]
    created = _post(trio, "ayse", {
        "title": "Gizli", "payer_id": ids["ayse"], "split_type": "EQUAL",
        "amount_kurus": 100, "participants": [{"user_id": ids["ayse"]}],
    }).json()
    h = api.auth(mallory)
    assert api.client.get(f"/groups/{gid}/expenses", headers=h).status_code == 404
    assert api.client.get(f"/groups/{gid}/expenses/{created['id']}", headers=h).status_code == 404
    assert api.client.delete(
        f"/groups/{gid}/expenses/{created['id']}", headers=h
    ).status_code == 404
    r = api.client.post(f"/groups/{gid}/expenses", headers=h, json={
        "title": "X", "payer_id": mallory["user"]["id"], "split_type": "EQUAL",
        "amount_kurus": 100, "participants": [{"user_id": mallory["user"]["id"]}],
    })
    assert r.status_code == 404


def test_expense_from_other_group_is_not_reachable(trio, api):
    """Kendi grubunun URL'siyle başka grubun harcamasına erişilemez."""
    ids = trio["id"]
    created = _post(trio, "ayse", {
        "title": "Ev harcaması", "payer_id": ids["ayse"], "split_type": "EQUAL",
        "amount_kurus": 100, "participants": [{"user_id": ids["ayse"]}],
    }).json()
    can = trio["can"]
    other = api.client.post("/groups", json={"name": "Başka"}, headers=api.auth(can)).json()
    r = api.client.get(f"/groups/{other['id']}/expenses/{created['id']}", headers=api.auth(can))
    assert r.status_code == 404


def test_delete_permissions(trio):
    api, gid, ids = trio["api"], trio["group"]["id"], trio["id"]
    by_can = _post(trio, "can", {
        "title": "Can'ın girdiği", "payer_id": ids["can"], "split_type": "EQUAL",
        "amount_kurus": 100, "participants": [{"user_id": ids["can"]}],
    }).json()
    url = f"/groups/{gid}/expenses/{by_can['id']}"

    # Ece ne ekleyen ne kurucu → 403
    assert api.client.delete(url, headers=api.auth(trio["ece"])).status_code == 403
    # Kurucu (Ayşe) silebilir
    assert api.client.delete(url, headers=api.auth(trio["ayse"])).status_code == 204
    assert api.client.get(url, headers=api.auth(trio["ayse"])).status_code == 404
    # Ekleyen kişi de silebilir
    by_ece = _post(trio, "ece", {
        "title": "Ece'nin", "payer_id": ids["ece"], "split_type": "EQUAL",
        "amount_kurus": 100, "participants": [{"user_id": ids["ece"]}],
    }).json()
    r = api.client.delete(f"/groups/{gid}/expenses/{by_ece['id']}", headers=api.auth(trio["ece"]))
    assert r.status_code == 204


def test_unknown_expense_404(trio):
    api = trio["api"]
    r = api.client.get(
        f"/groups/{trio['group']['id']}/expenses/{uuid.uuid4()}", headers=api.auth(trio["ayse"])
    )
    assert r.status_code == 404


# ---------------------------------------------------------------- tarih ve düzenleme


def _equal(ids, amount=900, people=("ayse", "can", "ece"), **changes):
    return {
        "title": "Market", "payer_id": ids["ayse"], "split_type": "EQUAL", "amount_kurus": amount,
        "participants": [{"user_id": ids[n]} for n in people], **changes,
    }


def _put(t, who, expense_id, payload):
    api = t["api"]
    return api.client.put(
        f"/groups/{t['group']['id']}/expenses/{expense_id}", json=payload, headers=api.auth(t[who])
    )


def _nets(t):
    api = t["api"]
    r = api.client.get(f"/groups/{t['group']['id']}/balances", headers=api.auth(t["ayse"]))
    return {m["name"]: m["net_kurus"] for m in r.json()["members"]}


def test_spent_on_defaults_to_today_and_can_be_past(trio):
    ids = trio["id"]
    assert _post(trio, "ayse", _equal(ids)).json()["spent_on"] == today().isoformat()
    past = (today() - timedelta(days=40)).isoformat()
    r = _post(trio, "ayse", _equal(ids, spent_on=past, title="Eski"))
    assert r.status_code == 201 and r.json()["spent_on"] == past
    # Liste harcama gününe göre sıralanır: sonradan eklenen eski harcama altta kalır
    api = trio["api"]
    url = f"/groups/{trio['group']['id']}"
    rows = api.client.get(f"{url}/expenses", headers=api.auth(trio["can"])).json()
    assert [e["title"] for e in rows] == ["Market", "Eski"]
    # ve kendi ayının özetinde görünür
    s = api.client.get(f"{url}/summary", params={"month": past[:7]}, headers=api.auth(trio["can"]))
    assert s.json()["total_kurus"] == 900


@pytest.mark.parametrize(
    "day", [lambda: today() + timedelta(days=1), lambda: date(1999, 12, 31), lambda: "dün"]
)
def test_impossible_dates_are_rejected(trio, day):
    ids = trio["id"]
    expense = _post(trio, "ayse", _equal(ids)).json()
    body = _equal(ids, spent_on=str(day()))
    assert _post(trio, "ayse", body).status_code == 422
    assert _put(trio, "ayse", expense["id"], body).status_code == 422


def test_edit_replaces_everything_and_balances_follow(trio):
    ids = trio["id"]
    day = (today() - timedelta(days=3)).isoformat()
    old = _post(trio, "can", {
        "title": "Yemek", "payer_id": ids["ayse"], "split_type": "ITEMIZED", "spent_on": day,
        "items": [
            {"name": "Kebap", "line_total_kurus": 600, "assignees": [{"user_id": ids["can"]}]},
            {"name": "Ayran", "line_total_kurus": 300, "assignees": [{"user_id": ids["ece"]}]},
        ],
        "discount_kurus": 90, "service_kurus": 30,
    }).json()

    # Ürün bazından eşit bölüşmeye: eski kalemler, indirim ve servis kalmaz; ödeyen değişir
    r = _put(trio, "can", old["id"], _equal(
        ids, 1000, ("ayse", "can"), payer_id=ids["can"], title="Akşam", category="DINING"
    ))
    assert r.status_code == 200, r.text
    d = r.json()
    assert (d["id"], d["title"], d["category"], d["split_type"]) == (
        old["id"], "Akşam", "DINING", "EQUAL"
    )
    assert (d["total_kurus"], d["discount_kurus"], d["service_kurus"]) == (1000, 0, 0)
    assert d["items"] == []
    assert _shares(d) == {"Ayşe": 500, "Can": 500}
    assert d["payer"]["name"] == "Can" and d["created_by"]["name"] == "Can"
    assert d["spent_on"] == day  # tarih gönderilmedi: aynı kalır
    assert d["created_at"] == old["created_at"]
    assert _nets(trio) == {"Ayşe": -500, "Can": 500, "Ece": 0}

    # Geri ürün bazına, yeni tarihle
    r = _put(trio, "can", old["id"], {
        "title": "Yemek", "payer_id": ids["ayse"], "split_type": "ITEMIZED",
        "spent_on": today().isoformat(),
        "items": [{"name": "Pide", "qty": 2, "line_total_kurus": 800,
                   "assignees": [{"user_id": ids["can"]}, {"user_id": ids["ece"]}]}],
    })
    d = r.json()
    assert [(i["name"], i["qty"]) for i in d["items"]] == [("Pide", 2)]
    assert _shares(d) == {"Can": 400, "Ece": 400} and d["spent_on"] == today().isoformat()
    assert _nets(trio) == {"Ayşe": 800, "Can": -400, "Ece": -400}


def test_rejected_edit_changes_nothing(trio, api):
    ids = trio["id"]
    old = _post(trio, "ayse", _equal(ids)).json()
    outsider = api.register(name="Yabancı")["user"]["id"]
    for body in (
        _equal(ids, payer_id=outsider),
        _equal(ids, 0),
        {"title": "X", "payer_id": ids["ayse"], "split_type": "ITEMIZED", "discount_kurus": 101,
         "items": [{"name": "A", "line_total_kurus": 100, "assignees": [{"user_id": ids["can"]}]}]},
    ):
        assert _put(trio, "ayse", old["id"], body).status_code == 422
    url = f"/groups/{trio['group']['id']}/expenses/{old['id']}"
    assert api.client.get(url, headers=api.auth(trio["ayse"])).json() == old


def test_edit_permissions(trio, api):
    ids = trio["id"]
    by_can = _post(trio, "can", _equal(ids)).json()
    assert _put(trio, "ece", by_can["id"], _equal(ids, 1)).status_code == 403
    assert _put(trio, "can", by_can["id"], _equal(ids, 600)).status_code == 200
    r = _put(trio, "ayse", by_can["id"], _equal(ids, 300))  # grup kurucusu
    assert r.status_code == 200 and r.json()["created_by"]["name"] == "Can"

    url = f"/groups/{trio['group']['id']}/expenses/{by_can['id']}"
    mallory = api.auth(api.register(name="Mallory"))
    assert api.client.put(url, json=_equal(ids, 1), headers=mallory).status_code == 404
    # Kendi grubunun adresiyle başka grubun harcaması düzenlenemez
    can = api.auth(trio["can"])
    other = api.client.post("/groups", json={"name": "Başka"}, headers=can).json()
    r = api.client.put(
        f"/groups/{other['id']}/expenses/{by_can['id']}", headers=can,
        json=_equal({n: ids["can"] for n in ids}, 1, ("can",)),
    )
    assert r.status_code == 404
    assert api.client.get(url, headers=can).json()["total_kurus"] == 300


def test_edited_recurring_expense_keeps_its_rule(trio, db):
    """Tarihi değişen düzenli kayıt kuralına bağlı kalır; aynı güne iki kayıt düşemez."""
    ids = trio["id"]
    api, gid = trio["api"], trio["group"]["id"]
    r = api.client.post(f"/groups/{gid}/recurring", headers=api.auth(trio["ayse"]),
                        json=_equal(ids, title="Kira", day_of_month=today().day))
    assert r.status_code == 201, r.text
    url = f"/groups/{gid}/expenses"
    first = api.client.get(url, headers=api.auth(trio["ayse"])).json()[0]
    yesterday = today() - timedelta(days=1)
    db.add(Expense(
        group_id=uuid.UUID(gid), payer_id=uuid.UUID(ids["ayse"]), title="Kira", total_kurus=0,
        created_by=uuid.UUID(ids["ayse"]), split_type="EQUAL", spent_on=yesterday,
        recurring_id=uuid.UUID(r.json()["id"]),
    ))
    db.commit()

    clash = _put(trio, "ayse", first["id"], _equal(ids, 600, spent_on=yesterday.isoformat()))
    assert clash.status_code == 409 and "zaten bir kaydı" in clash.json()["detail"]
    before = (yesterday - timedelta(days=1)).isoformat()
    moved = _put(trio, "ayse", first["id"], _equal(ids, 600, spent_on=before))
    assert moved.status_code == 200, moved.text
    assert moved.json()["recurring"] is True and moved.json()["total_kurus"] == 600
