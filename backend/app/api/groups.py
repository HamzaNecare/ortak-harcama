import secrets
import uuid

from fastapi import APIRouter, HTTPException, status
from sqlalchemy import func, select
from sqlalchemy.exc import IntegrityError
from sqlalchemy.orm import Session

from app.api.deps import CurrentUser
from app.core.db import DbSession
from app.core.ratelimit import limiter
from app.models import Group, GroupMember, User
from app.models.enums import MemberRole
from app.schemas.group import GroupCreate, GroupDetail, GroupSummary, JoinIn, MemberOut
from app.services.ledger import my_net_by_group
from app.services.membership import require_membership

router = APIRouter(prefix="/groups", tags=["gruplar"])

# Karıştırılabilecek karakterler (0/O, 1/I/L) yok: 32^8 ≈ 1,1 trilyon olasılık
_CODE_ALPHABET = "ABCDEFGHJKMNPQRSTUVWXYZ23456789"
_CODE_LENGTH = 8


def _new_invite_code(db: Session) -> str:
    for _ in range(5):
        code = "".join(secrets.choice(_CODE_ALPHABET) for _ in range(_CODE_LENGTH))
        if db.scalar(select(Group.id).where(Group.invite_code == code)) is None:
            return code
    raise RuntimeError("Davet kodu üretilemedi")


def _detail(db: Session, group: Group) -> GroupDetail:
    rows = db.execute(
        select(GroupMember, User.name)
        .join(User, User.id == GroupMember.user_id)
        .where(GroupMember.group_id == group.id)
        .order_by(GroupMember.joined_at, User.name)
    ).all()
    return GroupDetail(
        id=group.id,
        name=group.name,
        invite_code=group.invite_code,
        created_at=group.created_at,
        members=[
            MemberOut(user_id=m.user_id, name=name, role=m.role, joined_at=m.joined_at)
            for m, name in rows
        ],
    )


@router.post("", status_code=status.HTTP_201_CREATED)
def create_group(body: GroupCreate, user: CurrentUser, db: DbSession) -> GroupDetail:
    group = Group(name=body.name, invite_code=_new_invite_code(db), created_by=user.id)
    db.add(group)
    db.flush()  # group.id atanır
    db.add(GroupMember(group_id=group.id, user_id=user.id, role=MemberRole.OWNER))
    db.commit()
    return _detail(db, group)


@router.get("")
def list_groups(user: CurrentUser, db: DbSession) -> list[GroupSummary]:
    counts = (
        select(GroupMember.group_id, func.count().label("n"))
        .group_by(GroupMember.group_id)
        .subquery()
    )
    rows = db.execute(
        select(Group, GroupMember.role, counts.c.n)
        .join(GroupMember, GroupMember.group_id == Group.id)
        .join(counts, counts.c.group_id == Group.id)
        .where(GroupMember.user_id == user.id)
        .order_by(Group.created_at.desc(), Group.name)
    ).all()
    nets = my_net_by_group(db, user.id, [g.id for g, _, _ in rows])
    return [
        GroupSummary(
            id=g.id,
            name=g.name,
            member_count=n,
            my_role=role,
            my_net_kurus=nets[g.id],
            created_at=g.created_at,
        )
        for g, role, n in rows
    ]


@router.get("/{group_id}")
def get_group(group_id: uuid.UUID, user: CurrentUser, db: DbSession) -> GroupDetail:
    require_membership(db, group_id, user.id)
    return _detail(db, db.get(Group, group_id))


@router.post("/join")
def join_group(body: JoinIn, user: CurrentUser, db: DbSession) -> GroupDetail:
    """Davet koduyla katılma. Zaten üyeyse hata vermez (idempotent)."""
    limiter.hit("join-user", str(user.id))  # davet kodu tahminine karşı
    group = db.scalar(select(Group).where(Group.invite_code == body.invite_code))
    if group is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, "Davet kodu geçersiz")

    if db.get(GroupMember, (group.id, user.id)) is None:
        db.add(GroupMember(group_id=group.id, user_id=user.id, role=MemberRole.MEMBER))
        try:
            db.commit()
        except IntegrityError:  # aynı anda iki kez katılma isteği
            db.rollback()
    return _detail(db, group)
