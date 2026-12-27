"""Önümüzdeki 12 ayın tahmini: basit yöntemler, kişisel eğilim regresyonu ve genel Elastic Net.

    eval/forecast/.venv/Scripts/python eval/forecast/longterm_eval.py \
        --data eval/forecast/data/online_retail_ii.zip

Veri ve temizlik forecast_eval.py ile aynıdır (UCI Online Retail II, 24 tam ay).
* Geçmiş: Aralık 2009 – Kasım 2010 (12 ay). Hedef: Aralık 2010 – Kasım 2011 (sonraki 12 ay).
  Veri 24 ay olduğundan tek bir başlangıç noktası vardır; ikinci yılın tahmini ÖLÇÜLEMEZ.
* Yalnızca geçmişi 12 ayı dolduran kişiler (ilk ayda alışverişi olanlar) alınır.
* Ayarlar (eğilimin payı, mevsim payı, Elastic Net) rastgele seçilen kişilerin yarısında
  belirlenir; sonuçlar diğer yarıdandır. İki yarı aynı takvim aylarını görür.
* Ölçütler: ay ay göreli hata (|tahmin - gerçek| / kişinin geçmiş ay ortalaması) ve 12 ayın
  toplamındaki göreli hata. "Düzenli": 12 ayın en az 10'unda harcaması olanlar.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

import numpy as np
import pandas as pd
from forecast_eval import MIN_SCALE, SEED, SETUPS, bootstrap_diff, clean, load_transactions, period_table
from sklearn.linear_model import ElasticNetCV
from sklearn.model_selection import GroupKFold
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler

H = 12


def slope(hist: np.ndarray) -> np.ndarray:
    """Aylık doğrusal eğim (en küçük kareler)."""
    x = np.arange(hist.shape[1]) - (hist.shape[1] - 1) / 2
    return (hist * x).sum(axis=1) / (x**2).sum()


def trend(hist: np.ndarray, share: float) -> np.ndarray:
    """Son 12 ayın ortalaması + eğimin `share` kadarı ile ileri uzatma.

    Uygulamadaki hesap budur, share = 0.4 (backend/app/forecast/longterm.py)."""
    steps = np.arange(1, H + 1) + (hist.shape[1] - 1) / 2
    return np.clip(hist.mean(axis=1)[:, None] + share * slope(hist)[:, None] * steps, 0, None)


def seasonal(hist: np.ndarray, share: float) -> np.ndarray:
    """Geçen yılın aynı ayı ile 12 ay ortalamasının karışımı."""
    return share * hist[:, -12:] + (1 - share) * hist.mean(axis=1)[:, None]


def combined(hist: np.ndarray, a: float, b: float) -> np.ndarray:
    """Eğilim + geçen yılın aynı ayının eğilim çizgisinden sapmasının `b` kadarı."""
    x = np.arange(12) - 5.5
    residual = hist - hist.mean(axis=1)[:, None] - slope(hist)[:, None] * x
    steps = np.arange(1, H + 1) + 5.5
    line = hist.mean(axis=1)[:, None] + a * slope(hist)[:, None] * steps
    return np.clip(line + b * residual, 0, None)


def rows(hist: np.ndarray) -> np.ndarray:
    """Genel model için (kişi x ufuk) satırları; hepsi kişinin ortalamasına orandır."""
    s = hist.mean(axis=1)[:, None]
    r = hist / s
    out = []
    for h in range(H):
        out.append(
            np.column_stack([
                r[:, -3:].mean(axis=1), r[:, -6:].mean(axis=1), r[:, h], r.std(axis=1),
                (hist > 0).mean(axis=1), slope(r), slope(r) * (h + 1), np.full(len(r), h + 1),
            ])
        )
    return np.stack(out, axis=1).reshape(-1, 8)


def measure(pred, y, s) -> dict:
    return {
        "month_error": float(np.mean(np.abs(pred - y) / s[:, None])),
        "year_error": float(np.mean(np.abs(pred.sum(1) - y.sum(1)) / (H * s))),
        "year_bias": float(np.mean((pred.sum(1) - y.sum(1)) / (H * s))),
    }


def main() -> None:
    ap = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    ap.add_argument("--data", type=Path, required=True)
    ap.add_argument("--out", type=Path,
                    default=Path(__file__).resolve().parents[1] / "results" / "forecast-longterm.json")
    args = ap.parse_args()

    df = clean(load_transactions(args.data, args.data.with_suffix(".pkl")))
    amount, periods = period_table(df, SETUPS["month"])
    A = amount.to_numpy()
    assert A.shape[1] == 24
    A = A[(A[:, 0] > 0) & (A[:, :12].mean(axis=1) >= MIN_SCALE)]
    order = np.random.default_rng(SEED).permutation(len(A))
    tune, test = A[order[: len(A) // 2]], A[order[len(A) // 2 :]]
    (Ht, Yt), (Hs, Ys) = (tune[:, :12], tune[:, 12:]), (test[:, :12], test[:, 12:])
    st, ss = Ht.mean(axis=1), Hs.mean(axis=1)

    grid = [round(v, 1) for v in np.arange(0, 1.01, 0.1)]
    pick = lambda f: min(grid, key=lambda g: measure(f(Ht, g), Yt, st)["month_error"])
    a, b = pick(trend), pick(seasonal)

    ca, cb = min(((i, j) for i in grid for j in grid),
                 key=lambda g: measure(combined(Ht, *g), Yt, st)["month_error"])

    en = make_pipeline(
        StandardScaler(),
        ElasticNetCV(l1_ratio=[0.1, 0.5, 0.9, 1.0], random_state=SEED,
                     cv=list(GroupKFold(5).split(np.zeros(len(tune) * H), groups=np.repeat(np.arange(len(tune)), H)))),
    ).fit(rows(Ht), np.clip((Yt / st[:, None]).reshape(-1), 0, 10))
    flat = lambda v: np.repeat(v[:, None], H, axis=1)
    preds = {
        "Geçen yılın aynı ayı": Hs,
        "Son ayın aynısı": flat(Hs[:, -1]),
        "Son 6 ayın ortalaması": flat(Hs[:, -6:].mean(axis=1)),
        "Son 12 ayın ortalaması": flat(ss),
        "Doğrusal eğilim (tam)": trend(Hs, 1.0),
        f"Doğrusal eğilim (payı {a})": trend(Hs, a),
        f"Mevsim karışımı (payı {b})": seasonal(Hs, b),
        f"Eğilim ({ca}) + mevsim ({cb})": combined(Hs, ca, cb),
        "Elastic Net (genel)": np.clip(en.predict(rows(Hs)).reshape(-1, H), 0, None) * ss[:, None],
    }
    regular = (Hs > 0).sum(axis=1) >= 10
    base = np.abs(preds["Son 12 ayın ortalaması"] - Ys).mean(axis=1) / ss
    results = {}
    print(f"ayar: {len(tune)} kişi, sınama: {len(test)} kişi ({regular.sum()} düzenli)")
    for name, p in preds.items():
        m = measure(p, Ys, ss)
        m["regular"] = measure(p[regular], Ys[regular], ss[regular])
        m["diff_vs_mean12_ci95"] = list(bootstrap_diff(np.abs(p - Ys).mean(axis=1) / ss, base, np.arange(len(ss))))
        results[name] = m
        print(f"{name:32} ay {m['month_error']:.3f} yıl {m['year_error']:.3f} sapma {m['year_bias']:+.2f} | "
              f"düzenli: ay {m['regular']['month_error']:.3f} yıl {m['regular']['year_error']:.3f} "
              f"sapma {m['regular']['year_bias']:+.2f} | fark {np.round(m['diff_vs_mean12_ci95'], 3)}")
    # Her ay aynı tutarı harcayan birine genel model ne diyor? (1 = aynı kalır)
    steady = np.clip(en.predict(rows(np.ones((1, 12)))), 0, None)
    print("Elastic Net, hep aynı harcayan kişi:", steady.round(2))
    c = en[-1].coef_ / en[0].scale_
    args.out.write_text(json.dumps({
        "dataset": "UCI Online Retail II (CC BY 4.0, doi:10.24432/C5CG6D)",
        "history": [str(periods[0]), str(periods[11])], "target": [str(periods[12]), str(periods[23])],
        "tune_people": len(tune), "test_people": len(test), "test_regular_people": int(regular.sum()),
        "trend_share": a, "seasonal_share": b, "combined_shares": [ca, cb],
        "elastic_net_steady_person": steady.round(3).tolist(), "elastic_net_coefficients": c.round(4).tolist(),
        "results": results,
    }, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


if __name__ == "__main__":
    main()
