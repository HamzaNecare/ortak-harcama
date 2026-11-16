import uuid

from app.models import Payment
from app.models.enums import PaymentStatus


def _equal(t, who_enters, payer, amount, people):
    api, ids = t["api"], t["id"]
    r = api.client.post(
        f"/groups/{t['group']['id']}/expenses",
        headers=api.auth(t[who_enters]),
        json={
            "title": "X",
            "payer_id": ids[payer],
            "split_type": "EQUAL",
            "amount_kurus": amount,
            "participants": [{"user_id": ids[p]} for p in people],
        },
    )
    assert r.status_code == 201, r.text


def _balances(t, who):
    api = t["api"]
    r = api.client.get(f"/groups/{t['group']['id']}/balances", headers=api.auth(t[who]))
    assert r.status_code == 200, r.text
    return r.json()


def _transfers(items):
    return {(x["debtor"]["name"], x["creditor"]["name"], x["amount_kurus"]) for x in items}


def test_empty_group_is_settled(trio):
    b = _balances(trio, "ayse")
    assert b["my_net_kurus"] == 0
    assert b["simplified"] == [] and b["pairwise"] == []
    assert {m["name"]: m["net_kurus"] for m in b["members"]} == {"Ayşe": 0, "Can": 0, "Ece": 0}


def test_three_friends(trio):
    # Ayşe 300 TL'lik marketi, Can 90 TL'lik ekmeği ödedi; ikisi de üçe bölündü
    _equal(trio, "ayse", "ayse", 30000, ["ayse", "can", "ece"])
    _equal(trio, "can", "can", 9000, ["ayse", "can", "ece"])

    b = _balances(trio, "ece")
    nets = {m["name"]: m["net_kurus"] for m in b["members"]}
    assert nets == {"Ayşe": 17000, "Can": -4000, "Ece": -13000}
    assert sum(nets.values()) == 0
    assert b["my_net_kurus"] == -13000

    ayse = next(m for m in b["members"] if m["name"] == "Ayşe")
    assert (ayse["paid_kurus"], ayse["share_kurus"]) == (30000, 13000)

    # Sadeleştirilmiş: 2 transfer
    assert _transfers(b["simplified"]) == {("Ece", "Ayşe", 13000), ("Can", "Ayşe", 4000)}
    # Asıl borçlar: Can↔Ayşe netleşir (100 − 30), Ece hem Ayşe'ye hem Can'a borçlu → 3 ilişki
    assert _transfers(b["pairwise"]) == {
        ("Can", "Ayşe", 7000),
        ("Ece", "Ayşe", 10000),
        ("Ece", "Can", 3000),
    }


def test_group_list_shows_my_net(trio):
    _equal(trio, "ayse", "ayse", 30000, ["ayse", "can", "ece"])
    api = trio["api"]
    for who, expected in (("ayse", 20000), ("can", -10000), ("ece", -10000)):
        groups = api.client.get("/groups", headers=api.auth(trio[who])).json()
        assert groups[0]["my_net_kurus"] == expected, who


def test_only_successful_payments_count(trio, db):
    _equal(trio, "ayse", "ayse", 30000, ["ayse", "can", "ece"])
    ids = {k: uuid.UUID(v) for k, v in trio["id"].items()}
    gid = uuid.UUID(trio["group"]["id"])

    def pay(status, amount):
        db.add(Payment(
            group_id=gid, from_user=ids["can"], to_user=ids["ayse"], amount_kurus=amount,
            status=status, idempotency_key=uuid.uuid4().hex,
        ))
        db.commit()

    pay(PaymentStatus.PENDING, 10000)
    pay(PaymentStatus.FAILED, 10000)
    assert _balances(trio, "can")["my_net_kurus"] == -10000  # değişmedi

    pay(PaymentStatus.SUCCEEDED, 10000)
    b = _balances(trio, "can")
    assert b["my_net_kurus"] == 0
    assert _transfers(b["simplified"]) == {("Ece", "Ayşe", 10000)}
    assert _transfers(b["pairwise"]) == {("Ece", "Ayşe", 10000)}


def test_balances_follow_expense_deletion(trio):
    _equal(trio, "ayse", "ayse", 30000, ["ayse", "can", "ece"])
    api = trio["api"]
    gid = trio["group"]["id"]
    eid = api.client.get(f"/groups/{gid}/expenses", headers=api.auth(trio["ayse"])).json()[0]["id"]
    api.client.delete(f"/groups/{gid}/expenses/{eid}", headers=api.auth(trio["ayse"]))
    assert _balances(trio, "ayse")["simplified"] == []


def test_non_member_cannot_see_balances(trio, api):
    mallory = api.register(name="Mallory")
    r = api.client.get(f"/groups/{trio['group']['id']}/balances", headers=api.auth(mallory))
    assert r.status_code == 404
