"""Grup üyeliği denetimi — OWASP A01 (Broken Access Control).

Gruba ait HER uç nokta önce `require_membership` çağırmalıdır. Üye olmayan
kullanıcıya 403 yerine 404 dönülür; böylece grubun var olup olmadığı da sızmaz.
"""

import uuid

from fastapi import HTTPException, status
from sqlalchemy import select
from sqlalchemy.orm import Session

from app.models import GroupMember, User

GROUP_NOT_FOUND = "Grup bulunamadı"


def require_membership(db: Session, group_id: uuid.UUID, user_id: uuid.UUID) -> GroupMember:
    member = db.get(GroupMember, (group_id, user_id))
    if member is None:
        raise HTTPException(status.HTTP_404_NOT_FOUND, GROUP_NOT_FOUND)
    return member


def member_names(db: Session, group_id: uuid.UUID) -> dict[uuid.UUID, str]:
    rows = db.execute(
        select(User.id, User.name)
        .join(GroupMember, GroupMember.user_id == User.id)
        .where(GroupMember.group_id == group_id)
    ).all()
    return dict(rows)
