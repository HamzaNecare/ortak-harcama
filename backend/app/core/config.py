from functools import lru_cache
from pathlib import Path
from typing import Literal

from pydantic import SecretStr, model_validator
from pydantic_settings import BaseSettings, SettingsConfigDict

# backend/.env — sunucu hangi klasörden başlatılırsa başlatılsın bulunur
ENV_FILE = Path(__file__).resolve().parents[2] / ".env"

_DEV_JWT_SECRET = "gelistirme-icin-degistirin-en-az-32-bayt-uzunlukta"
_DEV_WEBHOOK_SECRET = "gelistirme-odeme-bildirim-anahtari-degistirin"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=ENV_FILE, extra="ignore")

    app_name: str = "Ortak Harcama API"
    # production: geliştirme anahtarlarıyla açılmaz, /docs kapalı, HSTS açık
    environment: Literal["development", "production"] = "development"
    database_url: str = "postgresql+psycopg://ortak:ortak_dev@localhost:5432/ortak_harcama"
    jwt_secret: str = _DEV_JWT_SECRET
    # Mobil uygulamada sık yeniden giriş istememek için 7 gün.
    # Anahtar cihazın güvenli deposunda tutulur; 401 alınınca uygulama oturumu kapatır.
    jwt_expire_minutes: int = 60 * 24 * 7
    # Geliştirmede Flutter web (localhost:herhangi-port) istekleri için CORS
    cors_origin_regex: str = r"https?://(localhost|127\.0\.0\.1)(:\d+)?"
    # Simüle ödeme sağlayıcısının bildirimlerini imzalamak için (HMAC-SHA256)
    payment_webhook_secret: str = _DEV_WEBHOOK_SECRET
    # Bu süre içinde banka onayı gelmeyen ödeme "başarısız (zaman aşımı)" olur
    payment_pending_minutes: int = 15
    # Yapay zekâ ile fiş okuma (app/receipts/). Yerel model tanımlıysa o kullanılır, değilse
    # Gemini; ikisi de boşsa özellik kapalıdır. OLLAMA_URL kendi bilgisayarımız olmalı:
    # uygulama kullanıcıya fotoğrafın üçüncü tarafa gitmediğini söyler.
    ollama_model: str = ""
    ollama_url: str = "http://127.0.0.1:11434"
    gemini_api_key: SecretStr = SecretStr("")
    gemini_model: str = "gemini-3.8-flash"
    # Günü gelen düzenli harcamalar bu aralıkla eklenir (app/services/recurring.py); 0: kapalı
    recurring_check_seconds: int = 3600
    # Giriş/kayıt/katılma/ödeme istek sınırları (app/core/ratelimit.py)
    rate_limit_enabled: bool = True

    @property
    def is_production(self) -> bool:
        return self.environment == "production"

    @model_validator(mode="after")
    def _no_dev_secrets_in_production(self) -> "Settings":
        """Üretimde varsayılan (repoda açıkça yazan) anahtarlarla sunucu hiç açılmaz."""
        if not self.is_production:
            return self
        problems = []
        for name, value, dev in (
            ("JWT_SECRET", self.jwt_secret, _DEV_JWT_SECRET),
            ("PAYMENT_WEBHOOK_SECRET", self.payment_webhook_secret, _DEV_WEBHOOK_SECRET),
        ):
            if value == dev or len(value) < 32:
                problems.append(f"{name} üretimde varsayılan olamaz ve en az 32 karakter olmalı")
        if "ortak_dev" in self.database_url:
            problems.append("DATABASE_URL üretimde geliştirme şifresini kullanıyor")
        if problems:
            raise ValueError("; ".join(problems))
        return self


@lru_cache
def get_settings() -> Settings:
    return Settings()
