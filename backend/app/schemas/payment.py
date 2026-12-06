import uuid
from datetime import datetime

from pydantic import BaseModel, Field

from app.models.enums import PaymentStatus
from app.schemas.expense import PersonRef


class PaymentCreate(BaseModel):
    to_user_id: uuid.UUID
    # Boş bırakılırsa sadeleştirilmiş plandaki borcun tamamı ödenir
    amount_kurus: int | None = Field(default=None, gt=0, le=10**10)


class BankDecision(BaseModel):
    approve: bool


class PaymentOut(BaseModel):
    id: uuid.UUID
    group_id: uuid.UUID
    debtor: PersonRef
    creditor: PersonRef
    amount_kurus: int
    status: PaymentStatus
    failure_reason: str | None
    provider_ref: str | None
    created_at: datetime
    updated_at: datetime
    # Arayüz her ödeme ekranında bunu açıkça gösterir (6493 sayılı Kanun)
    simulated: bool = True
