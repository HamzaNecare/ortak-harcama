"""Yüklenen fiş fotoğrafını doğrular ve dışarı gönderilecek hâle getirir.

Fotoğraf diske yazılmaz. Yeniden JPEG'e kodlandığı için EXIF (GPS konumu, çekim zamanı,
telefon modeli) üçüncü tarafa hiç gitmez; yön bilgisi önce piksellere uygulanır.
"""

import io
import warnings

from PIL import Image, ImageOps, UnidentifiedImageError

MAX_UPLOAD_BYTES = 15 * 1024 * 1024
MAX_SIDE = 2400  # uygulamanın gönderdiği boyutla aynı; küçük yazılar okunur kalır
_MAX_PIXELS = 50_000_000  # küçük dosyada dev görüntü (decompression bomb) açılmaz
_FORMATS = ("JPEG", "PNG", "WEBP")  # MPO (bazı telefonların çok kareli JPEG'i) dahil


class InvalidImage(Exception):
    """Dosya desteklenen bir fotoğraf değil ya da bozuk."""


def clean_receipt_image(data: bytes) -> bytes:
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
