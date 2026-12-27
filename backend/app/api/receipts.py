from typing import Annotated

from fastapi import APIRouter, BackgroundTasks, Depends, HTTPException, Query, Request, status

from app.api.deps import CurrentUser
from app.core.db import DbSession
from app.core.ratelimit import limiter
from app.receipts.image import (
    MAX_UPLOAD_BYTES,
    InvalidImage,
    TextRegion,
    clean_receipt_image,
)
from app.receipts.reader import (
    ReaderUnavailable,
    ReceiptReader,
    ReceiptReadError,
    get_receipt_reader,
)
from app.schemas.receipt import AiReceiptStatus, ReceiptDraft

router = APIRouter(prefix="/receipts", tags=["fişler"])

Reader = Annotated[ReceiptReader | None, Depends(get_receipt_reader)]


async def _image_body(request: Request, user: CurrentUser) -> bytes:
    """Ham görüntü gövdesi. `user` önce çözülür: oturumsuz istekte gövde okunmaz."""
    too_big = HTTPException(
        status.HTTP_413_CONTENT_TOO_LARGE, "Fotoğraf çok büyük (en fazla 15 MB)."
    )
    declared = request.headers.get("content-length", "")
    if declared.isdigit() and int(declared) > MAX_UPLOAD_BYTES:
        raise too_big
    data = bytearray()
    async for chunk in request.stream():  # Content-Length yoksa ya da yanlışsa da sınır geçerli
        data += chunk
        if len(data) > MAX_UPLOAD_BYTES:
            raise too_big
    return bytes(data)


_Pixel = Annotated[float | None, Query(ge=0, le=20_000)]


def _text_region(
    left: _Pixel = None,
    top: _Pixel = None,
    right: _Pixel = None,
    bottom: _Pixel = None,
    angle: Annotated[float, Query(ge=-360, le=360)] = 0,
) -> TextRegion | None:
    """Telefondaki OCR'ın bulduğu yazı alanı ve yönü. Bilinmiyorsa (web) gönderilmez."""
    if left is None or top is None or right is None or bottom is None:
        return None
    return TextRegion(left, top, right, bottom, angle)


@router.get("/ai")
def ai_status(user: CurrentUser, reader: Reader, tasks: BackgroundTasks) -> AiReceiptStatus:
    """Yapay zekâ ile okuma açık mı? Uygulama seçeneği buna göre gösterir."""
    if reader is None or not reader.available():
        return AiReceiptStatus(enabled=False)
    tasks.add_task(reader.warm_up)  # yanıt beklemez
    return AiReceiptStatus(enabled=True, provider=reader.provider)


@router.post(
    "/ai",
    openapi_extra={
        "requestBody": {
            "required": True,
            "content": {
                t: {"schema": {"type": "string", "format": "binary"}}
                for t in ("image/jpeg", "image/png", "image/webp")
            },
        }
    },
)
def read_with_ai(
    user: CurrentUser,
    db: DbSession,
    reader: Reader,
    image: Annotated[bytes, Depends(_image_body)],
    region: Annotated[TextRegion | None, Depends(_text_region)],
) -> ReceiptDraft:
    """Fiş fotoğrafını yapay zekâya okutur ve taslak döndürür.

    Fotoğraf ve sonuç sunucuda SAKLANMAZ. Harcama ancak kullanıcı taslağı onaylayıp
    harcama uç noktasına gönderince oluşur.
    """
    if reader is None:
        raise HTTPException(
            status.HTTP_503_SERVICE_UNAVAILABLE, "Yapay zekâ ile okuma bu sunucuda kapalı."
        )
    try:
        jpeg = clean_receipt_image(image, region)
    except InvalidImage as e:
        raise HTTPException(
            status.HTTP_422_UNPROCESSABLE_CONTENT,
            f"{e}. JPEG, PNG ya da WebP biçiminde bir fotoğraf seç.",
        ) from e
    limiter.hit("receipt-ai-user", str(user.id))
    limiter.hit("receipt-ai-all", "*")
    db.rollback()  # model saniyelerce sürebilir; bu sırada veritabanı bağlantısı tutulmaz
    try:
        return reader.read(jpeg)
    except ReaderUnavailable as e:
        raise HTTPException(status.HTTP_503_SERVICE_UNAVAILABLE, str(e)) from e
    except ReceiptReadError as e:
        raise HTTPException(status.HTTP_422_UNPROCESSABLE_CONTENT, str(e)) from e
