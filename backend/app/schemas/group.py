import uuid
from datetime import datetime
from typing import Annotated

from pydantic import BaseModel, StringConstraints

from app.models.enums import MemberRole

GroupName = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=100)]
InviteCode = Annotated[
    str, StringConstraints(strip_whitespace=True, to_upper=True, min_length=4, max_length=16)
]


class GroupCreate(BaseModel):
    name: GroupName


class JoinIn(BaseModel):
    invite_code: InviteCode


class MemberOut(BaseModel):
    user_id: uuid.UUID
    name: str
    role: MemberRole
    joined_at: datetime


class GroupSummary(BaseModel):
    id: uuid.UUID
    name: str
    member_count: int
    my_role: MemberRole
    my_net_kurus: int  # pozitif: alacaklı, negatif: borçlu
    created_at: datetime


class GroupDetail(BaseModel):
    id: uuid.UUID
    name: str
    invite_code: str
    created_at: datetime
    members: list[MemberOut]
