import uuid

import pytest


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
