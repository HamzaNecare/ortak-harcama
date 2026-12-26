"""Uygulamadaki akışın sonucunu hesaplar: önce ML Kit; kalemler toplamı tutmuyorsa yapay zekâ.

İki ayrı ölçümün fiş bazındaki puanlarından üretir, yeniden okuma yapmaz:

    python eval/combine_results.py eval/results/mlkit-scu-holdout.json \
        eval/results/local-scu-holdout.json eval/results/combined-scu-holdout.json

Yapay zekâya gönderilen fişlerde süre, iki okumanın toplamıdır.
"""

import json
import statistics
import sys
from pathlib import Path


def main(mlkit: str, ai: str, out: str) -> None:
    first, second = (
        {r["id"]: r for r in json.loads(Path(p).read_text(encoding="utf-8"))["per_receipt"]}
        for p in (mlkit, ai)
    )
    if first.keys() != second.keys():
        sys.exit("İki ölçüm aynı fişlerden oluşmuyor.")
    rows = []
    for id_, m in first.items():
        a = second[id_]
        sent = not m["consistent"]
        row = {**(a if sent else m), "sent_to_ai": sent}
        row["ocr_ms"] = m["ocr_ms"] + (a["ocr_ms"] if sent else 0)
        rows.append(row)

    def total(key: str) -> int:
        return sum(r[key] for r in rows)

    n, labeled, correct = len(rows), total("labeled_lines"), total("correct_lines")
    times = sorted(r["ocr_ms"] for r in rows)
    precision, recall = correct / total("predicted_lines"), correct / labeled
    report = {
        "receipts": n,
        "sent_to_ai": total("sent_to_ai"),
        "total_accuracy": total("total_correct") / n,
        "line_accuracy": recall,
        "precision": precision,
        "f1": 2 * precision * recall / (precision + recall),
        "consistent_rate": total("consistent") / n,
        # Kullanıcının farkına varamayacağı hata: kalemler toplamı tutuyor ama toplam yanlış
        "consistent_but_wrong_total": sum(r["consistent"] and not r["total_correct"] for r in rows),
        "median_ms": round(statistics.median(times)),
        "p90_ms": times[max(0, round(0.9 * n) - 1)],
        "per_receipt": rows,
    }
    Path(out).write_text(json.dumps(report, indent=1), encoding="utf-8")
    print(json.dumps({k: v for k, v in report.items() if k != "per_receipt"}, indent=1))


if __name__ == "__main__":
    main(*sys.argv[1:])
