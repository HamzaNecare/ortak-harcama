"""SCU-CENG Türkçe fiş veri setini bizim etiket biçimimize çevirir ve denetler.

Kaynak: https://github.com/SCU-CENG/Receipt-Dataset (MIT lisansı; 1.068 fiş fotoğrafı).
İndirme (yalnızca fotoğraflar ve etiketler, yaklaşık 2,1 GB; klasör git'e girmez):

    git clone --filter=blob:none --sparse --depth 1 \
        https://github.com/SCU-CENG/Receipt-Dataset.git dataset/external/scu-receipts
    cd dataset/external/scu-receipts
    git sparse-checkout set "Original Image" "Infromation Extraction Json"

Sonra:

    backend/.venv/Scripts/python -I eval/prepare_scu.py

Ne yapar:
1. Her etiketi okur; toplamı ve satır tutarlarını kuruşa çevirir.
2. İndirim etiketlenmemiştir: satırların toplamı fiş toplamından büyükse fark indirim sayılır
   (`discount_inferred`). Satırları toplamdan az tutan, tutarı okunamayan ya da fotoğrafı
   açılamayan fişler ayıklanır (nedenleriyle raporlanır).
3. Uygun fişlerden sabit bir rastgelelikle, tek ve çok satırlı fişlerin oranını koruyarak
   örnek seçer: geliştirme (ayrıştırıcıyı iyileştirirken bakılır) ve saklı (yalnızca son
   ölçümde kullanılır) kümeler, 100'er fiş.
4. Seçilen fotoğrafları ve dataset/README.md şemasındaki etiketleri
   dataset/external/scu/{dev,holdout}/{images,labels} altına yazar.

Etiketlerde adet çoğunlukla boştur; boşsa "qty" null yazılır ve değerlendirmede satırın
adedi denetlenmez (satır doğruluğu = ad + satır tutarı).
"""

import argparse
import json
import random
import re
import shutil
from collections import Counter
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parents[1]
SRC = ROOT / "dataset" / "external" / "scu-receipts"
OUT = ROOT / "dataset" / "external" / "scu"
REPORT = ROOT / "eval" / "results" / "scu-labels-check.json"
SEED = 20261215
IMAGE_EXT = {".jpg", ".jpeg", ".png"}  # bmp ve tif telefonda karşılaşılan biçimler değil


def kurus(text: str) -> int | None:
    """ "70.00", "1.234,56", "1234,5" → kuruş. Okunamazsa None."""
    s = re.sub(r"[\s₺]|TL|TRY", "", str(text or ""), flags=re.IGNORECASE)
    if not s or not re.fullmatch(r"-?[\d.,]+", s):
        return None
    if "," in s and "." in s:  # sondaki ayırıcı ondalıktır
        dec = max(s.rfind(","), s.rfind("."))
        s = re.sub(r"[.,]", "", s[:dec]) + "." + s[dec + 1 :]
    elif "," in s:
        s = s.replace(",", ".")
    if s.count(".") > 1:
        return None
    try:
        return round(float(s) * 100)
    except ValueError:
        return None


def quantity(text: str) -> float | None:
    s = str(text or "").strip().replace(",", ".")
    try:
        q = float(s)
    except ValueError:
        return None
    return q if q > 0 else None


def check(label_file: Path, images: dict[str, Path]) -> tuple[dict | None, str | None]:
    """Bizim biçimimizde etiket ya da ayıklanma nedeni."""
    rid = label_file.stem
    image = images.get(rid)
    if image is None:
        return None, "fotoğraf yok"
    if image.suffix.lower() not in IMAGE_EXT:
        return None, f"biçim {image.suffix.lower()}"
    try:
        with Image.open(image) as im:
            im.verify()
    except (OSError, SyntaxError, ValueError):  # Pillow bozuk dosyada bunları atar
        return None, "fotoğraf açılamıyor"
    try:
        raw = json.loads(label_file.read_text(encoding="utf-8-sig"))
    except (UnicodeDecodeError, json.JSONDecodeError):
        return None, "etiket okunamıyor"
    total = kurus(raw.get("total_amount"))
    if total is None or total <= 0:
        return None, "toplam okunamıyor"
    items = []
    for it in raw.get("item_list") or []:
        amount = kurus(it.get("amount"))
        name = str(it.get("name") or "").strip()
        if amount is None or not name:
            return None, "satır tutarı ya da adı eksik"
        items.append(
            {"name": name, "qty": quantity(it.get("quantity")), "line_total_kurus": amount}
        )
    if not items:
        return None, "ürün satırı yok"
    discount = sum(i["line_total_kurus"] for i in items) - total
    if discount < 0:
        return None, "satırlar toplamdan az"
    return {
        "id": rid,
        "source": "SCU-CENG/Receipt-Dataset",
        "company": raw.get("company") or None,
        "store_type": None,
        "condition": [],
        "items": items,
        "discount_kurus": discount,
        "discount_inferred": discount > 0,
        "service_kurus": 0,
        "total_kurus": total,
    }, None


def main() -> None:
    ap = argparse.ArgumentParser(
        description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter
    )
    ap.add_argument("--dev", type=int, default=100)
    ap.add_argument("--holdout", type=int, default=100)
    args = ap.parse_args()

    images = {p.stem: p for p in (SRC / "Original Image").iterdir() if p.is_file()}
    labels = sorted((SRC / "Infromation Extraction Json").glob("*.json"))
    good, reasons = [], Counter()
    for f in labels:
        label, reason = check(f, images)
        if label:
            good.append(label)
        else:
            reasons[reason] += 1

    # Tek ve çok satırlı fişler ayrı karıştırılır; her küme ikisini veri setindeki oranda
    # alır. Yoksa küçük bir küme şans eseri tek satırlı fişlerle dolup satır ölçümünü bozar.
    rng = random.Random(SEED)
    groups = [
        sorted((x for x in good if (len(x["items"]) == 1) == single), key=lambda x: x["id"])
        for single in (True, False)
    ]
    for g in groups:
        rng.shuffle(g)
    share = len(groups[0]) / len(good)
    splits, taken = {}, [0, 0]
    for split, size in (("dev", args.dev), ("holdout", args.holdout)):
        n_single = round(size * share)
        rows = []
        for i, n in enumerate((n_single, size - n_single)):
            rows += groups[i][taken[i] : taken[i] + n]
            taken[i] += n
        splits[split] = sorted(rows, key=lambda x: x["id"])
    if OUT.exists():
        shutil.rmtree(OUT)
    for split, rows in splits.items():
        (OUT / split / "images").mkdir(parents=True)
        (OUT / split / "labels").mkdir(parents=True)
        for label in rows:
            src = images[label["id"]]
            shutil.copy2(src, OUT / split / "images" / f"{label['id']}{src.suffix.lower()}")
            (OUT / split / "labels" / f"{label['id']}.json").write_text(
                json.dumps(label, ensure_ascii=False, indent=2), encoding="utf-8"
            )

    lines = [len(x["items"]) for x in good]
    report = {
        "source": "https://github.com/SCU-CENG/Receipt-Dataset (MIT)",
        "labels": len(labels),
        "images": len(images),
        "usable": len(good),
        "excluded": dict(reasons.most_common()),
        "usable_lines": sum(lines),
        "usable_single_line": sum(n == 1 for n in lines),
        "usable_with_discount": sum(x["discount_kurus"] > 0 for x in good),
        "usable_qty_labeled_lines": sum(i["qty"] is not None for x in good for i in x["items"]),
        "seed": SEED,
        "dev": [x["id"] for x in splits["dev"]],
        "holdout": [x["id"] for x in splits["holdout"]],
    }
    REPORT.write_text(json.dumps(report, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(
        json.dumps(
            {k: v for k, v in report.items() if k not in ("dev", "holdout")},
            ensure_ascii=False,
            indent=2,
        )
    )


if __name__ == "__main__":
    main()
