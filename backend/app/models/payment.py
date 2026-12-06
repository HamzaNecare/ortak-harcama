"""Simüle ödeme tabloları.

Mükerrer ödeme koruması veritabanı düzeyinde:
- UNIQUE(from_user, idempotency_key) → aynı girişim ikinci kez kayıt açamaz
  (anahtar kullanıcıya özeldir; başkasının anahtarıyla onun ödemesine erişilemez)
- payment_events.provider_event_id UNIQUE → aynı sağlayıcı bildirimi iki kez işlenemez
"""

import uuid
from datetime import datetime

from sqlalchemy import (
    JSON,
    BigInteger,
    CheckConstraint,
    DateTime,
    Enum,
    ForeignKey,
    String,
    UniqueConstraint,
    func,
)
from sqlalchemy.orm import Mapped, mapped_column

from app.models.base import Base, Timestamps, UUIDPk
from app.models.enums import PaymentStatus


class Payment(UUIDPk, Timestamps, Base):
    __tablename__ = "payments"
    __table_args__ = (
        CheckConstraint("amount_kurus > 0", name="amount_pos"),
        CheckConstraint("from_user <> to_user", name="not_self"),
        UniqueConstraint("from_user", "idempotency_key", name="uq_payments_from_user_key"),
    )

    group_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("groups.id"), index=True)
    from_user: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"))
    to_user: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"))
    amount_kurus: Mapped[int] = mapped_column(BigInteger)
    status: Mapped[PaymentStatus] = mapped_column(
        Enum(PaymentStatus, name="payment_status"),
        default=PaymentStatus.PENDING,
        server_default=PaymentStatus.PENDING.value,
    )
    idempotency_key: Mapped[str] = mapped_column(String(64))
    # Aynı anahtarla FARKLI bir istek gelirse ayırt etmek için istek özeti (SHA-256)
    request_hash: Mapped[str] = mapped_column(String(64), server_default="")
    provider_ref: Mapped[str | None] = mapped_column(String(128), nullable=True, unique=True)
    failure_reason: Mapped[str | None] = mapped_column(String(200), nullable=True)
    updated_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now(), onupdate=func.now()
    )


class PaymentEvent(UUIDPk, Base):
    __tablename__ = "payment_events"

    payment_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("payments.id", ondelete="CASCADE"), index=True
    )
    provider_event_id: Mapped[str] = mapped_column(String(128), unique=True)
    type: Mapped[str] = mapped_column(String(50))
    payload: Mapped[dict | None] = mapped_column(JSON, nullable=True)
    received_at: Mapped[datetime] = mapped_column(
        DateTime(timezone=True), server_default=func.now()
    )
