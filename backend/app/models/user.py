import uuid

from sqlalchemy import Enum, ForeignKey, LargeBinary, String
from sqlalchemy.orm import Mapped, mapped_column

from app.models.base import Base, Timestamps, UUIDPk
from app.models.enums import Platform


class User(UUIDPk, Timestamps, Base):
    __tablename__ = "users"

    name: Mapped[str] = mapped_column(String(100))
    email: Mapped[str] = mapped_column(String(254), unique=True, index=True)
    password_hash: Mapped[str] = mapped_column(String(255))
    # KVKK: IBAN düz metin saklanmaz; uygulama katmanında şifrelenir (Hafta 11).
    iban_encrypted: Mapped[bytes | None] = mapped_column(LargeBinary, nullable=True)


class DeviceToken(UUIDPk, Timestamps, Base):
    __tablename__ = "device_tokens"

    user_id: Mapped[uuid.UUID] = mapped_column(
        ForeignKey("users.id", ondelete="CASCADE"), index=True
    )
    fcm_token: Mapped[str] = mapped_column(String(512), unique=True)
    platform: Mapped[Platform] = mapped_column(Enum(Platform, name="platform"))
