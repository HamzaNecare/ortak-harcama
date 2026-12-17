import uuid

from fastapi import APIRouter, HTTPException, Response, status
from sqlalchemy import func, select
from sqlalchemy.orm import Session

from app.api.deps import CurrentUser
from app.core.clock import today
from app.core.db import DbSession
from app.models import RecurringExpense, RecurringParticipant, User
from app.models.enums import MemberRole
from app.schemas.expense import AssigneeOut, PersonRef
from app.schemas.recurring import RecurringCreate, RecurringOut
from app.services.membership import member_names, require_membership
from app.services.recurring import add_due_expenses, first_due, shares_of

router = APIRouter(prefix="/groups/{group_id}/recurring", tags=["düzenli harcamalar"])

MAX_PER_GROUP = 50  # her ay kendiliğinden yazılan kayıt sayısı sınırsız büyümesin


def _out(db: Session, rules: list[RecurringExpense], me: uuid.UUID) -> list[RecurringOut]:
    people: dict[uuid.UUID, list[tuple[uuid.UUID, str, int]]] = {r.id: [] for r in rules}
    for rule_id, uid, name, weight in db.execute(
        select(RecurringParticipant.recurring_id, User.id, User.name, RecurringParticipant.weight)
        .join(User, User.id == RecurringParticipant.user_id)
        .where(RecurringParticipant.recurring_id.in_(people))
        .order_by(User.name)
    ):
        people[rule_id].append((uid, name, weight))
    others = {r.payer_id for r in rules} | {r.created_by for r in rules}
    names = dict(db.execute(select(User.id, User.name).where(User.id.in_(others))).all())

    return [
        RecurringOut(
            id=r.id,
            title=r.title,
            category=r.category,
            split_type=r.split_type,
            amount_kurus=r.amount_kurus,
            my_share_kurus=shares_of(
                r.split_type, r.amount_kurus, {uid: w for uid, _, w in people[r.id]}
            ).get(me, 0),
            payer=PersonRef(user_id=r.payer_id, name=names[r.payer_id]),
            created_by=PersonRef(user_id=r.created_by, name=names[r.created_by]),
            participants=[
                AssigneeOut(user_id=uid, name=name, weight=w) for uid, name, w in people[r.id]
            ],
            day_of_month=r.day_of_month,
            next_on=r.next_on,
        )
        for r in rules
    ]


@router.post("", status_code=status.HTTP_201_CREATED)
def create_recurring(
    group_id: uuid.UUID, body: RecurringCreate, user: CurrentUser, db: DbSession
) -> RecurringOut:
    """Kuralı kaydeder. Seçilen gün bugünse ilk harcama da aynı işlemde eklenir."""
    require_membership(db, group_id, user.id)
    referenced = {body.payer_id} | {p.user_id for p in body.participants}
    if not referenced <= member_names(db, group_id).keys():
        raise HTTPException(
            status.HTTP_422_UNPROCESSABLE_CONTENT, "Grup üyesi olmayan bir kişi seçildi"
        )
    count = db.scalar(
        select(func.count())
        .select_from(RecurringExpense)
        .where(RecurringExpense.group_id == group_id)
    )
    if count >= MAX_PER_GROUP:
        raise HTTPException(
            status.HTTP_409_CONFLICT,
            f"Bir grupta en fazla {MAX_PER_GROUP} düzenli harcama olabilir",
        )

    now = today()
    rule = RecurringExpense(
        group_id=group_id,
        payer_id=body.payer_id,
        created_by=user.id,
        title=body.title,
        category=body.category,
        amount_kurus=body.amount_kurus,
        split_type=body.split_type,
        day_of_month=body.day_of_month,
        next_on=first_due(body.day_of_month, now),
    )
    db.add(rule)
    db.flush()
    db.add_all(
        RecurringParticipant(recurring_id=rule.id, user_id=p.user_id, weight=p.weight)
        for p in body.participants
    )
    db.flush()
    add_due_expenses(db, rule, now)
    db.commit()
    return _out(db, [rule], user.id)[0]


@router.get("")
def list_recurring(group_id: uuid.UUID, user: CurrentUser, db: DbSession) -> list[RecurringOut]:
    require_membership(db, group_id, user.id)
    rules = db.scalars(
        select(RecurringExpense)
        .where(RecurringExpense.group_id == group_id)
        .order_by(RecurringExpense.next_on, RecurringExpense.title)
    ).all()
    return _out(db, list(rules), user.id)


@router.delete("/{recurring_id}", status_code=status.HTTP_204_NO_CONTENT)
def stop_recurring(
    group_id: uuid.UUID, recurring_id: uuid.UUID, user: CurrentUser, db: DbSession
) -> Response:
    """Kuralı durdurur; önceden eklenmiş harcamalar kalır."""
    membership = require_membership(db, group_id, user.id)
    rule = db.get(RecurringExpense, recurring_id)
    if rule is None or rule.group_id != group_id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Düzenli harcama bulunamadı")
    if rule.created_by != user.id and membership.role is not MemberRole.OWNER:
        raise HTTPException(
            status.HTTP_403_FORBIDDEN,
            "Bu düzenli harcamayı yalnızca ekleyen kişi veya grup kurucusu durdurabilir",
        )
    db.delete(rule)
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
