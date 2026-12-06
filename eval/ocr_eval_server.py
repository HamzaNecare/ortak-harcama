"""OCR değerlendirmesi için küçük yerel sunucu (yalnızca geliştirme).

Cihazdaki test (app/integration_test/ocr_dataset_dump_test.dart):
  GET  /images             → görüntü adlarının JSON listesi
  GET  /images/<ad>        → görüntü baytları
  POST /ocr/<id>           → OCR çıktısı (JSON) → <out>/<id>.json olarak kaydedilir

Cihaz bu sunucuya `adb reverse tcp:8765 tcp:8765` ile 127.0.0.1 üzerinden ulaşır;
böylece emülatörde ve USB'ye bağlı gerçek telefonda aynı şekilde çalışır.
Yalnızca 127.0.0.1'e bağlanır; fiş görüntüleri ağa açılmaz.
"""

import argparse
import json
import re
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
from pathlib import Path

IMAGE_EXT = {".jpg", ".jpeg", ".png", ".webp"}
SAFE_ID = re.compile(r"^[A-Za-z0-9_\-]{1,64}$")


def make_handler(images: Path, out: Path):
    class Handler(BaseHTTPRequestHandler):
        def _send(self, code: int, body: bytes, ctype: str = "application/json") -> None:
            self.send_response(code)
            self.send_header("Content-Type", ctype)
            self.send_header("Content-Length", str(len(body)))
            self.end_headers()
            self.wfile.write(body)

        def do_GET(self):  # noqa: N802
            if self.path == "/images":
                names = sorted(p.name for p in images.iterdir() if p.suffix.lower() in IMAGE_EXT)
                return self._send(200, json.dumps(names).encode())
            if self.path.startswith("/images/"):
                name = self.path.removeprefix("/images/")
                file = images / name
                if "/" in name or "\\" in name or ".." in name or not file.is_file():
                    return self._send(404, b'{"detail":"yok"}')
                return self._send(200, file.read_bytes(), "application/octet-stream")
            return self._send(404, b'{"detail":"yok"}')

        def do_POST(self):  # noqa: N802
            if not self.path.startswith("/ocr/"):
                return self._send(404, b'{"detail":"yok"}')
            receipt_id = self.path.removeprefix("/ocr/")
            if not SAFE_ID.match(receipt_id):
                return self._send(400, b'{"detail":"gecersiz id"}')
            body = self.rfile.read(int(self.headers.get("Content-Length", 0)))
            json.loads(body)  # geçerli JSON mu?
            (out / f"{receipt_id}.json").write_bytes(body)
            print(f"  kaydedildi: {receipt_id}", flush=True)
            return self._send(200, b'{"ok":true}')

        def log_message(self, *args):  # sessiz
            pass

    return Handler


def main() -> None:
    ap = argparse.ArgumentParser()
    ap.add_argument("--images", required=True, type=Path)
    ap.add_argument("--out", required=True, type=Path)
    ap.add_argument("--port", type=int, default=8765)
    a = ap.parse_args()
    a.out.mkdir(parents=True, exist_ok=True)
    server = ThreadingHTTPServer(("127.0.0.1", a.port), make_handler(a.images, a.out))
    print(f"OCR değerlendirme sunucusu: 127.0.0.1:{a.port}  ({a.images} -> {a.out})", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
