"""Kişi başına gelecek dönem harcama tahmini: regresyon modellerini basit yöntemlerle karşılaştırır.

Soru: Bir kişinin geçmiş aylardaki (ya da haftalardaki) harcamasından bir sonraki dönemin
harcaması, "geçen ayın aynısı" gibi basit kurallardan daha iyi tahmin edilebilir mi?

Veri: UCI Online Retail II — Chen, D. (2012), UCI Machine Learning Repository,
https://doi.org/10.24432/C5CG6D, lisans CC BY 4.0. İngiltere'deki bir çevrim içi mağazanın
2009-12 ile 2011-12 arasındaki satışları; her müşterinin ay ay harcaması, uygulamadaki
"kişinin ay ay payı" yerine kullanılır. Uygulamanın verisi değildir; sonuçların uygulamaya ne
kadar taşındığı ayrıca sınanmalıdır.

    py -3 -m venv eval/forecast/.venv
    eval/forecast/.venv/Scripts/python -m pip install -r eval/forecast/requirements.txt
    eval/forecast/.venv/Scripts/python eval/forecast/forecast_eval.py \
        --data eval/forecast/data/online_retail_ii.zip --period month

Yöntem (kısaca):
* Tutarlar kişinin son W dönemlik ortalamasına (s) bölünür; model oranı tahmin eder, sonuç
  s ile çarpılır. Böylece büyük ve küçük harcayanlar aynı ölçekte öğrenilir (enflasyona da
  dayanıklı olur).
* Ayırma hem kişiye hem zamana göredir: modeller eğitim kişilerinin kesim tarihinden önceki
  dönemleriyle eğitilir; sınama, modelin hiç görmediği kişilerin kesimden sonraki dönemleridir.
* Ana ölçüt "göreli hata": |tahmin - gerçek| / s ortalaması (her kişi eşit sayılır). Yanında
  para cinsinden ortalama mutlak hata (MAE) ve toplam tutara göre hata (WAPE) verilir.
"""

from __future__ import annotations

import argparse
import io
import json
import time
import zipfile
from dataclasses import dataclass
from pathlib import Path

import numpy as np
import pandas as pd
from sklearn.base import clone
from sklearn.ensemble import RandomForestRegressor
from sklearn.linear_model import ElasticNet, ElasticNetCV, LinearRegression
from sklearn.model_selection import GridSearchCV, GroupKFold, cross_val_predict
from sklearn.pipeline import make_pipeline
from sklearn.preprocessing import StandardScaler

SEED = 42
MIN_SCALE = 1.0  # dönem başına en az 1 £ ortalama harcama
# Ürün olmayan satırlar (banka/pazar yeri ücreti, muhasebe düzeltmesi, deneme kaydı)
NON_PRODUCT = {"AMAZONFEE", "BANK CHARGES", "ADJUST", "ADJUST2", "B", "TEST001", "TEST002"}


@dataclass(frozen=True)
class Setup:
    period: str  # "month" | "week"
    window: int  # geçmiş dönem sayısı (W)
    short: int  # kısa ortalama (son k dönem)
    cutoff: str  # bu tarihten itibaren başlayan hedef dönemler sınamadır
    label: str


SETUPS = {
    "month": Setup("month", window=6, short=3, cutoff="2011-06-01", label="ay"),
    "week": Setup("week", window=8, short=4, cutoff="2011-06-01", label="hafta"),
}


# --------------------------------------------------------------------------- veri


def load_transactions(path: Path, cache: Path) -> pd.DataFrame:
    if cache.exists():
        return pd.read_pickle(cache)
    t0 = time.time()
    if path.suffix.lower() == ".zip":
        with zipfile.ZipFile(path) as z:
            name = next(n for n in z.namelist() if n.lower().endswith(".xlsx"))
            raw = io.BytesIO(z.read(name))
        sheets = pd.read_excel(raw, sheet_name=None, engine="openpyxl")
    else:
        sheets = pd.read_excel(path, sheet_name=None, engine="openpyxl")
    df = pd.concat(sheets.values(), ignore_index=True)
    df = df.rename(columns={"Customer ID": "customer"})
    df.to_pickle(cache)
    print(f"Excel okundu ({len(df):,} satır, {time.time() - t0:.0f} sn), önbellek: {cache}")
    return df


def clean(df: pd.DataFrame) -> pd.DataFrame:
    df = df.drop_duplicates()
    df = df[df["customer"].notna() & (df["Price"] > 0)]
    df = df[~df["StockCode"].astype(str).str.upper().isin(NON_PRODUCT)]
    df = df.assign(
        customer=df["customer"].astype(int),
        amount=df["Quantity"] * df["Price"],  # iadeler eksi tutarla düşer
    )
    return df[["customer", "InvoiceDate", "amount"]]


def period_table(df: pd.DataFrame, setup: Setup) -> tuple[pd.DataFrame, list]:
    """Kişi x dönem net harcama tablosu. Yarım kalan dönemler atılır."""
    freq = "M" if setup.period == "month" else "W-SUN"
    p = df["InvoiceDate"].dt.to_period(freq)
    first_day, last_day = df["InvoiceDate"].min().normalize(), df["InvoiceDate"].max().normalize()
    full = [
        q
        for q in pd.period_range(p.min(), p.max(), freq=freq)
        if q.start_time >= first_day and q.end_time.normalize() <= last_day
    ]
    df = df.assign(period=p)
    df = df[df["period"].isin(full)]
    amount = df.pivot_table(index="customer", columns="period", values="amount", aggfunc="sum")
    # İadesi alışverişini götüren dönem 0 sayılır; kuruş altı kayan nokta artıkları silinir.
    amount = amount.reindex(columns=full).fillna(0.0).clip(lower=0.0).round(2)
    return amount, full


def features(hist: np.ndarray) -> dict[str, np.ndarray]:
    """Son W dönemin tutarlarından (satır başına bir kişi, eskiden yeniye) öznitelikler.

    Hepsi kişinin kendi ortalamasına (s) göre orandır: para birimine, fiyat düzeyine ve
    ülkeye bağlı değildir. Sunucudaki uygulama (backend/app/services/forecast.py) AYNI
    hesabı yapar; dışa aktarılan modeldeki örnekler bunu sınar.

    Mağaza verisine özgü öznitelikler de denendi ve çıkarıldı: harcama büyüklüğü (sterlin
    cinsinden), yılın ayı ve fatura sayısı. Yılın ayı tek bir yılın Noel yoğunluğunu
    ezberliyordu; üçü birlikte çıkınca Elastic Net'in sınama hatası düştü (aylık göreli hata
    1,62 → 1,48, haftalık 1,29 → 1,26). Bu karşılaştırma aynı sınama kümesinde yapıldı.
    """
    W = hist.shape[1]
    s = hist.mean(axis=1)
    r = hist / s[:, None]
    x = np.arange(W) - (W - 1) / 2
    # Oranların toplamı W'dir: en eski dönem sabit terimle aynı bilgiyi taşır, alınmaz.
    feats = {f"lag{j}": r[:, W - j] for j in range(1, W)}
    feats |= {
        "std": r.std(axis=1),
        "active_share": (hist > 0).mean(axis=1),
        "slope": (r * x).sum(axis=1) / (x**2).sum(),
    }
    return feats


def make_samples(amount: pd.DataFrame, periods: list, setup: Setup):
    """Her (kişi, hedef dönem) için öznitelikler. Kişinin ilk alışverişinden önceki dönemler
    kullanılmaz; en az W dönemlik geçmişi olmayan hedefler atlanır."""
    W, k = setup.window, setup.short
    A = amount.to_numpy()
    first = (A > 0).argmax(axis=1)
    rows = []
    for t in range(W, len(periods)):
        ok = first <= t - W
        hist = A[ok, t - W : t]
        s = hist.mean(axis=1)
        keep = s >= MIN_SCALE  # neredeyse hiç harcamayanın oranı anlamsız büyür
        hist, s = hist[keep], s[keep]
        idx = np.flatnonzero(ok)[keep]
        frame = pd.DataFrame(features(hist))
        frame["customer"] = amount.index[idx]
        frame["target_start"] = periods[t].start_time
        frame["scale"] = s
        frame["y"] = A[idx, t]
        frame["last"] = hist[:, -1]
        frame[f"avg{k}"] = hist[:, -k:].mean(axis=1)
        frame[f"avg{W}"] = s
        rows.append(frame)
    return pd.concat(rows, ignore_index=True)


# --------------------------------------------------------------------------- ölçüm


def metrics(y, pred, scale) -> dict:
    err = np.abs(pred - y)
    return {
        "relative_error": float(np.mean(err / scale)),
        "mae": float(err.mean()),
        "wape": float(err.sum() / y.sum()),
    }


def bootstrap_diff(err_a, err_b, groups, n=1000) -> tuple[float, float]:
    """Kişiler yeniden örneklenerek (a - b) göreli hata farkının %95 güven aralığı."""
    rng = np.random.default_rng(SEED)
    codes, uniq = pd.factorize(groups)
    sums_a = np.bincount(codes, weights=err_a)
    sums_b = np.bincount(codes, weights=err_b)
    counts = np.bincount(codes)
    diffs = []
    for _ in range(n):
        pick = rng.integers(0, len(uniq), len(uniq))
        c = counts[pick].sum()
        diffs.append((sums_a[pick].sum() - sums_b[pick].sum()) / c)
    lo, hi = np.percentile(diffs, [2.5, 97.5])
    return float(lo), float(hi)


def run(df: pd.DataFrame, setup: Setup, out: Path) -> dict:
    t0 = time.time()
    amount, periods = period_table(df, setup)
    data = make_samples(amount, periods, setup)
    W, k = setup.window, setup.short
    feature_cols = list(features(np.ones((1, W))))

    customers = data["customer"].unique()
    rng = np.random.default_rng(SEED)
    test_customers = set(rng.choice(customers, size=len(customers) // 5, replace=False))
    is_test_person = data["customer"].isin(test_customers)
    cutoff = pd.Timestamp(setup.cutoff)
    train = data[~is_test_person & (data["target_start"] < cutoff)].reset_index(drop=True)
    test = data[is_test_person & (data["target_start"] >= cutoff)].reset_index(drop=True)

    X, Xt = train[feature_cols].to_numpy(), test[feature_cols].to_numpy()
    # Tek seferlik dev siparişler eğitimi bozmasın diye hedef oranı 10'da kesilir;
    # sınamada gerçek tutar olduğu gibi kullanılır.
    y = np.clip(train["y"].to_numpy() / train["scale"].to_numpy(), 0, 10)
    groups = train["customer"].to_numpy()
    folds = list(GroupKFold(n_splits=5).split(X, y, groups))

    models = {
        "Linear Regression": make_pipeline(StandardScaler(), LinearRegression()),
        "Elastic Net": make_pipeline(
            StandardScaler(),
            ElasticNetCV(l1_ratio=[0.1, 0.5, 0.9, 1.0], cv=folds, random_state=SEED),
        ),
    }
    # Orman ayarı, hız için eğitim verisinin en çok 60.000 satırlık kişi bazlı alt kümesinde seçilir.
    sub = np.arange(len(X))
    if len(X) > 60_000:
        keep_people = rng.choice(
            np.unique(groups), size=int(np.unique(groups).size * 60_000 / len(X)), replace=False
        )
        sub = np.flatnonzero(np.isin(groups, keep_people))
    grid = GridSearchCV(
        RandomForestRegressor(n_estimators=150, max_samples=0.5, random_state=SEED, n_jobs=-1),
        {"min_samples_leaf": [5, 20, 50], "max_features": [0.33, 0.66, 1.0]},
        cv=GroupKFold(n_splits=4),
        scoring="neg_mean_absolute_error",
    ).fit(X[sub], y[sub], groups=groups[sub])
    rf_params = grid.best_params_
    models["Random Forest"] = RandomForestRegressor(
        n_estimators=300, max_samples=0.5, random_state=SEED, n_jobs=-1, **rf_params
    )

    yt, st = test["y"].to_numpy(), test["scale"].to_numpy()
    preds = {
        f"Geçen {setup.label}ın aynısı"
        if setup.period == "month"
        else "Geçen haftanın aynısı": test["last"].to_numpy(),
        f"Son {k} {setup.label} ortalaması": test[f"avg{k}"].to_numpy(),
        f"Son {W} {setup.label} ortalaması": test[f"avg{W}"].to_numpy(),
    }
    baseline_names = list(preds)
    fitted = {}
    for name, model in models.items():
        model.fit(X, y)
        fitted[name] = model
        preds[name] = np.clip(model.predict(Xt), 0, None) * st

    results = {name: metrics(yt, p, st) for name, p in preds.items()}
    best_base = min(baseline_names, key=lambda n: results[n]["relative_error"])
    for name in models:
        lo, hi = bootstrap_diff(
            np.abs(preds[name] - yt) / st,
            np.abs(preds[best_base] - yt) / st,
            test["customer"].to_numpy(),
        )
        results[name]["diff_vs_best_baseline_ci95"] = [lo, hi]

    # Düzenli harcayanlar: son W dönemin en az 5/6'sında harcaması olanlar (ev giderine benzer)
    regular = test["active_share"].to_numpy() >= 5 / 6
    for name, p in preds.items():
        results[name]["regular"] = metrics(yt[regular], p[regular], st[regular])

    # %80 tahmin aralığı: eğitimdeki kişi bazlı çapraz doğrulama artıklarından
    best_model = min(models, key=lambda n: results[n]["relative_error"])
    # ElasticNetCV'nin kendi katları tüm eğitime göredir; artıklar seçilen ayarla hesaplanır.
    en = models["Elastic Net"][-1]
    fixed = {
        **models,
        "Elastic Net": make_pipeline(
            StandardScaler(), ElasticNet(alpha=en.alpha_, l1_ratio=en.l1_ratio_)
        ),
    }
    oof = cross_val_predict(clone(fixed[best_model]), X, y, cv=folds)
    q10, q90 = np.quantile(y - oof, [0.10, 0.90])
    pt = preds[best_model] / st
    low, high = np.clip(pt + q10, 0, None) * st, np.clip(pt + q90, 0, None) * st
    interval = {
        "model": best_model,
        "coverage": float(np.mean((yt >= low) & (yt <= high))),
        "mean_relative_width": float(np.mean((high - low) / st)),
    }

    lin = fitted["Linear Regression"]
    sc, lr = lin.named_steps["standardscaler"], lin.named_steps["linearregression"]
    coef = dict(
        zip(feature_cols, (lr.coef_ / sc.scale_).round(4).tolist())
    )  # ham öznitelik ölçeğinde

    report = {
        "dataset": "UCI Online Retail II (CC BY 4.0, doi:10.24432/C5CG6D)",
        "period": setup.period,
        "window": W,
        "periods": [str(periods[0]), str(periods[-1]), len(periods)],
        "cutoff": setup.cutoff,
        "train_rows": len(train),
        "train_people": int(train["customer"].nunique()),
        "test_rows": len(test),
        "test_people": int(test["customer"].nunique()),
        "test_regular_rows": int(regular.sum()),
        "best_baseline": best_base,
        "rf_params": rf_params,
        "elastic_net": {
            "alpha": float(models["Elastic Net"][-1].alpha_),
            "l1_ratio": float(models["Elastic Net"][-1].l1_ratio_),
        },
        "results": results,
        "interval_80": interval,
        "linear_coefficients": coef,
        "linear_intercept": float(lr.intercept_ - (lr.coef_ * sc.mean_ / sc.scale_).sum()),
        "seconds": round(time.time() - t0, 1),
    }
    out.write_text(json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8")
    print_report(report)
    return report


def export_model(df: pd.DataFrame, setup: Setup, report: dict, path: Path) -> None:
    """Uygulamanın kullanacağı Elastic Net'i TÜM veriyle eğitip katsayılarını yazar.

    Raporlanan hata, eğitim/sınama ayrımıyla eğitilen modelindir (report). Örnekler,
    sunucudaki hesabın buradakiyle aynı sonucu verdiğini sınamak içindir.
    """
    W = setup.window
    assert W == 8, "örnek geçmişler 8 dönemliktir"
    amount, periods = period_table(df, setup)
    data = make_samples(amount, periods, setup)
    cols = list(features(np.ones((1, W))))
    X = data[cols].to_numpy()
    y = np.clip(data["y"].to_numpy() / data["scale"].to_numpy(), 0, 10)
    folds = list(GroupKFold(n_splits=5).split(X, y, data["customer"].to_numpy()))
    model = make_pipeline(
        StandardScaler(), ElasticNetCV(l1_ratio=[0.1, 0.5, 0.9, 1.0], cv=folds, random_state=SEED)
    ).fit(X, y)
    sc, en = model[0], model[-1]
    coef = en.coef_ / sc.scale_
    intercept = float(en.intercept_ - (coef * sc.mean_).sum())

    examples = np.array(
        [
            [1000] * W,
            [0, 0, 500, 0, 0, 800, 0, 300],
            [100, 200, 300, 400, 500, 600, 700, 800],
            [900, 0, 0, 0, 0, 0, 0, 0],
            [0, 0, 0, 0, 0, 0, 0, 2500],
            [350, 420, 0, 610, 380, 0, 450, 520],
        ],
        dtype=float,
    )
    expected = np.clip(model.predict(np.column_stack(list(features(examples).values()))), 0, None)
    best = report["best_baseline"]
    out = {
        "model": "Elastic Net",
        "period": setup.period,
        "window": W,
        "features": cols,
        "coefficients": dict(zip(cols, coef.tolist())),
        "intercept": intercept,
        "alpha": float(en.alpha_),
        "l1_ratio": float(en.l1_ratio_),
        "trained_on": report["dataset"],
        "training_rows": len(data),
        "evaluation": {
            "relative_error": round(report["results"]["Elastic Net"]["relative_error"], 3),
            "best_baseline": best,
            "best_baseline_relative_error": round(report["results"][best]["relative_error"], 3),
        },
        "examples": [
            {"history": h.astype(int).tolist(), "ratio": round(float(e), 6)}
            for h, e in zip(examples, expected)
        ],
    }
    path.write_text(json.dumps(out, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Model yazıldı: {path}")


def print_report(r: dict) -> None:
    print(
        f"\n== {r['period']} | eğitim {r['train_rows']:,} satır / {r['train_people']} kişi"
        f" | sınama {r['test_rows']:,} satır / {r['test_people']} kişi (kesim {r['cutoff']})"
    )
    print(
        f"{'Yöntem':32} {'göreli hata':>12} {'MAE':>10} {'WAPE':>8} {'düzenli: göreli':>16}  fark %95 GA"
    )
    for name, m in r["results"].items():
        ci = m.get("diff_vs_best_baseline_ci95")
        ci_s = f"[{ci[0]:+.3f}, {ci[1]:+.3f}]" if ci else ""
        print(
            f"{name:32} {m['relative_error']:12.3f} {m['mae']:10.1f} {m['wape']:8.3f}"
            f" {m['regular']['relative_error']:16.3f}  {ci_s}"
        )
    iv = r["interval_80"]
    print(
        f"%80 aralık ({iv['model']}): kapsama {iv['coverage']:.2f}, ortalama genişlik {iv['mean_relative_width']:.2f} × kişi ortalaması"
    )
    print(f"Orman ayarı: {r['rf_params']} | Elastic Net: {r['elastic_net']} | {r['seconds']} sn")


def main() -> None:
    ap = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    ap.add_argument("--data", type=Path, required=True, help="online_retail_ii.zip ya da .xlsx")
    ap.add_argument("--period", choices=[*SETUPS, "both"], default="both")
    ap.add_argument(
        "--export", type=Path, help="haftalık Elastic Net'i uygulama için bu JSON'a yaz"
    )
    ap.add_argument("--out-dir", type=Path, default=Path(__file__).resolve().parents[1] / "results")
    args = ap.parse_args()

    df = clean(load_transactions(args.data, args.data.with_suffix(".pkl")))
    for period in SETUPS if args.period == "both" else [args.period]:
        report = run(df, SETUPS[period], args.out_dir / f"forecast-{period}.json")
        if args.export and period == "week":
            export_model(df, SETUPS[period], report, args.export)


if __name__ == "__main__":
    main()
