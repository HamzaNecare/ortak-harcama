"""İstek sınırı (rate limit) — kayan pencere.

Neye karşı (OWASP API4: sınırsız kaynak tüketimi, API2: kimlik doğrulama):
- Şifre deneme (brute force): giriş hem IP hem e-posta başına sınırlanır; saldırgan IP
  değiştirse de tek bir hesaba sınırsız deneme yapamaz.
- Davet kodu tahmini: gruba katılma kullanıcı başına sınırlanır.
- Toplu hesap açma: kayıt IP başına sınırlanır.
- Yapay zekâ kotasının/faturasının tüketilmesi: kullanıcı başına ve toplamda sınırlanır.

Sayaçlar süreç belleğindedir; tek süreçli dağıtım için yeterlidir. Birden çok
süreç/sunucu kullanılırsa aynı arayüzle Redis tabanlı bir sayaca geçilmelidir.
"""

import math
import threading
import time
from collections import deque
from collections.abc import Callable
from dataclasses import dataclass

from fastapi import HTTPException, Request, status

from app.core.config import get_settings


@dataclass(frozen=True)
class Rule:
    limit: int
    window_s: int


# Kural adları → (pencere içinde izin verilen istek, pencere saniyesi)
RULES: dict[str, Rule] = {
    "login-ip": Rule(20, 60),
    "login-email": Rule(10, 15 * 60),
    "register-ip": Rule(10, 60 * 60),
    "join-user": Rule(20, 60 * 60),
    "payment-user": Rule(30, 60),
    "receipt-ai-user": Rule(20, 60 * 60),
    # Tüm kullanıcılar için ortak günlük tavan (çok hesap açılsa da aşılmaz)
    "receipt-ai-all": Rule(200, 24 * 60 * 60),
}


class RateLimiter:
    def __init__(self, clock: Callable[[], float] = time.monotonic):
        self._clock = clock
        self._hits: dict[tuple[str, str], deque[float]] = {}
        self._lock = threading.Lock()

    def hit(self, rule_name: str, key: str) -> None:
        """İsteği sayar; sınır aşıldıysa 429 fırlatır (aşan istek sayılmaz)."""
        if not get_settings().rate_limit_enabled:
            return
        rule = RULES[rule_name]
        now = self._clock()
        with self._lock:
            q = self._hits.setdefault((rule_name, key), deque())
            while q and q[0] <= now - rule.window_s:
                q.popleft()
            if len(q) >= rule.limit:
                retry = max(1, math.ceil(q[0] + rule.window_s - now))
                raise HTTPException(
                    status.HTTP_429_TOO_MANY_REQUESTS,
                    f"Çok fazla deneme yapıldı. {_human(retry)} sonra tekrar dene.",
                    headers={"Retry-After": str(retry)},
                )
            q.append(now)
            if len(self._hits) > 50_000:  # bellek sınırı: süresi dolmuş anahtarları at
                self._sweep(now)

    def _sweep(self, now: float) -> None:
        for k in [k for k, q in self._hits.items() if not q or q[-1] <= now - RULES[k[0]].window_s]:
            del self._hits[k]

    def reset(self) -> None:
        with self._lock:
            self._hits.clear()


def _human(seconds: int) -> str:
    return f"{seconds} saniye" if seconds < 60 else f"{math.ceil(seconds / 60)} dakika"


def client_ip(request: Request) -> str:
    # Ters vekil (proxy) arkasında gerçek IP'yi uvicorn --proxy-headers doldurur
    return request.client.host if request.client else "bilinmiyor"


limiter = RateLimiter()
