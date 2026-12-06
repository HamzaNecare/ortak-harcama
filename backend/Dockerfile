# Ortak Harcama API — üretim imajı
# Derleme:  docker build -t ortak-harcama-api backend
# Çalıştırma için gereken ortam değişkenleri: docs/dagitim.md
FROM python:3.12-slim

ENV PYTHONDONTWRITEBYTECODE=1 \
    PYTHONUNBUFFERED=1 \
    PIP_NO_CACHE_DIR=1 \
    PIP_DISABLE_PIP_VERSION_CHECK=1 \
    ENVIRONMENT=production

WORKDIR /srv

# Önce yalnızca bağımlılıklar: kod değişince bu katman yeniden kurulmaz
COPY pyproject.toml ./
RUN mkdir app && touch app/__init__.py && pip install . && rm -rf app build *.egg-info

COPY alembic.ini ./
COPY alembic ./alembic
COPY app ./app
RUN pip install --no-deps . && rm -rf build *.egg-info

# root olmayan kullanıcı
RUN useradd --system --uid 10001 api
USER api

EXPOSE 8000
# Açılışta şema güncellenir, sonra API başlar. --proxy-headers: barındırma hizmetinin
# ters vekili arkasında gerçek istemci IP'si (istek sınırları için) ve https bilgisi.
CMD ["sh", "-c", "alembic upgrade head && exec uvicorn app.main:app --host 0.0.0.0 --port ${PORT:-8000} --proxy-headers --forwarded-allow-ips='*'"]
