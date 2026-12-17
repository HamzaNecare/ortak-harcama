"""Veritabanı şeması testleri — gerçek PostgreSQL gerektirir.

Postgres yoksa (ör. docker compose çalışmıyorsa) atlanır. CI'da servis konteyneriyle çalışır.
"""

import uuid

import pytest
from sqlalchemy import create_engine, text
from sqlalchemy.exc import IntegrityError, OperationalError

from app.core.config import get_settings


@pytest.fixture(scope="module")
def engine():
    eng = create_engine(get_settings().database_url)
    try:
        eng.connect().close()
    except OperationalError:
        pytest.skip("PostgreSQL erişilemiyor (docker compose up -d db)")
    yield eng
    eng.dispose()


@pytest.fixture
def conn(engine):
    """Her test kendi bağlantısında çalışır; yaptığı her şey sonunda geri alınır."""
    c = engine.connect()
    yield c
    c.rollback()
    c.close()


def test_all_tables_exist(conn):
    expected = {
        "users", "device_tokens", "groups", "group_members", "expenses",
        "expense_items", "item_assignments", "expense_shares", "receipts",
        "payments", "payment_events", "recurring_expenses", "recurring_participants",
    }
    rows = conn.execute(
        text("SELECT tablename FROM pg_tables WHERE schemaname = 'public'")
    ).scalars()
    assert expected <= set(rows), "alembic upgrade head çalıştırıldı mı?"


def test_duplicate_idempotency_key_rejected(conn):
    """Mükerrer ödeme koruması veritabanı düzeyinde çalışıyor mu?"""
    u1, u2, g = uuid.uuid4(), uuid.uuid4(), uuid.uuid4()
    for u in (u1, u2):
        conn.execute(
            text("INSERT INTO users (id, name, email, password_hash) VALUES (:id, 'T', :e, 'x')"),
            {"id": u, "e": f"{u}@test.local"},
        )
    conn.execute(
        text("INSERT INTO groups (id, name, invite_code, created_by) VALUES (:id, 'G', :c, :u)"),
        {"id": g, "c": uuid.uuid4().hex[:16], "u": u1},
    )
    # status verilmiyor → veritabanı varsayılanı PENDING olmalı
    insert = text(
        "INSERT INTO payments (id, group_id, from_user, to_user, amount_kurus, idempotency_key) "
        "VALUES (:id, :g, :a, :b, 1000, 'key-1')"
    )
    params = {"g": g, "a": u1, "b": u2}
    conn.execute(insert, {"id": uuid.uuid4(), **params})
    status = conn.execute(
        text("SELECT status FROM payments WHERE idempotency_key = 'key-1'")
    ).scalar_one()
    assert status == "PENDING"

    with pytest.raises(IntegrityError):
        with conn.begin_nested():
            conn.execute(insert, {"id": uuid.uuid4(), **params})


def test_self_payment_rejected(conn):
    """Kişi kendine ödeme yapamaz (CHECK kısıtı)."""
    u, g = uuid.uuid4(), uuid.uuid4()
    conn.execute(
        text("INSERT INTO users (id, name, email, password_hash) VALUES (:id, 'T', :e, 'x')"),
        {"id": u, "e": f"{u}@test.local"},
    )
    conn.execute(
        text("INSERT INTO groups (id, name, invite_code, created_by) VALUES (:id, 'G', :c, :u)"),
        {"id": g, "c": uuid.uuid4().hex[:16], "u": u},
    )
    with pytest.raises(IntegrityError):
        conn.execute(
            text(
                "INSERT INTO payments (id, group_id, from_user, to_user, amount_kurus, "
                "idempotency_key) VALUES (:id, :g, :u, :u, 1000, 'key-self')"
            ),
            {"id": uuid.uuid4(), "g": g, "u": u},
        )
