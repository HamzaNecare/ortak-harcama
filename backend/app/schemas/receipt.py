from pydantic import BaseModel, Field

from app.schemas.expense import Kurus


class AiReceiptStatus(BaseModel):
    enabled: bool


class ReceiptItemDraft(BaseModel):
    name: str
    qty: float = Field(gt=0)
    unit_price_kurus: Kurus
    line_total_kurus: Kurus
    # Cihazdaki ayrıştırıcıyla aynı anlam: 0,9 altı düzeltme ekranında vurgulanır
    confidence: float = Field(ge=0, le=1)


class ReceiptDraft(BaseModel):
    """Yapay zekânın okuduğu fiş — kullanıcı onayına sunulan TASLAK, kesin kayıt değil."""

    merchant: str | None
    items: list[ReceiptItemDraft]
    total_kurus: Kurus | None
    discount_kurus: Kurus
    service_kurus: Kurus
    model: str
    elapsed_ms: int
