"""Yüklenen fiş fotoğrafını doğrular ve dışarı gönderilecek hâle getirir.

Fotoğraf diske yazılmaz. Yeniden JPEG'e kodlandığı için EXIF (GPS konumu, çekim zamanı,
telefon modeli) üçüncü tarafa hiç gitmez; yön bilgisi önce piksellere uygulanır.
"""

import io
import warnings
from dataclasses import dataclass

from PIL import Image, ImageOps, UnidentifiedImageError

MAX_UPLOAD_BYTES = 15 * 1024 * 1024
MAX_SIDE = 2400  # uygulamanın gönderdiği boyutla aynı; küçük yazılar okunur kalır
_MAX_PIXELS = 50_000_000  # küçük dosyada dev görüntü (decompression bomb) açılmaz
_FORMATS = ("JPEG", "PNG", "WEBP")  # MPO (bazı telefonların çok kareli JPEG'i) dahil


class InvalidImage(Exception):
    """Dosya desteklenen bir fotoğraf değil ya da bozuk."""


@dataclass(frozen=True)
class TextRegion:
    """Cihazdaki OCR'ın bulduğu yazı alanı (yönü uygulanmış fotoğrafın pikselleri) ve yazının
    yönü (derece; 0 düz, 90 yukarıdan aşağı, −90 aşağıdan yukarı)."""

    left: float
    top: float
    right: float
    bottom: float
    angle: float


def _straighten(img: Image.Image, r: TextRegion) -> Image.Image:
    """Fişi kırpar ve düzeltir: modeller yan çekilmiş yazıda çok daha fazla hata yapıyor."""
    margin = 0.03 * max(img.size)
    box = (
        max(0, round(r.left - margin)),
        max(0, round(r.top - margin)),
        min(img.width, round(r.right + margin)),
        min(img.height, round(r.bottom + margin)),
    )
    if box[2] - box[0] >= 32 and box[3] - box[1] >= 32:  # tutarsız alan: kırpma
        img = img.crop(box)
    if abs(r.angle) <= 1:
        return img
    # Döndürme bellek ve süre ister; gerekenin iki katından büyükse önce küçült
    img.thumbnail((2 * MAX_SIDE, 2 * MAX_SIDE))
    return img.rotate(r.angle, Image.Resampling.BICUBIC, expand=True, fillcolor="white")


def clean_receipt_image(data: bytes, region: TextRegion | None = None) -> bytes:
    try:
        with warnings.catch_warnings():
            warnings.simplefilter("ignore", Image.DecompressionBombWarning)
            img = Image.open(io.BytesIO(data), formats=_FORMATS)
        if img.width * img.height > _MAX_PIXELS:
            raise InvalidImage("Fotoğraf çok büyük")
        img = ImageOps.exif_transpose(img)
        if img.has_transparency_data:
            rgba = img.convert("RGBA")
            img = Image.new("RGB", rgba.size, "white")
            img.paste(rgba, mask=rgba.getchannel("A"))
        else:
            img = img.convert("RGB")
        if region is not None:
            img = _straighten(img, region)
        img.thumbnail((MAX_SIDE, MAX_SIDE))
        # Temiz kopya: kaynak görüntünün üst verisi (EXIF, XMP, yorum) taşınmaz
        clean = Image.new("RGB", img.size)
        clean.paste(img)
    except (UnidentifiedImageError, Image.DecompressionBombError, OSError, ValueError,
            SyntaxError) as e:
        raise InvalidImage("Fotoğraf açılamadı") from e
    out = io.BytesIO()
    clean.save(out, "JPEG", quality=90)
    return out.getvalue()
