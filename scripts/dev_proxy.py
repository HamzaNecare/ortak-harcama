"""Geliştirme proxy'si: Flutter web derlemesini ve API'yi TEK adresten sunar.

    /           → app/build/web (statik dosyalar)
    /api/...    → http://127.0.0.1:8000/... (FastAPI)

Neden: telefondan tünel (Cloudflare) ya da yerel ağ üzerinden erişirken uygulama ile API aynı
kökenden gelir; CORS gerekmez ve tünel adresi değişse bile web derlemesi yeniden yapılmaz
(uygulama `--dart-define=API_BASE_URL=same-origin` ile derlenir → `<sayfa-kökeni>/api`).

Yalnızca geliştirme içindir; üretimde API doğrudan HTTPS ile sunulur (docs/dagitim.md).

    python scripts/dev_proxy.py [--port 8080] [--api http://127.0.0.1:8000]
"""

import argparse
import http.client
import http.server
from functools import partial
from pathlib import Path
from urllib.parse import urlsplit

ROOT = Path(__file__).resolve().parents[1]
WEB_DIR = ROOT / "app" / "build" / "web"

# Bağlantıya özgü başlıklar aktarılmaz (RFC 9110 §7.6.1)
HOP_BY_HOP = {
    "connection", "keep-alive", "proxy-authenticate", "proxy-authorization",
    "te", "trailer", "transfer-encoding", "upgrade", "host", "content-length",
}
# API şeması tünel üzerinden dışarıya listelenmez
BLOCKED = ("/api/docs", "/api/redoc", "/api/openapi.json")


class Handler(http.server.SimpleHTTPRequestHandler):
    api: tuple[str, int]

    def end_headers(self) -> None:
        if not self.path.startswith("/api/"):
            # Telefondaki tarayıcı eski derlemeyi önbellekten göstermesin
            self.send_header("Cache-Control", "no-cache")
        super().end_headers()

    def do_GET(self) -> None:
        self._dispatch(super().do_GET)

    def do_HEAD(self) -> None:
        self._dispatch(super().do_HEAD)

    def do_POST(self) -> None:
        self._dispatch(None)

    def do_PUT(self) -> None:
        self._dispatch(None)

    def do_PATCH(self) -> None:
        self._dispatch(None)

    def do_DELETE(self) -> None:
        self._dispatch(None)

    def do_OPTIONS(self) -> None:
        self._dispatch(None)

    def _dispatch(self, static) -> None:
        if self.path.startswith("/api/") or self.path == "/api":
            if self.path.startswith(BLOCKED):
                self.send_error(404)
                return
            self._proxy()
        elif static is not None:
            static()
        else:
            self.send_error(405)

    def _proxy(self) -> None:
        target = self.path[len("/api"):] or "/"
        length = int(self.headers.get("Content-Length") or 0)
        body = self.rfile.read(length) if length else None
        headers = {k: v for k, v in self.headers.items() if k.lower() not in HOP_BY_HOP}
        # Uvicorn 127.0.0.1'den gelen X-Forwarded-For'a güvenir: istek sınırları gerçek
        # istemci IP'sine göre işler (tünel bu başlığı zaten ekler).
        headers.setdefault("X-Forwarded-For", self.client_address[0])
        conn = http.client.HTTPConnection(*self.api, timeout=120)  # yapay zekâ ile fiş okuma uzun sürebilir
        try:
            conn.request(self.command, target, body=body, headers=headers)
            res = conn.getresponse()
            data = res.read()
        except OSError:
            # Durum satırı latin-1 olmalı: Türkçe karakter kullanılmaz
            self.send_error(502, "API unreachable (is uvicorn / the database running?)")
            return
        finally:
            conn.close()
        self.send_response(res.status, res.reason)
        for k, v in res.getheaders():
            if k.lower() not in HOP_BY_HOP:
                self.send_header(k, v)
        self.send_header("Content-Length", str(len(data)))
        self.end_headers()
        if self.command != "HEAD":
            self.wfile.write(data)


def main() -> None:
    p = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    p.add_argument("--port", type=int, default=8080)
    p.add_argument("--bind", default="0.0.0.0")
    p.add_argument("--api", default="http://127.0.0.1:8000")
    args = p.parse_args()
    if not (WEB_DIR / "index.html").exists():
        raise SystemExit(f"{WEB_DIR} yok: önce `flutter build web --dart-define=API_BASE_URL=same-origin`")
    api = urlsplit(args.api)
    Handler.api = (api.hostname, api.port or 80)
    server = http.server.ThreadingHTTPServer((args.bind, args.port), partial(Handler, directory=str(WEB_DIR)))
    print(f"Proxy hazır: http://{args.bind}:{args.port}  (web: {WEB_DIR}, API: {args.api})", flush=True)
    server.serve_forever()


if __name__ == "__main__":
    main()
