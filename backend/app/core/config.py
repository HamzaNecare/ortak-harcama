from functools import lru_cache

from pydantic_settings import BaseSettings, SettingsConfigDict


class Settings(BaseSettings):
    model_config = SettingsConfigDict(env_file=".env", extra="ignore")

    app_name: str = "Ortak Harcama API"
    database_url: str = "postgresql+psycopg://ortak:ortak_dev@localhost:5432/ortak_harcama"
    jwt_secret: str = "gelistirme-icin-degistirin"
    jwt_expire_minutes: int = 60


@lru_cache
def get_settings() -> Settings:
    return Settings()
