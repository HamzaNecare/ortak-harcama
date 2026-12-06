"""Ödeme akışı — mükerrer ödemeye karşı korumalı.

Literatürdeki ilkeler (öneri formu, Bölüm 7):
- İdempotentlik anahtarı (Jena ve Dalal, 2025): aynı girişimin tekrarı yeni kayıt AÇMAZ,
  önceki sonucu döndürür. Anahtar kullanıcıya özeldir: UNIQUE(from_user, idempotency_key).
  Aynı anahtar FARKLI bir istekle gelirse reddedilir (istek özeti karşılaştırılır).
- Saga (Garcia-Molina ve Salem, 1987): ödeme önce BEKLEMEDE olarak kalıcı yazılır, sonra
  sağlayıcıya iletilir; sonuç bildirimi gelince BAŞARILI/BAŞARISIZ olur.
- ACID: "başarılı" işareti ile borcun kapanması aynı veritabanı işlemindedir (bakiyeler
  yalnızca başarılı ödemelerden hesaplandığı için aynı commit ile kapanır).
- Eşzamanlılık: aynı kişinin aynı gruptaki ödeme açma istekleri PostgreSQL advisory
  lock ile sıraya sokulur; böylece farklı anahtarlarla bile iki bekleyen ödeme oluşamaz.
- Tutar ve alıcı istemciden alınmaz; sunucudaki sadeleştirilmiş borç planından doğrulanır.
"""

import hashlib
import uuid
from datetime import UTC, datetime, timedelta

from sqlalchemy import func, select, update
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.core.config import get_settings
from app.models import Payment, PaymentEvent
from app.models.enums import PaymentStatus
from app.payments.provider import PaymentProvider, ProviderEvent, SimulatedBank
from app.services.ledger import load_ledger
from app.services.settle import net_balances, simplify


class PaymentError(Exception):
    def __init__(self, status_code: int, message: str, payment: Payment | None = None):
        super().__init__(message)
        self.status_code = status_code
        self.message = message
        self.payment = payment


TIMEOUT_REASON = "Zaman aşımı: banka onayı gelmedi"


def request_hash(group_id: uuid.UUID, to_user: uuid.UUID, amount_kurus: int | None) -> str:
    raw = f"{group_id}|{to_user}|{amount_kurus}".encode()
    return hashlib.sha256(raw).hexdigest()


def _lock_id(group_id: uuid.UUID, payer_id: uuid.UUID) -> int:
    digest = hashlib.sha256(f"pay|{group_id}|{payer_id}".encode()).digest()
    return int.from_bytes(digest[:8], "big", signed=True)


def expire_stale(db: Session, group_id: uuid.UUID | None = None) -> None:
    """Süresi içinde sonuç gelmeyen BEKLEMEDE ödemeleri BAŞARISIZ yapar (borç açık kalır)."""
    cutoff = datetime.now(UTC) - timedelta(minutes=get_settings().payment_pending_minutes)
    stmt = (
        update(Payment)
        .where(Payment.status == PaymentStatus.PENDING, Payment.created_at < cutoff)
        .values(status=PaymentStatus.FAILED, failure_reason=TIMEOUT_REASON)
    )
    if group_id is not None:
        stmt = stmt.where(Payment.group_id == group_id)
    db.execute(stmt)


def owed_to(db: Session, group_id: uuid.UUID, payer: uuid.UUID, receiver: uuid.UUID) -> int:
    """Sadeleştirilmiş plana göre `payer`'ın `receiver`'a ödemesi gereken tutar."""
    ledger = load_ledger(db, group_id)
    for t in simplify(net_balances(ledger.expenses, ledger.payments)):
        if t.debtor == payer and t.creditor == receiver:
            return t.amount
    return 0


def _existing(db: Session, payer: uuid.UUID, key: str) -> Payment | None:
    return db.scalar(
        select(Payment).where(Payment.from_user == payer, Payment.idempotency_key == key)
    )


def _replay(existing: Payment, rhash: str) -> tuple[Payment, bool]:
    if existing.request_hash != rhash:
        raise PaymentError(
            422, "Bu idempotentlik anahtarı farklı bir ödeme isteği için kullanılmış"
        )
    return existing, False


def create_payment(
    db: Session,
    provider: PaymentProvider,
    *,
    group_id: uuid.UUID,
    payer: uuid.UUID,
    receiver: uuid.UUID,
    amount_kurus: int | None,
    key: str,
) -> tuple[Payment, bool]:
    """(ödeme, yeni_mi). Aynı anahtarla tekrar → (önceki ödeme, False)."""
    rhash = request_hash(group_id, receiver, amount_kurus)
    if (existing := _existing(db, payer, key)) is not None:
        return _replay(existing, rhash)

    # Aynı kişinin bu gruptaki ödeme açma işlemleri sırayla yürür (işlem sonunda kilit kalkar)
    db.execute(select(func.pg_advisory_xact_lock(_lock_id(group_id, payer))))
    if (existing := _existing(db, payer, key)) is not None:  # kilidi beklerken yazılmış olabilir
        db.rollback()
        return _replay(existing, rhash)

    expire_stale(db, group_id)
    pending = db.scalar(
        select(Payment).where(
            Payment.group_id == group_id,
            Payment.from_user == payer,
            Payment.status == PaymentStatus.PENDING,
        )
    )
    if pending is not None:
        db.rollback()
        raise PaymentError(
            409, "Sonucu beklenen bir ödemen var; önce onu tamamla", payment=pending
        )

    if payer == receiver:
        raise PaymentError(422, "Kendine ödeme yapamazsın")
    owed = owed_to(db, group_id, payer, receiver)
    if owed <= 0:
        raise PaymentError(422, "Bu kişiye ödenecek bir borcun yok")
    amount = owed if amount_kurus is None else amount_kurus
    if not 0 < amount <= owed:
        raise PaymentError(422, f"Ödeme tutarı en fazla borcun kadar olabilir ({owed} kuruş)")

    payment = Payment(
        group_id=group_id,
        from_user=payer,
        to_user=receiver,
        amount_kurus=amount,
        status=PaymentStatus.PENDING,
        idempotency_key=key,
        request_hash=rhash,
    )
    db.add(payment)
    try:
        db.commit()  # saga 1. adım: BEKLEMEDE kaydı kalıcı
    except IntegrityError:  # kilide rağmen aynı anahtar (farklı grup) yarışı
        db.rollback()
        existing = _existing(db, payer, key)
        if existing is None:
            raise
        return _replay(existing, rhash)

    try:  # saga 2. adım: sağlayıcıya ilet
        payment.provider_ref = provider.initiate(payment_id=payment.id, amount_kurus=amount)
    except Exception:
        payment.status = PaymentStatus.FAILED
        payment.failure_reason = "Ödeme sağlayıcısına ulaşılamadı"
    db.commit()
    return payment, True


def process_event(db: Session, event: ProviderEvent, payload: dict | None = None) -> Payment:
    """Sağlayıcı bildirimi. Aynı bildirim birden çok kez gelse de yalnızca bir kez işlenir;
    nihai duruma ulaşmış ödeme bir daha değişmez."""
    payment = db.scalar(
        select(Payment).where(Payment.provider_ref == event.provider_ref).with_for_update()
    )
    if payment is None:
        raise PaymentError(404, "Ödeme bulunamadı")
    payment_id = payment.id

    db.add(
        PaymentEvent(
            payment_id=payment_id,
            provider_event_id=event.event_id,
            type=event.status.value,
            payload=payload,
        )
    )
    try:
        db.flush()
    except IntegrityError:  # aynı bildirim daha önce işlendi
        db.rollback()
        return db.get(Payment, payment_id)

    if payment.status is PaymentStatus.PENDING:
        payment.status = event.status
        payment.failure_reason = event.reason if event.status is PaymentStatus.FAILED else None
    db.commit()  # BAŞARILI işareti ve borcun kapanması aynı işlemde
    return payment


def simulate_bank_decision(
    db: Session, provider: PaymentProvider, payment: Payment, approve: bool
) -> Payment:
    """Simüle banka ekranındaki karar → imzalı bildirim → normal bildirim işleme yolu."""
    if not isinstance(provider, SimulatedBank):
        raise PaymentError(400, "Bu sağlayıcıda simüle banka kararı kullanılamaz")
    if payment.status is not PaymentStatus.PENDING or payment.provider_ref is None:
        return payment  # zaten sonuçlanmış: tekrar dokunmak sonucu değiştirmez
    body, signature = provider.decide(payment.provider_ref, approve)
    event = provider.parse_callback(body, signature)
    return process_event(db, event, payload={"source": "simulated-bank", "approve": approve})
