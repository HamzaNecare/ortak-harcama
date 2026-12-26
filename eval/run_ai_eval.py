"""Yapay zekâ ile fiş okumayı veri setinde ölçer (ML Kit + ayrıştırıcı ile karşılaştırmak için).

Uygulamanın kullandığı okuyucunun AYNISINI (backend/app/receipts) her görüntüde çalıştırır ve
çıktıyı kaydeder; puanlama, ML Kit ile aynı ölçütleri kullanan evaluate.dart'tadır.

    # Telefonun fotoğrafla birlikte gönderdiği yazı alanı ve yönü (ML Kit çıktısından)
    cd packages/receipt_parser
    dart run bin/regions.dart ../../eval/ocr/mlkit-scu-dev > ../../eval/ocr/regions-scu-dev.json
    cd ../..
    backend/.venv/Scripts/python eval/run_ai_eval.py --reader local \
        --images dataset/external/scu/dev/images --regions eval/ocr/regions-scu-dev.json \
        --out eval/ocr/local-scu-dev
    cd packages/receipt_parser
    dart run bin/evaluate.dart --ocr ../../eval/ocr/local-scu-dev \
        --labels ../../dataset/external/scu/dev/labels --out ../../eval/results/local-scu-dev.json

--reader local: bu bilgisayardaki Ollama modeli (OLLAMA_MODEL, backend/.env); fotoğraf dışarı
çıkmaz. --reader gemini: GEMINI_API_KEY gerekir ve görüntüler Google'a GÖNDERİLİR: yalnızca
kişisel bilgileri karartılmış fişleri kullan (dataset/images), dataset/raw klasörünü değil.
Daha önce okunan fişler atlanır; kota dolarsa ertesi gün aynı komutla kaldığı yerden sürer.
İstekler eşzamanlı yürür ama en az --delay saniye arayla başlar (dakikalık sınır); geçici
yoğunlukta (503) fiş yeniden denenir. Süre, yalnızca başarılı isteğin süresidir.
Gemini'de uygulamadan tek fark zaman aşımıdır: ücretsiz katmanda günde 20 istek hakkı olduğundan geç
gelen yanıt atılmaz, süresiyle kaydedilir (uygulama 40 sn bekler; aşanlar rapora yazılır).
"""

import argparse
import json
import sys
import threading
import time
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "backend"))

from app.core.config import get_settings  # noqa: E402
from app.receipts.image import InvalidImage, TextRegion, clean_receipt_image  # noqa: E402
from app.receipts.local_reader import OllamaReader  # noqa: E402
from app.receipts.reader import (  # noqa: E402
    GeminiReader,
    NotAReceipt,
    QuotaExceeded,
    ReaderUnavailable,
)

IMAGE_EXT = {".jpg", ".jpeg", ".png", ".webp"}
EMPTY = {
    "merchant": None, "items": [], "total_kurus": None, "discount_kurus": 0, "service_kurus": 0,
}  # fmt: skip

TIMEOUT_S = 150
RETRY_WAITS_S = (60, 300)  # geçici yoğunluk (503); her deneme günlük haktan yiyebilir
QUOTA_WAIT_S = 65  # 429: dakikalık sınırsa geçer; bir daha gelirse günlük sınırdır, durulur


class Pacer:
    """İsteklerin başlangıçları arasında en az `gap_s` saniye bırakır (bütün iş parçacıkları)."""

    def __init__(self, gap_s: float) -> None:
        self._gap, self._next, self._lock = gap_s, 0.0, threading.Lock()

    def wait(self) -> None:
        with self._lock:
            start = max(time.monotonic(), self._next)
            self._next = start + self._gap
        time.sleep(max(0.0, start - time.monotonic()))


def run(
    images: Path,
    out: Path,
    reader,
    delay_s: float,
    workers: int = 4,
    limit: int | None = None,
    regions: dict[str, TextRegion | None] | None = None,
) -> int:
    if (ROOT / "dataset" / "raw").resolve() in [images.resolve(), *images.resolve().parents]:
        print("dataset/raw karartılmamış fotoğraflar içindir; gönderilmez.")
        return 2
    out.mkdir(parents=True, exist_ok=True)
    paths = [p for p in sorted(images.iterdir()) if p.suffix.lower() in IMAGE_EXT][:limit]
    todo = [p for p in paths if not (out / f"{p.stem}.json").exists()]
    print(f"{len(paths)} fişin {len(todo)} tanesi okunacak ({reader.model})", flush=True)
    pacer, stop = Pacer(delay_s), threading.Event()

    def save(path: Path, receipt: dict, elapsed_ms: int) -> None:
        result = {
            "id": path.stem, "engine": reader.model, "elapsed_ms": elapsed_ms, "receipt": receipt,
        }  # fmt: skip
        (out / f"{path.stem}.json").write_text(
            json.dumps(result, ensure_ascii=False, indent=1), encoding="utf-8"
        )

    def read_one(path: Path) -> None:
        quota_hit = False
        for wait_s in (*RETRY_WAITS_S, None):
            pacer.wait()
            if stop.is_set():
                return
            started = time.monotonic()
            try:
                region = (regions or {}).get(path.stem)
                draft = reader.read(clean_receipt_image(path.read_bytes(), region))
                receipt = draft.model_dump(exclude={"model", "elapsed_ms"})
                elapsed_ms = draft.elapsed_ms
                print(f"  {path.stem}: {len(receipt['items'])} kalem, {elapsed_ms} ms", flush=True)
            except (NotAReceipt, InvalidImage) as e:
                # Okunamayan fiş ölçümden çıkarılmaz, yanlış sayılır; yoksa sonuç şişer
                receipt, elapsed_ms = EMPTY, round((time.monotonic() - started) * 1000)
                print(f"  {path.stem}: okunamadı ({e})", flush=True)
            except ReaderUnavailable as e:
                quota = isinstance(e, QuotaExceeded)
                if stop.is_set():
                    return
                if getattr(reader, "provider", None) == "server" and reader.available():
                    # Yerel model açık ama süresinde bitiremedi: uygulamada da okunamaz, yanlıştır
                    receipt, elapsed_ms = EMPTY, round((time.monotonic() - started) * 1000)
                    print(f"  {path.stem}: süresinde okunamadı", flush=True)
                    save(path, receipt, elapsed_ms)
                    return
                if wait_s is None or (quota and quota_hit):
                    stop.set()
                    print(f"  {path.stem}: {e}", flush=True)
                    return
                quota_hit = quota_hit or quota
                wait_s = QUOTA_WAIT_S if quota else wait_s
                kind = "sınır" if quota else "yoğunluk"
                print(f"  {path.stem}: {kind}, {wait_s} sn sonra yeniden", flush=True)
                stop.wait(wait_s)
                continue
            save(path, receipt, elapsed_ms)
            return

    with ThreadPoolExecutor(workers) as pool:
        list(pool.map(read_one, todo))
    if stop.is_set():
        print("Durduruldu; aynı komut kaldığı yerden sürdürür.")
        return 1
    return 0


def main() -> int:
    ap = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    ap.add_argument("--images", required=True, type=Path)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--delay", type=float, default=7, help="istek başlangıçları arası (sn)")
    ap.add_argument("--workers", type=int, default=4, help="eşzamanlı istek sayısı")
    ap.add_argument("--reader", choices=("gemini", "local"), default="gemini")
    ap.add_argument("--regions", type=Path, help="bin/regions.dart çıktısı")
    ap.add_argument("--limit", type=int, help="klasörün yalnızca ilk N fişi")
    a = ap.parse_args()
    s = get_settings()
    regions = None
    if a.regions:
        raw = json.loads(a.regions.read_text(encoding="utf-8"))
        regions = {k: TextRegion(**v) if v else None for k, v in raw.items()}
    if a.reader == "local":
        reader = OllamaReader(s.ollama_model, s.ollama_url)
        if not reader.available():
            print("Ollama kapalı ya da OLLAMA_MODEL (backend/.env) indirilmemiş.")
            return 2
        return run(a.images, a.out, reader, 0, 1, a.limit, regions)  # ekran kartı tek iş yapar
    key = s.gemini_api_key.get_secret_value().strip()
    if not key:
        print("GEMINI_API_KEY tanımlı değil (backend/.env).")
        return 2
    reader = GeminiReader(key, s.gemini_model, timeout_s=TIMEOUT_S)
    return run(a.images, a.out, reader, a.delay, a.workers, a.limit, regions)


if __name__ == "__main__":
    sys.exit(main())
