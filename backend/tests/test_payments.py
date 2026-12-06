"""Simüle ödeme akışı — işlevsel testler (öneri formu, başarı ölçütü 3)."""

import json
import uuid

import pytest

from app.payments import get_provider


@pytest.fixture
def debt(trio):
    """Ayşe 300 TL ödedi, üçe bölündü → Can ve Ece Ayşe'ye 100'er TL borçlu."""
    api, ids, gid = trio["api"], trio["id"], trio["group"]["id"]
    r = api.client.post(
        f"/groups/{gid}/expenses",
        headers=api.auth(trio["ayse"]),
        json={
            "title": "Market", "payer_id": ids["ayse"], "split_type": "EQUAL",
            "amount_kurus": 30000,
            "participants": [{"user_id": ids[n]} for n in ("ayse", "can", "ece")],
        },
    )
    assert r.status_code == 201
    return trio


def _pay(t, who, to, key=None, amount=None):
    api = t["api"]
    body = {"to_user_id": t["id"][to]}
    if amount is not None:
        body["amount_kurus"] = amount
    return api.client.post(
        f"/groups/{t['group']['id']}/payments",
        json=body,
        headers={**api.auth(t[who]), "Idempotency-Key": key or uuid.uuid4().hex},
    )


def _bank(t, who, payment_id, approve):
    api = t["api"]
    return api.client.post(
        f"/groups/{t['group']['id']}/payments/{payment_id}/simulated-bank",
        json={"approve": approve},
        headers=api.auth(t[who]),
    )


def _my_net(t, who):
    api = t["api"]
    r = api.client.get(f"/groups/{t['group']['id']}/balances", headers=api.auth(t[who]))
    return r.json()["my_net_kurus"]


def test_full_flow_closes_debt(debt):
    r = _pay(debt, "can", "ayse")
    assert r.status_code == 201, r.text
    p = r.json()
    # Tutar sunucudaki borçtan hesaplandı; ödeme simülasyon olarak işaretli
    assert (p["amount_kurus"], p["status"], p["simulated"]) == (10000, "PENDING", True)
    assert p["provider_ref"].startswith("SIM-")
    assert _my_net(debt, "can") == -10000  # bekleyen ödeme borcu kapatmaz

    r = _bank(debt, "can", p["id"], approve=True)
    assert r.json()["status"] == "SUCCEEDED"
    assert _my_net(debt, "can") == 0
    assert _my_net(debt, "ayse") == 10000  # yalnızca Ece'den alacağı kaldı

    # Kişi bazında dökümde ödeme görünür: paid − share − received + sent = net
    api = debt["api"]
    b = api.client.get(f"/groups/{debt['group']['id']}/balances", headers=api.auth(debt["can"]))
    by_name = {m["name"]: m for m in b.json()["members"]}
    assert (by_name["Can"]["sent_kurus"], by_name["Ayşe"]["received_kurus"]) == (10000, 10000)
    for m in by_name.values():
        net = m["paid_kurus"] - m["share_kurus"] + m["sent_kurus"] - m["received_kurus"]
        assert net == m["net_kurus"]


def test_rejected_payment_leaves_debt_open_and_allows_retry(debt):
    p = _pay(debt, "can", "ayse").json()
    r = _bank(debt, "can", p["id"], approve=False)
    assert r.json()["status"] == "FAILED"
    assert r.json()["failure_reason"]
    assert _my_net(debt, "can") == -10000

    # Yeni girişim = yeni anahtar → yeni ödeme açılabilir
    r2 = _pay(debt, "can", "ayse")
    assert r2.status_code == 201
    assert r2.json()["id"] != p["id"]


def test_same_key_returns_same_payment(debt):
    """Butona çift dokunma / ağ kesintisi sonrası tekrar deneme."""
    key = uuid.uuid4().hex
    first = _pay(debt, "can", "ayse", key=key)
    again = _pay(debt, "can", "ayse", key=key)
    assert (first.status_code, again.status_code) == (201, 200)
    assert first.json()["id"] == again.json()["id"]

    # Ödeme sonuçlandıktan sonra aynı anahtarla tekrar: yine aynı (başarılı) ödeme
    _bank(debt, "can", first.json()["id"], approve=True)
    late = _pay(debt, "can", "ayse", key=key)
    assert (late.status_code, late.json()["status"]) == (200, "SUCCEEDED")


def test_same_key_different_request_rejected(debt):
    key = uuid.uuid4().hex
    assert _pay(debt, "can", "ayse", key=key, amount=5000).status_code == 201
    r = _pay(debt, "can", "ayse", key=key, amount=6000)
    assert r.status_code == 422
    assert "farklı" in r.json()["detail"]


def test_key_is_scoped_to_user(debt):
    """Başkasının anahtarını bilmek, onun ödemesine erişim sağlamaz."""
    key = uuid.uuid4().hex
    can_payment = _pay(debt, "can", "ayse", key=key).json()
    ece = _pay(debt, "ece", "ayse", key=key)
    assert ece.status_code == 201
    assert ece.json()["id"] != can_payment["id"]
    assert ece.json()["debtor"]["name"] == "Ece"


def test_pending_payment_blocks_new_one(debt):
    p = _pay(debt, "can", "ayse").json()
    r = _pay(debt, "can", "ayse")  # farklı anahtar
    assert r.status_code == 409
    assert r.json()["detail"]["payment_id"] == p["id"]


def test_amount_and_receiver_validated_against_debts(debt):
    # Ece'ye borcu yok (sadeleştirilmiş planda Can → Ayşe)
    r = _pay(debt, "can", "ece")
    assert r.status_code == 422
    # Borcundan fazlası ödenemez
    assert _pay(debt, "can", "ayse", amount=10001).status_code == 422
    # Alacaklı olan kişi ödeme yapamaz
    assert _pay(debt, "ayse", "can").status_code == 422
    # Kısmi ödeme olur
    r = _pay(debt, "can", "ayse", amount=4000)
    assert (r.status_code, r.json()["amount_kurus"]) == (201, 4000)


def test_only_payer_can_decide_at_bank(debt):
    p = _pay(debt, "can", "ayse").json()
    assert _bank(debt, "ayse", p["id"], approve=True).status_code == 403


def test_non_member_cannot_touch_payments(debt, api):
    p = _pay(debt, "can", "ayse").json()
    mallory = api.register(name="Mallory")
    gid = debt["group"]["id"]
    h = {**api.auth(mallory), "Idempotency-Key": uuid.uuid4().hex}
    assert api.client.get(f"/groups/{gid}/payments", headers=h).status_code == 404
    assert api.client.get(f"/groups/{gid}/payments/{p['id']}", headers=h).status_code == 404
    body = {"to_user_id": p["creditor"]["user_id"]}
    r = api.client.post(f"/groups/{gid}/payments", headers=h, json=body)
    assert r.status_code == 404


def test_idempotency_key_required_and_validated(debt):
    api = debt["api"]
    url = f"/groups/{debt['group']['id']}/payments"
    body = {"to_user_id": debt["id"]["ayse"]}
    assert api.client.post(url, json=body, headers=api.auth(debt["can"])).status_code == 422
    bad = {**api.auth(debt["can"]), "Idempotency-Key": "kisa"}
    assert api.client.post(url, json=body, headers=bad).status_code == 422


def test_callback_signature_and_duplicate_events(debt):
    api = debt["api"]
    p = _pay(debt, "can", "ayse").json()
    bank = get_provider()
    body, sig = bank.decide(p["provider_ref"], approve=True)

    # Sahte imza reddedilir
    r = api.client.post("/payments/callback", content=body, headers={"X-Signature": "00" * 32})
    assert r.status_code == 401
    # İmzalı bildirim işlenir; aynısı tekrar gelirse etkisizdir
    for _ in range(3):
        r = api.client.post("/payments/callback", content=body, headers={"X-Signature": sig})
        assert (r.status_code, r.json()["status"]) == (200, "SUCCEEDED")
    assert _my_net(debt, "can") == 0  # bir kez kapandı, fazladan alacak oluşmadı

    # Sonuçlanmış ödemeye sonradan gelen ters bildirim durumu değiştirmez
    body2, sig2 = bank.decide(p["provider_ref"], approve=False)
    r = api.client.post("/payments/callback", content=body2, headers={"X-Signature": sig2})
    assert r.json()["status"] == "SUCCEEDED"


def test_callback_for_unknown_payment(debt):
    api = debt["api"]
    body = json.dumps({"event_id": "x", "provider_ref": "SIM-YOK", "status": "SUCCEEDED"}).encode()
    sig = get_provider().sign(body)
    r = api.client.post("/payments/callback", content=body, headers={"X-Signature": sig})
    assert r.status_code == 404


def test_stale_pending_payment_times_out(debt, db, monkeypatch):
    from app.core import config

    p = _pay(debt, "can", "ayse").json()
    monkeypatch.setattr(config.get_settings(), "payment_pending_minutes", -1)
    api = debt["api"]
    r = api.client.get(
        f"/groups/{debt['group']['id']}/payments/{p['id']}", headers=api.auth(debt["can"])
    )
    assert r.json()["status"] == "FAILED"
    assert "Zaman aşımı" in r.json()["failure_reason"]
    assert _pay(debt, "can", "ayse").status_code == 201  # artık yeni ödeme açılabilir
