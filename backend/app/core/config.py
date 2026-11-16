from functools import lru_cache
from pathlib import Path

from pydantic_settings import BaseSettings, SettingsConfigDict

# backend/.env — sunucu hangi klasörden başlatılırsa başlatılsın bulunur
ENV_FILE = Path(__file__).resolve().parents[2] / ".env"


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=ENV_FILE, extra="ignore")

    app_name: str = "Ortak Harcama API"
    database_url: str = "postgresql+psycopg://ortak:ortak_dev@localhost:5432/ortak_harcama"
    jwt_secret: str = "gelistirme-icin-degistirin-en-az-32-bayt-uzunlukta"
    # Mobil uygulamada sık yeniden giriş istememek için 7 gün.
    # Anahtar cihazın güvenli deposunda tutulur; 401 alınınca uygulama oturumu kapatır.
    jwt_expire_minutes: int = 60 * 24 * 7
    # Geliştirmede Flutter web (localhost:herhangi-port) istekleri için CORS
    cors_origin_regex: str = r"https?://(localhost|127\.0\.0\.1)(:\d+)?"


@lru_cache
def get_settings() -> Settings:
    return Settings()
