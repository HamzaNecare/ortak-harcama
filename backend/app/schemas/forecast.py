from datetime import date

from pydantic import BaseModel


class MyWeekForecast(BaseModel):
    """İsteği yapanın bu haftaki payı. Başka bir üyenin tahmini hiç gösterilmez."""

    available: bool  # yeterli geçmiş var mı
    weeks_until_available: int  # 0: tahmin var
    predicted_kurus: int | None  # bu hafta toplam tahmini payı (düzenli giderler dahil)
    spent_so_far_kurus: int  # bu hafta şimdiye kadarki payı
    recurring_kurus: int  # bu haftaki düzenli giderlerdeki payı (eklenen + eklenecek)
    usual_kurus: int | None  # son haftalardaki ortalama değişken harcaması (karşılaştırma)


class GroupWeekForecast(BaseModel):
    predicted_kurus: int  # üyelerin tahminlerinin toplamı
    spent_so_far_kurus: int
    # Geçmişi yetmeyen üyelerin yalnızca şimdiye kadarki harcaması toplama girer
    members_without_forecast: int


class WeekForecast(BaseModel):
    week_start: date  # pazartesi
    week_end: date  # pazar
    history_weeks: int
    me: MyWeekForecast
    group: GroupWeekForecast


class MonthAmount(BaseModel):
    month: str  # "2027-01"
    kurus: int


class LongForecast(BaseModel):
    available: bool
    months_until_available: int  # 0: tahmin var
    months: list[MonthAmount]  # gelecek aydan başlayarak 12 ay, düzenli giderler dahil
    next_12_kurus: int | None
    following_12_kurus: int | None  # ondan sonraki 12 ay; yalnızca 24 aylık geçmiş varsa
    last_12_kurus: int  # karşılaştırma: son 12 tamamlanmış ay
    # Aynı yöntem bir yıl önce kullanılsaydı yıllık toplamda ne kadar yanılırdı
    backtest_error_percent: int | None


class MonthsForecast(BaseModel):
    history_months: int
    me: LongForecast
    group: LongForecast
    # Bu üyelerin yalnızca düzenli giderleri gruba girer
    members_without_forecast: int
