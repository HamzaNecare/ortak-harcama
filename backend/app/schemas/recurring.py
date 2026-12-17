import uuid
from datetime import date
from typing import Annotated, Literal, Self

from pydantic import BaseModel, Field, model_validator

from app.models.enums import ExpenseCategory, SplitType
from app.schemas.expense import MAX_KURUS, AssigneeOut, PersonRef, ShareIn, Title, no_duplicates


class RecurringCreate(BaseModel):
    """Her ay eklenecek harcama. Ürün bazında bölüşme düzenli olamaz."""

    title: Title
    payer_id: uuid.UUID
    category: ExpenseCategory = ExpenseCategory.OTHER
    split_type: Literal[SplitType.EQUAL, SplitType.RATIO]
    amount_kurus: Annotated[int, Field(gt=0, le=MAX_KURUS)]
    participants: list[ShareIn] = Field(min_length=1, max_length=50)
    day_of_month: Annotated[int, Field(ge=1, le=31)]

    @model_validator(mode="after")
    def _check(self) -> Self:
        no_duplicates(self.participants, "Katılımcılar")
        return self


class RecurringOut(BaseModel):
    id: uuid.UUID
    title: str
    category: ExpenseCategory
    split_type: SplitType
    amount_kurus: int
    my_share_kurus: int
    payer: PersonRef
    created_by: PersonRef
    participants: list[AssigneeOut]
    day_of_month: int
    next_on: date
