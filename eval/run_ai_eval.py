"""Yapay zekâ ile fiş okumayı veri setinde ölçer (ML Kit + ayrıştırıcı ile karşılaştırmak için).

Uygulamanın kullandığı okuyucunun AYNISINI (backend/app/receipts) her görüntüde çalıştırır ve
çıktıyı kaydeder; puanlama, ML Kit ile aynı ölçütleri kullanan evaluate.dart'tadır.

    backend/.venv/Scripts/python eval/run_ai_eval.py --images eval/synthetic/images \
        --out eval/ocr/synthetic-ai
    cd packages/receipt_parser
    dart run bin/evaluate.dart --ocr ../../eval/ocr/synthetic-ai \
        --labels ../../eval/synthetic/labels --out ../../eval/results/synthetic-ai.json

GEMINI_API_KEY backend/.env dosyasından okunur. Görüntüler Google'a GÖNDERİLİR: yalnızca
kişisel bilgileri karartılmış fişleri kullan (dataset/images), dataset/raw klasörünü değil.
Daha önce okunan fişler atlanır; kota dolarsa ertesi gün aynı komutla kaldığı yerden sürer.
"""

import argparse
import json
import sys
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))

from app.receipts.image import InvalidImage, clean_receipt_image  # noqa: E402
from app.receipts.reader import (  # noqa: E402
    NotAReceipt,
    ReaderUnavailable,
    get_receipt_reader,
)

IMAGE_EXT = {".jpg", ".jpeg", ".png", ".webp"}
EMPTY = {"merchant": None, "items": [], "total_kurus": None, "discount_kurus": 0, "service_kurus": 0}


def run(images: Path, out: Path, reader, delay_s: float) -> int:
    if (ROOT / "dataset" / "raw").resolve() in [images.resolve(), *images.resolve().parents]:
        print("dataset/raw karartılmamış fotoğraflar içindir; gönderilmez.")
        return 2
    out.mkdir(parents=True, exist_ok=True)
    todo = [
        p
        for p in sorted(images.iterdir())
        if p.suffix.lower() in IMAGE_EXT and not (out / f"{p.stem}.json").exists()
    ]
    print(f"{len(todo)} fiş okunacak ({reader.model})")
    for n, path in enumerate(todo):
        if n:
            time.sleep(delay_s)  # ücretsiz katmanın dakikalık sınırı
        started = time.monotonic()
        try:
            draft = reader.read(clean_receipt_image(path.read_bytes()))
            receipt = draft.model_dump(exclude={"model", "elapsed_ms"})
            elapsed_ms = draft.elapsed_ms
        except (NotAReceipt, InvalidImage) as e:
            # Okunamayan fiş ölçümden çıkarılmaz, yanlış sayılır; yoksa sonuç şişer
            receipt, elapsed_ms = EMPTY, round((time.monotonic() - started) * 1000)
            print(f"  {path.stem}: okunamadı ({e})")
        except ReaderUnavailable as e:
            print(f"  {path.stem}: {e}\nDurduruldu; aynı komut kaldığı yerden sürdürür.")
            return 1
        else:
            print(f"  {path.stem}: {len(receipt['items'])} kalem, {elapsed_ms} ms")
        (out / f"{path.stem}.json").write_text(
            json.dumps(
                {"id": path.stem, "engine": reader.model, "elapsed_ms": elapsed_ms,
                 "receipt": receipt},
                ensure_ascii=False, indent=1,
            ),
            encoding="utf-8",
        )  # fmt: skip
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--images", required=True, type=Path)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--delay", type=float, default=7, help="istekler arası bekleme (sn)")
    a = ap.parse_args()
    reader = get_receipt_reader()
    if reader is None:
        print("GEMINI_API_KEY tanımlı değil (backend/.env).")
        return 2
    return run(a.images, a.out, reader, a.delay)


if __name__ == "__main__":
    sys.exit(main())
