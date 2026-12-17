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
