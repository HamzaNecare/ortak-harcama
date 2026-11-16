import uuid
from datetime import datetime

from sqlalchemy import JSON, DateTime, Enum, ForeignKey, Integer
from sqlalchemy.orm import Mapped, mapped_column

from app.models.base import Base, Timestamps, UUIDPk
from app.models.enums import OcrEngine


class Receipt(UUIDPk, Timestamps, Base):
    __tablename__ = "receipts"

    uploader_id: Mapped[uuid.UUID] = mapped_column(ForeignKey("users.id"))
    engine: Mapped[OcrEngine] = mapped_column(Enum(OcrEngine, name="ocr_engine"))
    # OCR'ın ürettiği satırlar + kutu koordinatları (ayrıştırma cihazda yapılır)
    raw_lines: Mapped[list | None] = mapped_column(JSON, nullable=True)
    parse_ms: Mapped[int | None] = mapped_column(Integer, nullable=True)
    # KVKK: görüntü işlendikten sonra silinir, silinme zamanı kaydedilir
    image_deleted_at: Mapped[datetime | None] = mapped_column(
        DateTime(timezone=True), nullable=True
    )
