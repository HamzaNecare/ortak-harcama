from fastapi import FastAPI, Request
from fastapi.middleware.cors import CORSMiddleware

from app.api import api_router
from app.core.config import get_settings

# API yanıtları HTML değildir; tarayıcıda içerik çalıştırılmasına ve çerçeveye
# gömülmeye izin verilmez. /docs (Swagger) CDN'den betik yüklediği için hariç tutulur.
_SECURITY_HEADERS = {
    "X-Content-Type-Options": "nosniff",
    "X-Frame-Options": "DENY",
    "Referrer-Policy": "no-referrer",
    "Content-Security-Policy": "default-src 'none'; frame-ancestors 'none'",
    # Bakiye, ödeme gibi kişisel veriler ara belleklerde (proxy, tarayıcı) saklanmaz
    "Cache-Control": "no-store",
}
_DOC_PATHS = ("/docs", "/redoc", "/openapi.json")


def create_app() -> FastAPI:
    settings = get_settings()
    app = FastAPI(
        title=settings.app_name,
        version="0.3.0",
        # Üretimde API şeması herkese açık listelenmez
        docs_url=None if settings.is_production else "/docs",
        redoc_url=None if settings.is_production else "/redoc",
        openapi_url=None if settings.is_production else "/openapi.json",
    )
    # Mobil uygulama CORS'a tabi değildir; bu yalnızca Flutter web önizlemesi içindir.
    app.add_middleware(
        CORSMiddleware,
        allow_origin_regex=settings.cors_origin_regex,
        allow_methods=["*"],
        allow_headers=["*"],
        expose_headers=["Retry-After"],
    )

    @app.middleware("http")
    async def security_headers(request: Request, call_next):
        response = await call_next(request)
        if not request.url.path.startswith(_DOC_PATHS):
            for name, value in _SECURITY_HEADERS.items():
                response.headers.setdefault(name, value)
        if settings.is_production:
            response.headers["Strict-Transport-Security"] = "max-age=31536000; includeSubDomains"
        return response

    app.include_router(api_router)
    return app


app = create_app()
