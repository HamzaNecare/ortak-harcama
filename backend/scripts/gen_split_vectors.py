"""testdata/split_vectors.json dosyasını üretir.

Bu vektörler Python (sunucu) ve Dart (uygulama önizlemesi) bölüşme motorlarının
birebir aynı sonucu verdiğini doğrular. Motor davranışı BİLEREK değiştirilirse
yeniden üretilir:

    cd backend && .venv/Scripts/python scripts/gen_split_vectors.py
"""

import json
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1]))

from app.services.split import Item, split_equal, split_itemized, split_ratio  # noqa: E402

OUT = Path(__file__).resolve().parents[2] / "testdata" / "split_vectors.json"
# UUID benzeri anahtarlar: eşitlik durumunda sıralamanın iki dilde aynı olduğunu da sınar
PEOPLE = [f"{i:08x}-0000-4000-8000-{i * 7919:012x}" for i in range(1, 13)]


def main() -> None:
    rng = random.Random(20261116)
    cases = []

    # Elle seçilmiş kenar durumları
    cases.append({"type": "EQUAL", "amount": 1000, "people": PEOPLE[:3]})
    cases.append({"type": "EQUAL", "amount": 1, "people": PEOPLE[:5]})
    cases.append({"type": "EQUAL", "amount": 0, "people": PEOPLE[:2]})
    cases.append({"type": "RATIO", "amount": 7, "weights": {PEOPLE[0]: 1, PEOPLE[1]: 2}})
    cases.append(
        {
            "type": "ITEMIZED",
            "items": [
                {"line_total": 500, "weights": {PEOPLE[0]: 1}},
                {"line_total": 300, "weights": {PEOPLE[1]: 1}},
            ],
            "discount": 800,
            "service": 0,
        }
    )
    # Büyük tutar: Dart tarafında 64-bit taşmasını sınar (10^10 × 10^10)
    cases.append(
        {
            "type": "ITEMIZED",
            "items": [
                {"line_total": 9_999_999_999, "weights": {PEOPLE[0]: 1}},
                {"line_total": 9_999_999_997, "weights": {PEOPLE[1]: 3, PEOPLE[2]: 7}},
            ],
            "discount": 9_999_999_998,
            "service": 9_999_999,
        }
    )

    for _ in range(60):
        ppl = rng.sample(PEOPLE, rng.randint(1, len(PEOPLE)))
        cases.append({"type": "EQUAL", "amount": rng.randint(0, 10**7), "people": ppl})
    for _ in range(60):
        ppl = rng.sample(PEOPLE, rng.randint(1, len(PEOPLE)))
        cases.append(
            {
                "type": "RATIO",
                "amount": rng.randint(0, 10**7),
                "weights": {p: rng.randint(1, 10) for p in ppl},
            }
        )
    for _ in range(80):
        ppl = rng.sample(PEOPLE, rng.randint(1, 8))
        items = []
        for _ in range(rng.randint(1, 12)):
            assignees = rng.sample(ppl, rng.randint(1, len(ppl)))
            items.append(
                {
                    "line_total": rng.randint(0, 50_000),
                    "weights": {p: rng.randint(1, 3) for p in assignees},
                }
            )
        subtotal = sum(i["line_total"] for i in items)
        cases.append(
            {
                "type": "ITEMIZED",
                "items": items,
                "discount": rng.randint(0, subtotal // 3),
                "service": rng.randint(0, 5_000) if subtotal else 0,
            }
        )

    for case in cases:
        match case["type"]:
            case "EQUAL":
                case["expected"] = split_equal(case["amount"], case["people"])
            case "RATIO":
                case["expected"] = split_ratio(case["amount"], case["weights"])
            case "ITEMIZED":
                items = [Item(i["line_total"], i["weights"]) for i in case["items"]]
                case["expected"] = split_itemized(items, case["discount"], case["service"])

    OUT.parent.mkdir(exist_ok=True)
    OUT.write_text(
        json.dumps({"cases": cases}, ensure_ascii=False, indent=1) + "\n", encoding="utf-8"
    )
    print(f"{len(cases)} vektor yazildi: {OUT}")


if __name__ == "__main__":
    main()
