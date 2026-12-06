"""Ödeme sağlayıcısı arayüzü ve SİMÜLE banka.

Gerçek para transferi (ödeme emri başlatma hizmeti) 6493 sayılı Kanun kapsamında TCMB
izni gerektirir. Bu projede ödeme adımı simülasyondur; `PaymentProvider` arayüzü sayesinde
ileride lisanslı bir sağlayıcının (ör. açık bankacılık GEÇİT üzerinden ÖHS) API'siyle
değiştirilebilir. Akış, gerçek sağlayıcılardaki gibidir:

  1. initiate()       → sağlayıcı bir referans döndürür; ödeme BEKLEMEDE
  2. kullanıcı bankada onaylar/reddeder (burada: simüle banka ekranı)
  3. sağlayıcı sunucuya İMZALI bir bildirim (webhook) gönderir → parse_callback()
"""

import hashlib
import hmac
import json
import uuid
from abc import ABC, abstractmethod
from dataclasses import dataclass

from app.models.enums import PaymentStatus


class InvalidSignature(Exception):
    """Bildirim imzası doğrulanamadı — sahte bildirim olabilir."""


@dataclass(frozen=True)
class ProviderEvent:
    event_id: str  # sağlayıcının bildirime verdiği tekil kimlik (tekrar gelirse yok sayılır)
    provider_ref: str
    status: PaymentStatus  # SUCCEEDED / FAILED
    reason: str | None = None


class PaymentProvider(ABC):
    name: str

    @abstractmethod
    def initiate(self, *, payment_id: uuid.UUID, amount_kurus: int) -> str:
        """Ödemeyi sağlayıcıda başlatır; sağlayıcı referansını döndürür."""

    @abstractmethod
    def parse_callback(self, body: bytes, signature: str | None) -> ProviderEvent:
        """İmzayı doğrular ve bildirimi çözer. Geçersizse InvalidSignature."""


class SimulatedBank(PaymentProvider):
    """SİMÜLASYON — gerçek para hareketi yoktur."""

    name = "SIMULATED"

    def __init__(self, secret: str) -> None:
        self._secret = secret.encode()

    def sign(self, body: bytes) -> str:
        return hmac.new(self._secret, body, hashlib.sha256).hexdigest()

    def initiate(self, *, payment_id: uuid.UUID, amount_kurus: int) -> str:
        return f"SIM-{uuid.uuid4().hex[:20].upper()}"

    def decide(self, provider_ref: str, approve: bool) -> tuple[bytes, str]:
        """Kullanıcının bankadaki kararı → bankanın göndereceği imzalı bildirim (gövde, imza)."""
        event = {
            "event_id": f"EVT-{uuid.uuid4().hex}",
            "provider_ref": provider_ref,
            "status": PaymentStatus.SUCCEEDED if approve else PaymentStatus.FAILED,
            "reason": None if approve else "Kullanıcı bankada ödemeyi onaylamadı",
        }
        body = json.dumps(event).encode()
        return body, self.sign(body)

    def parse_callback(self, body: bytes, signature: str | None) -> ProviderEvent:
        if not signature or not hmac.compare_digest(self.sign(body), signature):
            raise InvalidSignature
        data = json.loads(body)
        status = PaymentStatus(data["status"])
        if status is PaymentStatus.PENDING:
            raise ValueError("Bildirim nihai bir durum içermeli")
        return ProviderEvent(
            event_id=str(data["event_id"]),
            provider_ref=str(data["provider_ref"]),
            status=status,
            reason=data.get("reason"),
        )
