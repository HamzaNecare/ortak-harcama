"""Önümüzdeki ayların tahmini: kişinin son 12 ayından yumuşatılmış doğrusal eğilim.

Tahmin = 12 ayın ortalaması + eğimin %40'ı ile ileri uzatma. Pay (0,4) ve yöntem, açık veri
setinde diğer yöntemlerle karşılaştırılarak seçildi (eval/forecast/longterm_eval.py;
docs/rapor.md, bölüm 4). Eğilimin tamamı kullanılınca 12 ayın toplamında hata büyüyor;
genel bir Elastic Net ise mağaza müşterilerinin zamanla ayrılmasını öğrendiği için hep aynı
tutarı harcayan kişiye bile düşüş tahmin ediyor.
"""

from collections.abc import Sequence

WINDOW = 12
TREND_SHARE = 0.4


def predict_months(history: Sequence[int], months: int) -> list[float]:
    """Son 12 ayın tutarlarından (eskiden yeniye) sonraki `months` ayın tahmini (kuruş)."""
    if len(history) != WINDOW:
        raise ValueError(f"{WINDOW} aylık geçmiş gerekir")
    middle = (WINDOW - 1) / 2
    mean = sum(history) / WINDOW
    slope = sum(h * (i - middle) for i, h in enumerate(history)) / sum(
        (i - middle) ** 2 for i in range(WINDOW)
    )
    return [max(0.0, mean + TREND_SHARE * slope * (m + middle)) for m in range(1, months + 1)]
