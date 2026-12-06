from pydantic import BaseModel

from app.schemas.expense import PersonRef


class MemberBalance(PersonRef):
    paid_kurus: int  # ödediği harcamaların toplamı
    share_kurus: int  # kendi paylarının toplamı
    sent_kurus: int = 0  # borç kapatmak için gönderdiği (başarılı) ödemeler
    received_kurus: int = 0  # kendisine yapılan (başarılı) ödemeler
    net_kurus: int  # pozitif: alacaklı, negatif: borçlu (ödemeler dahil)


class TransferOut(BaseModel):
    debtor: PersonRef
    creditor: PersonRef
    amount_kurus: int


class GroupBalances(BaseModel):
    my_net_kurus: int
    members: list[MemberBalance]
    # Önerilen ödeme planı: en az sayıda transfer
    simplified: list[TransferOut]
    # Asıl borç ilişkileri (kişi çiftleri arasında netleştirilmiş)
    pairwise: list[TransferOut]
