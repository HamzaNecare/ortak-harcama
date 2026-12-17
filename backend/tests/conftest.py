"""Ortak test düzeneği.

API testleri gerçek PostgreSQL üzerinde çalışır. Her test bir dış transaction
içinde koşar ve sonunda geri alınır; uç noktalardaki commit'ler yalnızca bir
SAVEPOINT'i kapatır. Böylece testler veritabanında iz bırakmaz.
"""

import uuid

import pytest
from fastapi.testclient import TestClient
from sqlalchemy import create_engine, inspect
from sqlalchemy.exc import OperationalError
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.core.db import get_db
from app.core.ratelimit import limiter
from app.main import app


@pytest.fixture(autouse=True)
def _no_rate_limit(monkeypatch):
    """Testler aynı IP'den çok sayıda kayıt açar; sınırlar yalnızca kendi testlerinde açılır."""
    monkeypatch.setattr(get_settings(), "rate_limit_enabled", False)
    limiter.reset()
    yield
    limiter.reset()


@pytest.fixture(autouse=True)
def _no_background_jobs(monkeypatch):
    """Düzenli harcama döngüsü testte açılmaz: geri alınmayan gerçek kayıtlara yazardı."""
    monkeypatch.setattr(get_settings(), "recurring_check_seconds", 0)


@pytest.fixture(scope="session")
def db_engine():
    engine = create_engine(get_settings().database_url)
    try:
        with engine.connect() as c:
            has_schema = inspect(c).has_table("users")
    except OperationalError:
        pytest.skip("PostgreSQL erişilemiyor (docker compose up -d --wait db)")
    if not has_schema:
        pytest.skip("Şema yok: önce 'alembic upgrade head' çalıştırın")
    yield engine
    engine.dispose()


@pytest.fixture
def db(db_engine):
    conn = db_engine.connect()
    outer = conn.begin()
    session = Session(bind=conn, join_transaction_mode="create_savepoint", expire_on_commit=False)
    yield session
    session.close()
    outer.rollback()
    conn.close()


@pytest.fixture
def client(db):
    app.dependency_overrides[get_db] = lambda: db
    with TestClient(app) as c:
        yield c
    app.dependency_overrides.clear()


class Api:
    """Testlerde kullanıcı oluşturup onun adına istek atmayı kısaltır."""

    def __init__(self, client: TestClient):
        self.client = client

    def register(self, name: str = "Ayşe", email: str | None = None, password="gizli-sifre-1"):
        email = email or f"{uuid.uuid4().hex[:10]}@ornek.com"
        r = self.client.post(
            "/auth/register", json={"name": name, "email": email, "password": password}
        )
        assert r.status_code == 201, r.text
        return r.json()

    @staticmethod
    def auth(token_or_body) -> dict:
        token = (
            token_or_body["access_token"] if isinstance(token_or_body, dict) else token_or_body
        )
        return {"Authorization": f"Bearer {token}"}


@pytest.fixture
def api(client) -> Api:
    return Api(client)


@pytest.fixture
def trio(api):
    """Ayşe'nin kurduğu, Can ve Ece'nin katıldığı grup."""
    ayse, can, ece = (api.register(name=n) for n in ("Ayşe", "Can", "Ece"))
    g = api.client.post("/groups", json={"name": "Ev"}, headers=api.auth(ayse)).json()
    for u in (can, ece):
        api.client.post(
            "/groups/join", json={"invite_code": g["invite_code"]}, headers=api.auth(u)
        )
    ids = {name: body["user"]["id"] for name, body in (("ayse", ayse), ("can", can), ("ece", ece))}
    return {"api": api, "group": g, "ayse": ayse, "can": can, "ece": ece, "id": ids}
