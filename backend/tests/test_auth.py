import uuid

from app.core.security import create_access_token


def test_register_returns_token_and_user(api):
    body = api.register(name="  Ayşe Yılmaz  ", email="Ayse@Ornek.COM")
    assert body["token_type"] == "bearer"
    assert body["access_token"]
    assert body["user"]["name"] == "Ayşe Yılmaz"  # boşluklar kırpılır
    assert body["user"]["email"] == "ayse@ornek.com"  # küçük harfe çevrilir
    assert "password_hash" not in body["user"]
    assert "iban_encrypted" not in body["user"]


def test_register_duplicate_email_conflict(api, client):
    api.register(email="ayni@ornek.com")
    r = client.post(
        "/auth/register",
        json={"name": "B", "email": "AYNI@ornek.com", "password": "baska-sifre-1"},
    )
    assert r.status_code == 409


def test_register_validation(client):
    bad = [
        {"name": "A", "email": "gecersiz", "password": "12345678"},
        {"name": "A", "email": "a@ornek.com", "password": "kisa"},
        {"name": "   ", "email": "a@ornek.com", "password": "12345678"},
    ]
    for payload in bad:
        assert client.post("/auth/register", json=payload).status_code == 422, payload


def test_login_success_and_me(api, client):
    api.register(name="Can", email="can@ornek.com", password="dogru-sifre-1")
    r = client.post("/auth/login", json={"email": "CAN@ornek.com", "password": "dogru-sifre-1"})
    assert r.status_code == 200
    me = client.get("/me", headers=api.auth(r.json()))
    assert me.status_code == 200
    assert me.json()["email"] == "can@ornek.com"


def test_login_wrong_password_and_unknown_email_look_the_same(api, client):
    api.register(email="can@ornek.com", password="dogru-sifre-1")
    wrong_pw = client.post("/auth/login", json={"email": "can@ornek.com", "password": "yanlis"})
    unknown = client.post("/auth/login", json={"email": "yok@ornek.com", "password": "yanlis"})
    assert wrong_pw.status_code == unknown.status_code == 401
    assert wrong_pw.json() == unknown.json()


def test_me_requires_valid_token(client):
    assert client.get("/me").status_code == 401
    assert client.get("/me", headers={"Authorization": "Bearer bozuk"}).status_code == 401
    # Geçerli imzalı ama var olmayan kullanıcıya ait anahtar
    ghost = create_access_token(uuid.uuid4())
    assert client.get("/me", headers={"Authorization": f"Bearer {ghost}"}).status_code == 401
