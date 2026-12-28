"""Önümüzdeki ayların tahmini: kişinin son 12 ayından Linear Regression.

Her hedef ay için girdiler, kişinin 12 aylık ortalamasına oranlanır: son 3 ayın ortalaması,
geçen yılın aynı ayı, ayların oynaklığı ve harcama yapılan ayların oranı. Mevsim farkı kişinin
kendi geçen yılından gelir. Model açık veri setindeki düzenli harcayan kişilerle eğitilir, buraya
yalnızca katsayıları konur (docs/rapor.md, bölüm 3.8 ve 4.6):

    eval/forecast/.venv/Scripts/python eval/forecast/longterm_eval.py \\
        --data eval/forecast/data/online_retail_ii.zip \\
        --export backend/app/forecast/longterm_model.json

12 aydan sonrası, tahmin edilen aylar geçmiş sayılarak hesaplanır; doğruluğu ölçülmemiştir.
"""

import json
import math
from collections.abc import Sequence
from functools import cache
from pathlib import Path

WINDOW = 12
MODEL_FILE = Path(__file__).with_name("longterm_model.json")


@cache
def _model() -> tuple[dict[str, float], float]:
    data = json.loads(MODEL_FILE.read_text(encoding="utf-8"))
    return data["coefficients"], data["intercept"]


def _next_year(history: Sequence[float]) -> list[float]:
    mean = sum(history) / WINDOW
    if mean == 0:
        return [0.0] * WINDOW
    c, intercept = _model()
    r = [h / mean for h in history]
    base = (
        intercept
        + c["last3"] * sum(r[-3:]) / 3
        + c["std"] * math.sqrt(sum((v - 1) ** 2 for v in r) / WINDOW)
        + c["active_share"] * sum(h > 0 for h in history) / WINDOW
    )
    return [mean * max(0.0, base + c["same_month"] * v) for v in r]


def predict_months(history: Sequence[int], months: int) -> list[float]:
    """Son 12 ayın tutarlarından (eskiden yeniye) hemen sonraki `months` ayın tahmini (kuruş)."""
    if len(history) != WINDOW:
        raise ValueError(f"{WINDOW} aylık geçmiş gerekir")
    out: list[float] = []
    known: Sequence[float] = history
    while len(out) < months:
        known = _next_year(known)
        out += known
    return out[:months]
