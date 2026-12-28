"""Önümüzdeki 12 ayın tahmini: regresyon modelleri ve basit yöntemler.

    eval/forecast/.venv/Scripts/python eval/forecast/longterm_eval.py \
        --data eval/forecast/data/online_retail_ii.zip \
        --export backend/app/forecast/longterm_model.json

Veri ve temizlik forecast_eval.py ile aynıdır (UCI Online Retail II, 24 tam ay).
* Geçmiş: Aralık 2009 – Kasım 2010 (12 ay). Hedef: Aralık 2010 – Kasım 2011 (sonraki 12 ay).
  Veri 24 ay olduğundan tek bir başlangıç noktası vardır; ikinci yılın tahmini ÖLÇÜLEMEZ.
* Yalnızca geçmişi 12 ayı dolduran kişiler (ilk ayda alışverişi olanlar) alınır.
* Kişilerin yarısı ayar/eğitim, yarısı sınamadır. İki yarı aynı takvim aylarını görür.
* Regresyonlar yalnızca DÜZENLİ kişilerle (12 ayın en az 10'unda harcaması olanlar) eğitilir:
  herkesle eğitilen model, alışverişi bırakan müşterileri öğrenip hep aynı tutarı harcayan
  kişiye bile düşüş tahmin ediyordu. Yöntem, eğitim yarısındaki çapraz doğrulamayla seçilir.
* Hedefin kaçıncı ay olduğu öznitelik değildir: mağazanın sonbahar yoğunluğunu ezberler.
* Ölçütler: ay ay göreli hata (|tahmin - gerçek| / kişinin geçmiş ay ortalaması) ve 12 ayın
  toplamındaki göreli hata.
"""

from __future__ import annotations

import argparse
import json
from pathlib import Path

import numpy as np
import pandas as pd
from forecast_eval import MIN_SCALE, SEED, SETUPS, bootstrap_diff, clean, load_transactions, period_table
from sklearn.ensemble import RandomForestRegressor
from sklearn.linear_model import ElasticNetCV, LinearRegression
from sklearn.model_selection import GroupKFold
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler

H = 12


def slope(hist: np.ndarray) -> np.ndarray:
    """Aylık doğrusal eğim (en küçük kareler)."""
    x = np.arange(hist.shape[1]) - (hist.shape[1] - 1) / 2
    return (hist * x).sum(axis=1) / (x**2).sum()


def trend(hist: np.ndarray, share: float) -> np.ndarray:
    """Son 12 ayın ortalaması + eğimin `share` kadarı ile ileri uzatma."""
    steps = np.arange(1, H + 1) + (hist.shape[1] - 1) / 2
    return np.clip(hist.mean(axis=1)[:, None] + share * slope(hist)[:, None] * steps, 0, None)


def seasonal(hist: np.ndarray, share: float) -> np.ndarray:
    """Geçen yılın aynı ayı ile 12 ay ortalamasının karışımı."""
    return share * hist[:, -12:] + (1 - share) * hist.mean(axis=1)[:, None]


FEATURES = ["last3", "same_month", "std", "active_share"]


def rows(hist: np.ndarray) -> np.ndarray:
    """(kişi x hedef ay) satırları; hepsi kişinin 12 aylık ortalamasına orandır.

    backend/app/forecast/longterm.py AYNI hesabı yapar; dışa aktarılan örnekler bunu sınar."""
    r = hist / hist.mean(axis=1)[:, None]
    fixed = [r[:, -3:].mean(axis=1), r.std(axis=1), (hist > 0).mean(axis=1)]
    out = [np.column_stack([fixed[0], r[:, h], fixed[1], fixed[2]]) for h in range(H)]
    return np.stack(out, axis=1).reshape(-1, len(FEATURES))


def is_regular(a: np.ndarray) -> np.ndarray:
    return (a[:, :12] > 0).sum(axis=1) >= 10


def training(a: np.ndarray):
    """24 aylık tablodan X, y (oran, en çok 10) ve kişi numaraları."""
    s = a[:, :12].mean(axis=1)[:, None]
    return rows(a[:, :12]), np.clip((a[:, 12:] / s).ravel(), 0, 10), np.repeat(np.arange(len(a)), H)


def make_models(groups: np.ndarray) -> dict:
    folds = list(GroupKFold(5).split(groups, groups=groups))
    return {
        "Linear Regression": make_pipeline(StandardScaler(), LinearRegression()),
        "Elastic Net": make_pipeline(
            StandardScaler(), ElasticNetCV(l1_ratio=[0.1, 0.5, 0.9, 1.0], cv=folds, random_state=SEED)
        ),
        "Random Forest": RandomForestRegressor(
            n_estimators=150, min_samples_leaf=10, max_features=0.5, random_state=SEED, n_jobs=4
        ),
    }


def predict(model, hist: np.ndarray) -> np.ndarray:
    return np.clip(model.predict(rows(hist)).reshape(-1, H), 0, None) * hist.mean(axis=1)[:, None]


def cross_validate(name: str, a: np.ndarray) -> dict:
    X, y, g = training(a)
    pred = np.zeros((len(a), H))
    for fit, hold in GroupKFold(5).split(X, groups=g):
        people = np.unique(g[hold])
        pred[people] = predict(make_models(g[fit])[name].fit(X[fit], y[fit]), a[people, :12])
    return measure(pred, a[:, 12:], a[:, :12].mean(axis=1))


def export_model(a: np.ndarray, report: dict, path: Path) -> None:
    """Seçilen Linear Regression'ı bütün düzenli kişilerle eğitip katsayılarını yazar."""
    X, y, _ = training(a)
    m = make_pipeline(StandardScaler(), LinearRegression()).fit(X, y)
    coef = m[-1].coef_ / m[0].scale_
    examples = np.array([
        [1000] * 12,
        [100 * i for i in range(1, 13)],
        [900, 1100, 700, 950, 800, 1000, 1400, 2900, 1200, 1300, 1000, 950],
        [0, 2400, 0, 0, 0, 1200, 0, 0, 0, 0, 0, 0],
    ], dtype=float)
    path.write_text(json.dumps({
        "model": "Linear Regression",
        "window": 12,
        "coefficients": dict(zip(FEATURES, coef.tolist())),
        "intercept": float(m[-1].intercept_ - (coef * m[0].mean_).sum()),
        "trained_on": report["dataset"],
        "training_people": len(a),
        "evaluation": report["results"]["Linear Regression"]["regular"],
        "examples": [
            {"history": h.astype(int).tolist(), "next_12": p.round(4).tolist()}
            for h, p in zip(examples, predict(m, examples))
        ],
    }, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")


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
    ap.add_argument("--export", type=Path, help="seçilen modeli uygulama için bu JSON'a yaz")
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

    train = tune[is_regular(tune)]
    X, y, g = training(train)
    fitted = {n: m.fit(X, y) for n, m in make_models(g).items()}
    cv = {n: cross_validate(n, train) for n in fitted}
    flat = lambda v: np.repeat(v[:, None], H, axis=1)
    preds = {
        "Geçen yılın aynı ayı": Hs,
        "Son ayın aynısı": flat(Hs[:, -1]),
        "Son 6 ayın ortalaması": flat(Hs[:, -6:].mean(axis=1)),
        "Son 12 ayın ortalaması": flat(ss),
        "Doğrusal eğilim (tam)": trend(Hs, 1.0),
        f"Doğrusal eğilim (payı {a})": trend(Hs, a),
        f"Mevsim karışımı (payı {b})": seasonal(Hs, b),
        **{n: predict(m, Hs) for n, m in fitted.items()},
    }
    regular = is_regular(Hs)
    base = np.abs(preds["Son 12 ayın ortalaması"] - Ys).mean(axis=1) / ss
    results = {}
    print(f"ayar: {len(tune)} kişi, sınama: {len(test)} kişi ({regular.sum()} düzenli)")
    for name, p in preds.items():
        m = measure(p, Ys, ss)
        m["regular"] = measure(p[regular], Ys[regular], ss[regular])
        m["diff_vs_mean12_ci95"] = list(bootstrap_diff(np.abs(p - Ys).mean(axis=1) / ss, base, np.arange(len(ss))))
        k = np.flatnonzero(regular)
        m["regular"]["diff_vs_mean12_ci95"] = list(
            bootstrap_diff((np.abs(p - Ys).mean(axis=1) / ss)[k], base[k], np.arange(len(k)))
        )
        if name in cv:
            m["cross_validation"] = cv[name]
            m["steady_person_ratio"] = float(predict(fitted[name], np.ones((1, 12)))[0, 0])
        results[name] = m
        print(f"{name:32} ay {m['month_error']:.3f} yıl {m['year_error']:.3f} sapma {m['year_bias']:+.2f} | "
              f"düzenli: ay {m['regular']['month_error']:.3f} yıl {m['regular']['year_error']:.3f} "
              f"sapma {m['regular']['year_bias']:+.2f} | düzenli fark {np.round(m['regular']['diff_vs_mean12_ci95'], 3)}"
              + (f" | ÇD {cv[name]['month_error']:.3f}/{cv[name]['year_error']:.3f} sabit kişi {m['steady_person_ratio']:.2f}" if name in cv else ""))
    report = {
        "dataset": "UCI Online Retail II (CC BY 4.0, doi:10.24432/C5CG6D)",
        "history": [str(periods[0]), str(periods[11])], "target": [str(periods[12]), str(periods[23])],
        "tune_people": len(tune), "train_regular_people": len(train),
        "test_people": len(test), "test_regular_people": int(regular.sum()),
        "trend_share": a, "seasonal_share": b, "results": results,
    }
    args.out.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    if args.export:
        export_model(A[is_regular(A)], report, args.export)


if __name__ == "__main__":
    main()
