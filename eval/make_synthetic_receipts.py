"""Değerlendirme ardışık düzenini sınamak için SENTETİK fiş görüntüleri + etiketleri üretir.

Bunlar gerçek veri setinin yerini TUTMAZ (öneri formu: ≥50 gerçek fiş). Amaç, cihazda
OCR → ayrıştırma → puanlama zincirinin uçtan uca çalıştığını göstermektir.

    python eval/make_synthetic_receipts.py --out eval/synthetic --count 12

Çıktı: <out>/images/sXXX.jpg ve <out>/labels/sXXX.json (dataset/README.md şeması)
"""

import argparse
import json
import random
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter, ImageFont

PRODUCTS = [
    ("SÜT 1 L", 3450), ("EKMEK", 1250), ("YUMURTA 10'LU", 8990), ("PEYNİR BEYAZ", 14950),
    ("ZEYTİN SİYAH", 11900), ("ÇAY 1 KG", 21900), ("ŞEKER 1 KG", 4290), ("MAKARNA", 1975),
    ("PİRİNÇ 1 KG", 6450), ("AYÇİÇEK YAĞI 1 L", 8990), ("DETERJAN 3 KG", 18990),
    ("SU 5 L", 3250), ("YOĞURT 1 KG", 5490), ("TAVUK GÖĞÜS", 15990), ("ÇİKOLATA", 2750),
]
WEIGHED = [("DOMATES", 4990), ("SALATALIK", 3990), ("MUZ", 6990), ("ELMA", 3490)]
DISHES = [("LAHMACUN", 6000), ("ADANA KEBAP", 28000), ("AYRAN", 2500), ("ÇOBAN SALATA", 9000),
          ("KÜNEFE", 15000), ("MERCİMEK ÇORBASI", 8500), ("PİDE", 18000), ("ÇAY", 1500)]

WIDTH = 34  # karakter


def fmt(kurus: int) -> str:
    lira, k = divmod(abs(kurus), 100)
    s = f"{lira:,}".replace(",", ".") + f",{k:02d}"
    return ("-" if kurus < 0 else "") + s


def row(label: str, amount: str) -> str:
    return label + " " * max(1, WIDTH - len(label) - len(amount)) + amount


def market(rng: random.Random, idx: int):
    lines = ["ÖRNEK MARKET A.Ş.", "ATATÜRK CAD. NO:12", f"TARİH: 1{idx % 9}.11.2026  SAAT: 18:4{idx % 10}",
             f"FİŞ NO: {1000 + idx}", ""]
    items, discount_total = [], 0
    for _ in range(rng.randint(3, 8)):
        if rng.random() < 0.25:
            name, unit = rng.choice(WEIGHED)
            qty = round(rng.uniform(0.3, 2.5), 3)
            total = round(qty * unit)
            lines.append(f"{str(qty).replace('.', ',')} KG X {fmt(unit)}")
        else:
            name, unit = rng.choice(PRODUCTS)
            qty = rng.choice([1, 1, 1, 2, 3])
            total = qty * unit
            if qty > 1:
                lines.append(f"{qty} AD X {fmt(unit)}")
        lines.append(row(f"{name} %{rng.choice([1, 10, 20])}", "*" + fmt(total)))
        item = {"name": name, "qty": qty, "unit_price_kurus": unit, "line_total_kurus": total}
        if rng.random() < 0.15 and total > 1000:
            d = rng.randint(100, total // 4)
            lines.append(row("İNDİRİM", "*" + fmt(-d)))
            item["line_total_kurus"] = total - d  # kaleme ait indirim (ayrıştırıcıyla aynı kural)
            discount_total += d
        items.append(item)
    total = sum(i["line_total_kurus"] for i in items)
    lines += [row("TOPKDV", "*" + fmt(round(total * 0.09))), row("TOPLAM", "*" + fmt(total)),
              row("KREDİ KARTI", "*" + fmt(total)), "", "*** MALİ DEĞERİ YOKTUR ***"]
    return lines, items, total, 0, "zincir_market"


def restaurant(rng: random.Random, idx: int):
    lines = ["LEZZET LOKANTASI", f"MASA: {rng.randint(1, 30)}   ADİSYON: {500 + idx}", ""]
    items = []
    for name, unit in rng.sample(DISHES, rng.randint(2, 5)):
        qty = rng.choice([1, 1, 2])
        label = f"{name} {qty} AD" if qty > 1 else name
        lines.append(row(label, fmt(qty * unit)))
        items.append({"name": name, "qty": qty, "unit_price_kurus": unit,
                      "line_total_kurus": qty * unit})
    subtotal = sum(i["line_total_kurus"] for i in items)
    service = round(subtotal * 0.1)
    total = subtotal + service
    lines += [row("SERVİS %10", fmt(service)), row("TOPLAM", fmt(total)),
              row("NAKİT", fmt(total + 500)), row("PARA ÜSTÜ", fmt(500))]
    return lines, items, total, service, "restoran"


def render(lines: list[str], rng: random.Random, path: Path, font: ImageFont.FreeTypeFont) -> None:
    line_h, pad = 40, 50
    w = int(font.getlength("M" * WIDTH)) + 2 * pad
    h = line_h * len(lines) + 2 * pad
    paper = rng.randint(225, 250)
    ink = rng.randint(20, 90)  # yüksek değer = solmuş termal kâğıt
    img = Image.new("L", (w, h), paper)
    d = ImageDraw.Draw(img)
    for i, text in enumerate(lines):
        d.text((pad, pad + i * line_h), text, fill=ink, font=font)
    img = img.rotate(rng.uniform(-2.5, 2.5), expand=True, fillcolor=paper, resample=Image.BICUBIC)
    img = img.filter(ImageFilter.GaussianBlur(rng.uniform(0.3, 1.0)))
    noise = Image.effect_noise(img.size, rng.uniform(6, 18))
    img = Image.blend(img, noise.convert("L"), 0.08)
    img.convert("RGB").save(path, "JPEG", quality=rng.randint(70, 90))


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--out", type=Path, default=Path("eval/synthetic"))
    ap.add_argument("--count", type=int, default=12)
    ap.add_argument("--seed", type=int, default=7)
    ap.add_argument("--font", default="C:/Windows/Fonts/consola.ttf")
    a = ap.parse_args()

    rng = random.Random(a.seed)
    font = ImageFont.truetype(a.font, 30)
    (a.out / "images").mkdir(parents=True, exist_ok=True)
    (a.out / "labels").mkdir(parents=True, exist_ok=True)
    for idx in range(1, a.count + 1):
        rid = f"s{idx:03d}"
        kind = market if rng.random() < 0.7 else restaurant
        lines, items, total, service, store = kind(rng, idx)
        render(lines, rng, a.out / "images" / f"{rid}.jpg", font)
        label = {"id": rid, "store_type": store, "condition": ["sentetik"], "items": items,
                 "discount_kurus": 0, "service_kurus": service, "total_kurus": total}
        (a.out / "labels" / f"{rid}.json").write_text(
            json.dumps(label, ensure_ascii=False, indent=1), encoding="utf-8")
    print(f"{a.count} sentetik fiş: {a.out}")


if __name__ == "__main__":
    main()
