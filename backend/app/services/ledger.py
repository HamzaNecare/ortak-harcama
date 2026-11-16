"""Bir grubun harcama ve ödeme kayıtlarını bakiye hesabı için veritabanından okur."""

import uuid
from collections import defaultdict
from dataclasses import dataclass

from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.models import Expense, ExpenseShare, Payment
from app.models.enums import PaymentStatus


@dataclass
class Ledger:
    expenses: list[tuple[uuid.UUID, dict[uuid.UUID, int]]]  # (ödeyen, kişi → pay)
    payments: list[tuple[uuid.UUID, uuid.UUID, int]]  # (gönderen, alan, tutar) — yalnızca başarılı


def load_ledger(db: Session, group_id: uuid.UUID) -> Ledger:
    shares: dict[uuid.UUID, dict[uuid.UUID, int]] = defaultdict(dict)
    payer_of: dict[uuid.UUID, uuid.UUID] = {}
    rows = db.execute(
        select(Expense.id, Expense.payer_id, ExpenseShare.user_id, ExpenseShare.share_kurus)
        .join(ExpenseShare, ExpenseShare.expense_id == Expense.id)
        .where(Expense.group_id == group_id)
    )
    for expense_id, payer_id, user_id, share in rows:
        payer_of[expense_id] = payer_id
        shares[expense_id][user_id] = share

    payments = db.execute(
        select(Payment.from_user, Payment.to_user, Payment.amount_kurus).where(
            Payment.group_id == group_id, Payment.status == PaymentStatus.SUCCEEDED
        )
    ).all()
    return Ledger(
        expenses=[(payer_of[eid], s) for eid, s in shares.items()],
        payments=[tuple(p) for p in payments],
    )


def my_net_by_group(
    db: Session, user_id: uuid.UUID, group_ids: list[uuid.UUID]
) -> dict[uuid.UUID, int]:
    """Kullanıcının birden çok gruptaki net bakiyesi (grup listesi ekranı için, 4 sorgu)."""
    net: dict[uuid.UUID, int] = dict.fromkeys(group_ids, 0)
    if not group_ids:
        return net

    def add(rows, sign: int) -> None:
        for gid, amount in rows:
            net[gid] += sign * int(amount or 0)

    add(
        db.execute(
            select(Expense.group_id, func.sum(Expense.total_kurus))
            .where(Expense.payer_id == user_id, Expense.group_id.in_(group_ids))
            .group_by(Expense.group_id)
        ),
        +1,
    )
    add(
        db.execute(
            select(Expense.group_id, func.sum(ExpenseShare.share_kurus))
            .join(ExpenseShare, ExpenseShare.expense_id == Expense.id)
            .where(ExpenseShare.user_id == user_id, Expense.group_id.in_(group_ids))
            .group_by(Expense.group_id)
        ),
        -1,
    )
    succeeded = Payment.status == PaymentStatus.SUCCEEDED
    add(
        db.execute(
            select(Payment.group_id, func.sum(Payment.amount_kurus))
            .where(Payment.from_user == user_id, succeeded, Payment.group_id.in_(group_ids))
            .group_by(Payment.group_id)
        ),
        +1,
    )
    add(
        db.execute(
            select(Payment.group_id, func.sum(Payment.amount_kurus))
            .where(Payment.to_user == user_id, succeeded, Payment.group_id.in_(group_ids))
            .group_by(Payment.group_id)
        ),
        -1,
    )
    return net
