"""Haftalık harcama payı tahmini (Elastic Net regresyonu).

Model bilgisayarda bir kez eğitilir ve yalnızca katsayıları bu klasöre konur:

    eval/forecast/.venv/Scripts/python eval/forecast/forecast_eval.py \
        --data eval/forecast/data/online_retail_ii.zip \
        --export backend/app/forecast/weekly_model.json

Sunucuda ek kütüphane gerekmez, kimsenin verisi dışarı gitmez. Öznitelikler deneme
betiğindeki `features` işleviyle AYNIDIR; modeldeki örnekler bunu testte sınar
(tests/test_forecast.py). Eğitim verisi ve ölçüm sonuçları: docs/rapor.md, bölüm 4.
"""

import json
import math
from collections.abc import Sequence
from dataclasses import dataclass
from functools import cache
from pathlib import Path

MODEL_FILE = Path(__file__).with_name("weekly_model.json")


def features(history: Sequence[int]) -> dict[str, float]:
    """Son W haftanın tutarlarından (eskiden yeniye) öznitelikler.

    Hepsi kişinin kendi ortalamasına oranlanır: para birimine ve fiyat düzeyine bağlı
    değildir. Ortalama 0 olamaz; çağıran bunu önceden ayıklar.
    """
    w = len(history)
    mean = sum(history) / w
    r = [h / mean for h in history]
    x = [i - (w - 1) / 2 for i in range(w)]
    out = {f"lag{j}": r[w - j] for j in range(1, w)}  # en eski hafta sabit terimle aynı bilgi
    out["std"] = math.sqrt(sum((v - 1) ** 2 for v in r) / w)  # oranların ortalaması 1'dir
    out["active_share"] = sum(h > 0 for h in history) / w
    out["slope"] = sum(v * xi for v, xi in zip(r, x, strict=True)) / sum(xi * xi for xi in x)
    return out


@dataclass(frozen=True)
class WeeklyModel:
    window: int
    coefficients: dict[str, float]
    intercept: float

    def ratio(self, history: Sequence[int]) -> float:
        """Gelecek haftanın, son W haftanın ortalamasına oranı (0 ya da daha büyük)."""
        if len(history) != self.window:
            raise ValueError(f"{self.window} haftalık geçmiş gerekir")
        f = features(history)
        return max(0.0, self.intercept + sum(c * f[name] for name, c in self.coefficients.items()))

    def predict(self, history: Sequence[int]) -> int:
        """Gelecek haftanın tahmini tutarı (kuruş). Geçmişte hiç harcama yoksa 0."""
        mean = sum(history) / len(history)
        return 0 if mean == 0 else round(mean * self.ratio(history))


@cache
def weekly_model() -> WeeklyModel:
    data = json.loads(MODEL_FILE.read_text(encoding="utf-8"))
    coefficients = data["coefficients"]
    if list(coefficients) != data["features"]:
        raise ValueError("Model dosyası bozuk: öznitelik listesi katsayılarla uyuşmuyor")
    return WeeklyModel(data["window"], coefficients, data["intercept"])
