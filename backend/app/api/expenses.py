import uuid

from fastapi import APIRouter, HTTPException, Response, status
from sqlalchemy import and_, delete, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session, aliased

from app.api.deps import CurrentUser
from app.core.clock import today
from app.core.db import DbSession
from app.models import (
    Expense,
    ExpenseItem,
    ExpenseShare,
    ItemAssignment,
    User,
)
from app.models.enums import MemberRole, SplitType
from app.schemas.expense import (
    AssigneeOut,
    ExpenseCreate,
    ExpenseDetail,
    ExpenseSummary,
    ItemOut,
    PersonRef,
    ShareOut,
)
from app.services.membership import member_names, require_membership
from app.services.split import Item, SplitError, split_equal, split_itemized, split_ratio

router = APIRouter(prefix="/groups/{group_id}/expenses", tags=["harcamalar"])

_EXPENSE_NOT_FOUND = "Harcama bulunamadı"


def _compute_shares(body: ExpenseCreate) -> tuple[int, dict[uuid.UUID, int]]:
    """(toplam, kişi → pay). Geçersiz girdide SplitError."""
    match body.split_type:
        case SplitType.EQUAL:
            shares = split_equal(body.amount_kurus, [p.user_id for p in body.participants])
            return body.amount_kurus, shares
        case SplitType.RATIO:
            weights = {p.user_id: p.weight for p in body.participants}
            return body.amount_kurus, split_ratio(body.amount_kurus, weights)
        case SplitType.ITEMIZED:
            items = [
                Item(i.line_total_kurus, {a.user_id: a.weight for a in i.assignees})
                for i in body.items
            ]
            shares = split_itemized(items, body.discount_kurus, body.service_kurus)
            subtotal = sum(i.line_total_kurus for i in body.items)
            return subtotal - body.discount_kurus + body.service_kurus, shares
    raise AssertionError(body.split_type)


def _get_expense(
    db: Session, group_id: uuid.UUID, expense_id: uuid.UUID, *, lock: bool = False
) -> Expense:
    expense = db.get(Expense, expense_id, with_for_update=lock, populate_existing=lock)
    if expense is None or expense.group_id != group_id:
        raise HTTPException(status.HTTP_404_NOT_FOUND, _EXPENSE_NOT_FOUND)
    return expense


def _get_own_expense(
    db: Session, group_id: uuid.UUID, expense_id: uuid.UUID, user_id: uuid.UUID, verb: str
) -> Expense:
    """Değiştirmek için kilitlenmiş harcama; yalnızca ekleyen kişi ya da grup kurucusu alabilir."""
    membership = require_membership(db, group_id, user_id)
    expense = _get_expense(db, group_id, expense_id, lock=True)
    if expense.created_by != user_id and membership.role is not MemberRole.OWNER:
        raise HTTPException(
            status.HTTP_403_FORBIDDEN,
            f"Bu harcamayı yalnızca ekleyen kişi veya grup kurucusu {verb}",
        )
    return expense


def _detail(db: Session, expense: Expense) -> ExpenseDetail:
    names = member_names(db, expense.group_id)

    def person(uid: uuid.UUID) -> PersonRef:
        # Gruptan ayrılmış biri olabilir; adı yine de kullanıcı tablosundan gelir
        name = names.get(uid) or db.scalar(select(User.name).where(User.id == uid)) or "?"
        return PersonRef(user_id=uid, name=name)

    shares = db.scalars(
        select(ExpenseShare).where(ExpenseShare.expense_id == expense.id)
    ).all()
    items = db.scalars(
        select(ExpenseItem)
        .where(ExpenseItem.expense_id == expense.id)
        .order_by(ExpenseItem.position, ExpenseItem.name)
    ).all()
    assignments: dict[uuid.UUID, list[ItemAssignment]] = {}
    if items:
        for a in db.scalars(
            select(ItemAssignment).where(ItemAssignment.item_id.in_([i.id for i in items]))
        ):
            assignments.setdefault(a.item_id, []).append(a)

    return ExpenseDetail(
        id=expense.id,
        group_id=expense.group_id,
        title=expense.title,
        split_type=expense.split_type,
        category=expense.category,
        spent_on=expense.spent_on,
        total_kurus=expense.total_kurus,
        discount_kurus=expense.discount_kurus,
        service_kurus=expense.service_kurus,
        recurring=expense.recurring_id is not None,
        payer=person(expense.payer_id),
        created_by=person(expense.created_by),
        created_at=expense.created_at,
        shares=sorted(
            (
                ShareOut(**person(s.user_id).model_dump(), share_kurus=s.share_kurus)
                for s in shares
            ),
            key=lambda s: (-s.share_kurus, s.name),
        ),
        items=[
            ItemOut(
                id=i.id,
                name=i.name,
                qty=float(i.qty),
                unit_price_kurus=i.unit_price_kurus,
                line_total_kurus=i.line_total_kurus,
                assignees=[
                    AssigneeOut(**person(a.user_id).model_dump(), weight=a.weight)
                    for a in assignments.get(i.id, [])
                ],
            )
            for i in items
        ],
    )


def _validated_shares(
    db: Session, group_id: uuid.UUID, body: ExpenseCreate
) -> tuple[int, dict[uuid.UUID, int]]:
    """Kişilerin üyeliğini denetler ve payları hesaplar: (toplam, kişi → pay)."""
    referenced = {body.payer_id}
    referenced |= {p.user_id for p in body.participants}
    referenced |= {a.user_id for i in body.items for a in i.assignees}
    if not referenced <= member_names(db, group_id).keys():
        raise HTTPException(
            status.HTTP_422_UNPROCESSABLE_CONTENT, "Grup üyesi olmayan bir kişi seçildi"
        )

    try:
        total, shares = _compute_shares(body)
    except SplitError as e:
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT, str(e)) from None
    if total <= 0:
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT, "Harcama tutarı sıfır olamaz")
    # Temel değişmez — asla ihlal edilmemeli; edilirse kayıt yapılmaz
    if sum(shares.values()) != total:
        raise RuntimeError("Paylar toplamı harcama tutarına eşit değil")
    return total, shares


def _apply(expense: Expense, body: ExpenseCreate, total: int) -> None:
    expense.payer_id = body.payer_id
    expense.title = body.title
    expense.total_kurus = total
    expense.discount_kurus = body.discount_kurus
    expense.service_kurus = body.service_kurus
    expense.split_type = body.split_type
    expense.category = body.category
    if body.spent_on is not None:
        expense.spent_on = body.spent_on


def _add_lines(
    db: Session, expense: Expense, body: ExpenseCreate, shares: dict[uuid.UUID, int]
) -> None:
    """Kalemleri, kimlerin paylaştığını ve nihai payları ekler."""
    for position, item_in in enumerate(body.items):
        qty = round(item_in.qty, 3)
        item = ExpenseItem(
            expense_id=expense.id,
            name=item_in.name,
            qty=qty,
            unit_price_kurus=(
                item_in.unit_price_kurus
                if item_in.unit_price_kurus is not None
                else round(item_in.line_total_kurus / qty)
            ),
            line_total_kurus=item_in.line_total_kurus,
            position=position,
        )
        db.add(item)
        db.flush()
        db.add_all(
            ItemAssignment(item_id=item.id, user_id=a.user_id, weight=a.weight)
            for a in item_in.assignees
        )

    db.add_all(
        ExpenseShare(expense_id=expense.id, user_id=uid, share_kurus=amount)
        for uid, amount in shares.items()
    )


@router.post("", status_code=status.HTTP_201_CREATED)
def create_expense(
    group_id: uuid.UUID, body: ExpenseCreate, user: CurrentUser, db: DbSession
) -> ExpenseDetail:
    require_membership(db, group_id, user.id)
    total, shares = _validated_shares(db, group_id, body)
    expense = Expense(group_id=group_id, created_by=user.id, spent_on=today())
    _apply(expense, body, total)
    db.add(expense)
    db.flush()
    _add_lines(db, expense, body, shares)
    db.commit()
    return _detail(db, expense)


@router.get("")
def list_expenses(group_id: uuid.UUID, user: CurrentUser, db: DbSession) -> list[ExpenseSummary]:
    require_membership(db, group_id, user.id)
    payer = aliased(User)
    my_share = aliased(ExpenseShare)
    rows = db.execute(
        select(Expense, payer.name, my_share.share_kurus)
        .join(payer, payer.id == Expense.payer_id)
        .outerjoin(
            my_share, and_(my_share.expense_id == Expense.id, my_share.user_id == user.id)
        )
        .where(Expense.group_id == group_id)
        .order_by(Expense.spent_on.desc(), Expense.created_at.desc(), Expense.id)
    ).all()
    return [
        ExpenseSummary(
            id=e.id,
            title=e.title,
            split_type=e.split_type,
            category=e.category,
            spent_on=e.spent_on,
            total_kurus=e.total_kurus,
            payer=PersonRef(user_id=e.payer_id, name=payer_name),
            my_share_kurus=share or 0,
            recurring=e.recurring_id is not None,
            created_at=e.created_at,
        )
        for e, payer_name, share in rows
    ]


@router.get("/{expense_id}")
def get_expense(
    group_id: uuid.UUID, expense_id: uuid.UUID, user: CurrentUser, db: DbSession
) -> ExpenseDetail:
    require_membership(db, group_id, user.id)
    return _detail(db, _get_expense(db, group_id, expense_id))


@router.put("/{expense_id}")
def update_expense(
    group_id: uuid.UUID,
    expense_id: uuid.UUID,
    body: ExpenseCreate,
    user: CurrentUser,
    db: DbSession,
) -> ExpenseDetail:
    """Harcamayı bütünüyle değiştirir. Ekleyen kişi ve düzenli harcama bağı aynı kalır.

    Satır kilidi, aynı anda gelen iki düzenlemenin kalemlerini ve paylarını karıştırmasını önler.
    """
    expense = _get_own_expense(db, group_id, expense_id, user.id, "düzenleyebilir")
    total, shares = _validated_shares(db, group_id, body)
    _apply(expense, body, total)
    try:
        db.flush()
    except IntegrityError:  # uq_expenses_recurring_day
        db.rollback()
        raise HTTPException(
            status.HTTP_409_CONFLICT, "Bu düzenli harcamanın seçilen günde zaten bir kaydı var"
        ) from None
    # Kalem atamaları veritabanında CASCADE ile silinir
    db.execute(delete(ExpenseItem).where(ExpenseItem.expense_id == expense.id))
    db.execute(delete(ExpenseShare).where(ExpenseShare.expense_id == expense.id))
    db.expire_all()
    _add_lines(db, expense, body, shares)
    db.commit()
    return _detail(db, expense)


@router.delete("/{expense_id}", status_code=status.HTTP_204_NO_CONTENT)
def delete_expense(
    group_id: uuid.UUID, expense_id: uuid.UUID, user: CurrentUser, db: DbSession
) -> Response:
    expense = _get_own_expense(db, group_id, expense_id, user.id, "silebilir")
    db.delete(expense)  # kalemler, atamalar ve paylar veritabanında CASCADE ile silinir
    db.commit()
    return Response(status_code=status.HTTP_204_NO_CONTENT)
