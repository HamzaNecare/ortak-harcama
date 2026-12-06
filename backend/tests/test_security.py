"""Güvenlik sertleştirmesi: istek sınırları, güvenlik başlıkları, üretim ayarı denetimi."""

import uuid

import pytest
from pydantic import ValidationError

from app.core.config import Settings, get_settings
from app.core.ratelimit import RULES, RateLimiter


@pytest.fixture
def limits_on(monkeypatch):
    monkeypatch.setattr(get_settings(), "rate_limit_enabled", True)


def _login(api, email, password="yanlis-sifre"):
    return api.client.post("/auth/login", json={"email": email, "password": password})


def test_login_brute_force_blocked_per_email(api, limits_on):
    """Aynı hesaba art arda şifre denemesi: sınırdan sonra DOĞRU şifre bile beklemeli."""
    user = api.register()
    email = user["user"]["email"]
    n = RULES["login-email"].limit
    assert all(_login(api, email).status_code == 401 for _ in range(n))

    r = _login(api, email, password="gizli-sifre-1")
    assert r.status_code == 429
    assert int(r.headers["Retry-After"]) > 0
    assert "Çok fazla deneme" in r.json()["detail"]
    # Başka bir hesap bu yüzden kilitlenmez
    other = api.register()
    assert _login(api, other["user"]["email"], "gizli-sifre-1").status_code == 200


def test_login_limited_per_ip_across_emails(api, limits_on):
    """Saldırgan her denemede farklı e-posta kullansa da IP sınırına takılır."""
    n = RULES["login-ip"].limit
    codes = [_login(api, f"{uuid.uuid4().hex[:8]}@ornek.com").status_code for _ in range(n + 1)]
    assert codes[:n] == [401] * n
    assert codes[n] == 429


def test_register_limited_per_ip(api, limits_on):
    n = RULES["register-ip"].limit
    for _ in range(n):
        api.register()
    r = api.client.post(
        "/auth/register",
        json={"name": "Bot", "email": "bot@ornek.com", "password": "gizli-sifre-1"},
    )
    assert r.status_code == 429


def test_invite_code_guessing_limited(api, limits_on):
    user = api.register()
    h = api.auth(user)
    n = RULES["join-user"].limit
    codes = [
        api.client.post("/groups/join", json={"invite_code": f"ZZZZ{i:04d}"}, headers=h).status_code
        for i in range(n + 1)
    ]
    assert codes[:n] == [404] * n
    assert codes[n] == 429


def test_window_slides():
    now = [0.0]
    lim = RateLimiter(clock=lambda: now[0])
    rule = RULES["login-email"]
    s = get_settings()
    old, s.rate_limit_enabled = s.rate_limit_enabled, True
    try:
        for _ in range(rule.limit):
            lim.hit("login-email", "a@ornek.com")
        with pytest.raises(Exception, match="Çok fazla"):
            lim.hit("login-email", "a@ornek.com")
        now[0] = rule.window_s + 0.1  # pencere doldu → tekrar izin var
        lim.hit("login-email", "a@ornek.com")
    finally:
        s.rate_limit_enabled = old


def test_security_headers(client):
    r = client.get("/health")
    assert r.headers["X-Content-Type-Options"] == "nosniff"
    assert r.headers["X-Frame-Options"] == "DENY"
    assert r.headers["Cache-Control"] == "no-store"
    assert "default-src 'none'" in r.headers["Content-Security-Policy"]
    # Swagger sayfası CDN betikleri kullandığı için CSP'den muaf
    assert "Content-Security-Policy" not in client.get("/docs").headers


def test_production_refuses_dev_secrets():
    with pytest.raises(ValidationError, match="JWT_SECRET"):
        Settings(environment="production", _env_file=None)

    ok = Settings(
        environment="production",
        jwt_secret="x" * 40,
        payment_webhook_secret="y" * 40,
        database_url="postgresql+psycopg://u:guclu-sifre@db.example/odb",
        _env_file=None,
    )
    assert ok.is_production


def test_production_hides_docs(monkeypatch):
    from app import main

    monkeypatch.setattr(get_settings(), "environment", "production")
    prod = main.create_app()
    from fastapi.testclient import TestClient

    with TestClient(prod) as c:
        assert c.get("/docs").status_code == 404
        assert c.get("/openapi.json").status_code == 404
        assert "max-age" in c.get("/health").headers["Strict-Transport-Security"]
