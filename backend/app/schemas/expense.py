import uuid
from datetime import date, datetime
from typing import Annotated, Self

from pydantic import BaseModel, Field, StringConstraints, model_validator

from app.core.clock import today
from app.models.enums import ExpenseCategory, SplitType

MAX_KURUS = 10**10  # 100 milyon TL — tek harcama için üst sınır
Kurus = Annotated[int, Field(ge=0, le=MAX_KURUS)]
Title = Annotated[str, StringConstraints(strip_whitespace=True, min_length=1, max_length=200)]


class ShareIn(BaseModel):
    """Bölüşmeye katılan kişi. EQUAL'da ağırlık yok sayılır."""

    user_id: uuid.UUID
    weight: int = Field(default=1, ge=1, le=1000)


def no_duplicates(shares: list[ShareIn], where: str) -> None:
    ids = [s.user_id for s in shares]
    if len(ids) != len(set(ids)):
        raise ValueError(f"{where}: aynı kişi birden fazla seçilmiş")


class ItemIn(BaseModel):
    name: Title
    qty: float = Field(default=1, ge=0.001, le=100_000)
    unit_price_kurus: Kurus | None = None
    line_total_kurus: Kurus
    assignees: list[ShareIn] = Field(min_length=1)

    @model_validator(mode="after")
    def _check(self) -> Self:
        no_duplicates(self.assignees, f"'{self.name}' kalemi")
        return self


class ExpenseCreate(BaseModel):
    """Harcama girişi; düzenlemede de aynı gövde bütünüyle gönderilir.

    EQUAL / RATIO: `amount_kurus` + `participants`.
    ITEMIZED: `items` (+ isteğe bağlı `discount_kurus`, `service_kurus`); toplamı sunucu hesaplar.
    """

    title: Title
    payer_id: uuid.UUID
    split_type: SplitType
    category: ExpenseCategory = ExpenseCategory.OTHER
    # Boşsa: yeni harcamada bugün, düzenlemede eski gün
    spent_on: Annotated[date, Field(ge=date(2000, 1, 1))] | None = None
    amount_kurus: Annotated[int, Field(gt=0, le=MAX_KURUS)] | None = None
    participants: list[ShareIn] = Field(default_factory=list, max_length=50)
    items: list[ItemIn] = Field(default_factory=list, max_length=200)
    discount_kurus: Kurus = 0
    service_kurus: Kurus = 0

    @model_validator(mode="after")
    def _check(self) -> Self:
        if self.spent_on is not None and self.spent_on > today():
            raise ValueError("Harcama tarihi ileri bir gün olamaz")
        if self.split_type is SplitType.ITEMIZED:
            if not self.items:
                raise ValueError("Ürün bazında bölüşmede en az bir kalem olmalı")
            if self.amount_kurus is not None or self.participants:
                raise ValueError("Ürün bazında bölüşmede tutar ve katılımcı kalemlerden gelir")
        else:
            if self.amount_kurus is None:
                raise ValueError("Tutar girilmeli")
            if not self.participants:
                raise ValueError("En az bir kişi seçilmeli")
            if self.items or self.discount_kurus or self.service_kurus:
                raise ValueError(
                    "Kalem, indirim ve servis yalnızca ürün bazında bölüşmede kullanılır"
                )
            no_duplicates(self.participants, "Katılımcılar")
        return self


class PersonRef(BaseModel):
    user_id: uuid.UUID
    name: str


class AssigneeOut(PersonRef):
    weight: int


class ShareOut(PersonRef):
    share_kurus: int


class ItemOut(BaseModel):
    id: uuid.UUID
    name: str
    qty: float
    unit_price_kurus: int
    line_total_kurus: int
    assignees: list[AssigneeOut]


class ExpenseSummary(BaseModel):
    id: uuid.UUID
    title: str
    split_type: SplitType
    category: ExpenseCategory
    spent_on: date
    total_kurus: int
    payer: PersonRef
    my_share_kurus: int
    recurring: bool  # düzenli harcamadan kendiliğinden eklendi
    created_at: datetime


class ExpenseDetail(BaseModel):
    id: uuid.UUID
    group_id: uuid.UUID
    title: str
    split_type: SplitType
    category: ExpenseCategory
    spent_on: date
    total_kurus: int
    discount_kurus: int
    service_kurus: int
    recurring: bool
    payer: PersonRef
    created_by: PersonRef
    created_at: datetime
    shares: list[ShareOut]
    items: list[ItemOut]
