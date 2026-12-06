import json
import uuid
from typing import Annotated

from fastapi import APIRouter, Depends, Header, HTTPException, Request, Response, status
from sqlalchemy import select

from app.api.deps import CurrentUser
from app.core.db import DbSession
from app.core.ratelimit import limiter
from app.models import Payment, User
from app.payments import get_provider
from app.payments.provider import InvalidSignature, PaymentProvider
from app.schemas.expense import PersonRef
from app.schemas.payment import BankDecision, PaymentCreate, PaymentOut
from app.services.membership import require_membership
from app.services.payments import (
    PaymentError,
    create_payment,
    expire_stale,
    process_event,
    simulate_bank_decision,
)

router = APIRouter(tags=["ödemeler (simülasyon)"])
Provider = Annotated[PaymentProvider, Depends(get_provider)]
IdempotencyKey = Annotated[
    str,
    Header(
        alias="Idempotency-Key",
        min_length=8,
        max_length=64,
        pattern=r"^[A-Za-z0-9_\-]+$",
        description="Her ödeme GİRİŞİMİ için bir kez üretilir; tekrarlarda aynısı gönderilir.",
    ),
]


def _out(db, p: Payment) -> PaymentOut:
    names = dict(
        db.execute(select(User.id, User.name).where(User.id.in_([p.from_user, p.to_user]))).all()
    )
    return PaymentOut(
        id=p.id,
        group_id=p.group_id,
        debtor=PersonRef(user_id=p.from_user, name=names.get(p.from_user, "?")),
        creditor=PersonRef(user_id=p.to_user, name=names.get(p.to_user, "?")),
        amount_kurus=p.amount_kurus,
        status=p.status,
        failure_reason=p.failure_reason,
        provider_ref=p.provider_ref,
        created_at=p.created_at,
        updated_at=p.updated_at,
    )


def _http(db, e: PaymentError) -> HTTPException:
    db.rollback()
    detail: dict | str = e.message
    if e.payment is not None:  # ör. bekleyen ödeme: istemci onu gösterebilsin
        detail = {"message": e.message, "payment_id": str(e.payment.id)}
    return HTTPException(e.status_code, detail)


def _get_payment(db, group_id: uuid.UUID, payment_id: uuid.UUID) -> Payment:
    payment = db.get(Payment, payment_id)
    if payment is None or payment.group_id != group_id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Ödeme bulunamadı")
    return payment


@router.post("/groups/{group_id}/payments", status_code=status.HTTP_201_CREATED)
def start_payment(
    group_id: uuid.UUID,
    body: PaymentCreate,
    key: IdempotencyKey,
    user: CurrentUser,
    db: DbSession,
    provider: Provider,
    response: Response,
) -> PaymentOut:
    """Borç kapatma ödemesini başlatır (SİMÜLASYON). Aynı anahtarla tekrar → aynı ödeme, 200."""
    limiter.hit("payment-user", str(user.id))
    require_membership(db, group_id, user.id)
    require_membership(db, group_id, body.to_user_id)
    try:
        payment, created = create_payment(
            db,
            provider,
            group_id=group_id,
            payer=user.id,
            receiver=body.to_user_id,
            amount_kurus=body.amount_kurus,
            key=key,
        )
    except PaymentError as e:
        raise _http(db, e) from None
    if not created:
        response.status_code = status.HTTP_200_OK
    return _out(db, payment)


@router.get("/groups/{group_id}/payments")
def list_payments(group_id: uuid.UUID, user: CurrentUser, db: DbSession) -> list[PaymentOut]:
    require_membership(db, group_id, user.id)
    expire_stale(db, group_id)
    db.commit()
    payments = db.scalars(
        select(Payment)
        .where(Payment.group_id == group_id)
        .order_by(Payment.created_at.desc(), Payment.id)
    ).all()
    return [_out(db, p) for p in payments]


@router.get("/groups/{group_id}/payments/{payment_id}")
def get_payment(
    group_id: uuid.UUID, payment_id: uuid.UUID, user: CurrentUser, db: DbSession
) -> PaymentOut:
    """Uygulama arka plandan dönünce bekleyen ödemenin durumunu buradan sorgular."""
    require_membership(db, group_id, user.id)
    expire_stale(db, group_id)
    db.commit()
    return _out(db, _get_payment(db, group_id, payment_id))


@router.post("/groups/{group_id}/payments/{payment_id}/simulated-bank")
def simulated_bank(
    group_id: uuid.UUID,
    payment_id: uuid.UUID,
    body: BankDecision,
    user: CurrentUser,
    db: DbSession,
    provider: Provider,
) -> PaymentOut:
    """SİMÜLE BANKA: kullanıcının bankasında ödemeyi onaylaması/reddetmesi.
    Gerçek bir sağlayıcıda bu adım bankanın kendi uygulamasında olur."""
    require_membership(db, group_id, user.id)
    payment = _get_payment(db, group_id, payment_id)
    if payment.from_user != user.id:
        raise HTTPException(status.HTTP_403_FORBIDDEN, "Yalnızca ödemeyi yapan kişi onaylayabilir")
    try:
        payment = simulate_bank_decision(db, provider, payment, body.approve)
    except PaymentError as e:
        raise _http(db, e) from None
    return _out(db, payment)


@router.post("/payments/callback", status_code=status.HTTP_200_OK)
async def provider_callback(
    request: Request,
    db: DbSession,
    provider: Provider,
    signature: Annotated[str | None, Header(alias="X-Signature")] = None,
) -> dict:
    """Ödeme sağlayıcısının sunucuya gönderdiği imzalı sonuç bildirimi (webhook)."""
    body = await request.body()
    try:
        event = provider.parse_callback(body, signature)
    except InvalidSignature:
        raise HTTPException(status.HTTP_401_UNAUTHORIZED, "Geçersiz imza") from None
    except (ValueError, KeyError, json.JSONDecodeError):
        raise HTTPException(status.HTTP_400_BAD_REQUEST, "Geçersiz bildirim") from None
    try:
        payment = process_event(db, event, payload=json.loads(body))
    except PaymentError as e:
        raise _http(db, e) from None
    return {"payment_id": str(payment.id), "status": payment.status}
