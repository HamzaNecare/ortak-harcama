"""Yapay zekâ ile fiş okuma. Hiçbir test gerçek Gemini'ye istek atmaz (MockTransport)."""

import base64
import io
import json

import httpx
import pytest
from PIL import Image

from app.core.config import Settings, get_settings
from app.core.ratelimit import RULES, limiter
from app.main import app
from app.receipts import reader as reader_module
from app.receipts.image import MAX_UPLOAD_BYTES, InvalidImage, clean_receipt_image
from app.receipts.reader import (
    GeminiReader,
    NotAReceipt,
    QuotaExceeded,
    ReaderUnavailable,
    get_receipt_reader,
)

KEY = "gizli-test-anahtari"

GOOD = {
    "is_receipt": True,
    "merchant": "  ÖRNEK   MARKET ",
    "items": [
        {"name": "SÜT 1 L", "qty": 2, "unit_price_kurus": 3450, "line_total_kurus": 6900,
         "uncertain": False},
        {"name": "DOMATES", "qty": 0.745, "unit_price_kurus": None, "line_total_kurus": 3718,
         "uncertain": True},
    ],
    "discount_kurus": 0,
    "service_kurus": 0,
    "total_kurus": 10618,
}  # fmt: skip


def photo(fmt="JPEG", size=(40, 80), mode="RGB", color="white", **save) -> bytes:
    out = io.BytesIO()
    Image.new(mode, size, color).save(out, fmt, **save)
    return out.getvalue()


def gemini_reply(payload, finish="STOP") -> dict:
    text = payload if isinstance(payload, str) else json.dumps(payload, ensure_ascii=False)
    return {
        "candidates": [
            {
                "content": {"parts": [{"text": "düşünce", "thought": True}, {"text": text}]},
                "finishReason": finish,
            }
        ]
    }


class FakeGemini:
    """Sıradaki yanıtları döndürür, gelen istekleri kaydeder."""

    def __init__(self, *replies):
        self.replies = list(replies)
        self.requests: list[httpx.Request] = []

    def __call__(self, request: httpx.Request) -> httpx.Response:
        self.requests.append(request)
        r = self.replies.pop(0)
        if isinstance(r, Exception):
            raise r
        return r if isinstance(r, httpx.Response) else httpx.Response(200, json=r)

    @property
    def reader(self) -> GeminiReader:
        return GeminiReader(
            KEY, "gemini-test", transport=httpx.MockTransport(self), retry_wait_s=0
        )


def error(code: int, message="hata") -> httpx.Response:
    return httpx.Response(code, json={"error": {"code": code, "message": message}})


# --------------------------------------------------------------------- okuyucu


def test_reads_receipt_into_draft():
    fake = FakeGemini(gemini_reply(GOOD))
    d = fake.reader.read(photo())
    assert d.merchant == "ÖRNEK MARKET"
    assert [(i.name, i.qty, i.unit_price_kurus, i.line_total_kurus) for i in d.items] == [
        ("SÜT 1 L", 2, 3450, 6900),
        ("DOMATES", 0.745, 3718, 3718),
    ]
    # Modelin emin olmadığı kalem uygulamada vurgulanır (eşik 0,9)
    assert [i.confidence for i in d.items] == [1, 0.5]
    assert d.total_kurus == 10618
    assert d.model == "gemini-test"


def test_request_shape_and_key_not_in_url():
    fake = FakeGemini(gemini_reply(GOOD))
    jpeg = photo()
    fake.reader.read(jpeg)
    (req,) = fake.requests
    assert str(req.url) == (
        "https://generativelanguage.googleapis.com/v1beta/models/gemini-test:generateContent"
    )
    assert req.headers["x-goog-api-key"] == KEY
    body = json.loads(req.content)
    assert KEY not in req.content.decode()
    assert body["store"] is False
    inline = body["contents"][0]["parts"][0]["inlineData"]
    assert base64.b64decode(inline["data"]) == jpeg
    assert body["generationConfig"]["responseMimeType"] == "application/json"


def test_total_is_passed_through_not_recomputed():
    """Kalemler toplamı tutmuyorsa sunucu "düzeltmez"; farkı uygulama kullanıcıya gösterir."""
    d = FakeGemini(gemini_reply({**GOOD, "total_kurus": 12000})).reader.read(photo())
    assert d.total_kurus == 12000
    assert sum(i.line_total_kurus for i in d.items) == 10618
    d = FakeGemini(gemini_reply({**GOOD, "total_kurus": None})).reader.read(photo())
    assert d.total_kurus is None


@pytest.mark.parametrize(
    "payload",
    [
        {**GOOD, "is_receipt": False},
        {**GOOD, "items": []},
        {**GOOD, "items": [{**GOOD["items"][0], "line_total_kurus": 0}]},
        {**GOOD, "items": [{**GOOD["items"][0], "line_total_kurus": -5}]},  # eksi tutar
        {**GOOD, "items": [{**GOOD["items"][0], "line_total_kurus": 10**15}]},  # absürt tutar
        {**GOOD, "items": GOOD["items"] * 101},  # 200 kalem üstü
        "{yarım json",
        "",
    ],
)
def test_bad_model_output_is_not_a_receipt(payload):
    with pytest.raises(NotAReceipt):
        FakeGemini(gemini_reply(payload)).reader.read(photo())


def test_truncated_or_blocked_answer_rejected():
    """Yarıda kesilen yanıt geçerli JSON olsa bile eksik kalemle taslak açılmaz."""
    with pytest.raises(NotAReceipt):
        FakeGemini(gemini_reply(GOOD, finish="MAX_TOKENS")).reader.read(photo())
    with pytest.raises(NotAReceipt):
        FakeGemini({"promptFeedback": {"blockReason": "SAFETY"}}).reader.read(photo())


def test_weird_quantity_is_flagged_not_fatal():
    payload = {**GOOD, "items": [{**GOOD["items"][0], "qty": 0}]}
    (item,) = FakeGemini(gemini_reply(payload)).reader.read(photo()).items
    assert (item.qty, item.confidence) == (1, 0.5)


def test_overload_retried_once():
    fake = FakeGemini(error(503), gemini_reply(GOOD))
    assert fake.reader.read(photo()).total_kurus == 10618
    assert len(fake.requests) == 2
    fake = FakeGemini(error(503), error(503))
    with pytest.raises(ReaderUnavailable):
        fake.reader.read(photo())


def test_quota_key_and_network_errors(caplog):
    fake = FakeGemini(error(429))
    with pytest.raises(QuotaExceeded, match="sınırı doldu"):
        fake.reader.read(photo())
    assert len(fake.requests) == 1  # kota dolunca yeniden denenmez

    with pytest.raises(ReaderUnavailable, match="sunucu ayarı"):
        FakeGemini(error(400, "API key not valid.")).reader.read(photo())
    with pytest.raises(ReaderUnavailable, match="yanıt vermiyor"):
        FakeGemini(httpx.ReadTimeout("yavaş")).reader.read(photo())
    assert KEY not in caplog.text


def test_reader_disabled_without_key(monkeypatch):
    def reader_for(**env):
        settings = Settings(_env_file=None, **env)
        monkeypatch.setattr(reader_module, "get_settings", lambda: settings)
        return get_receipt_reader.__wrapped__()

    monkeypatch.delenv("GEMINI_API_KEY", raising=False)
    monkeypatch.delenv("OLLAMA_MODEL", raising=False)
    assert reader_for() is None
    assert reader_for(gemini_api_key="   ") is None
    r = reader_for(gemini_api_key=KEY, gemini_model="gemini-x")
    assert isinstance(r, GeminiReader) and r.model == "gemini-x"
    assert KEY not in repr(Settings(_env_file=None, gemini_api_key=KEY))


# ---------------------------------------------------------------------- görüntü


def test_metadata_removed_and_rotation_applied():
    exif = Image.Exif()
    exif[0x0112] = 6  # 90° döndürülmüş
    exif[0x0110] = "GIZLI-TELEFON-MODELI"
    exif.get_ifd(0x8825)[1] = "N"  # GPS
    raw = photo(size=(80, 40), exif=exif, comment=b"gizli-yorum")
    assert b"GIZLI-TELEFON-MODELI" in raw

    out = clean_receipt_image(raw)
    img = Image.open(io.BytesIO(out))
    assert img.format == "JPEG"
    assert img.size == (40, 80)
    assert not img.getexif()
    assert b"GIZLI" not in out and b"gizli-yorum" not in out


def test_large_and_transparent_images():
    img = Image.open(io.BytesIO(clean_receipt_image(photo("PNG", size=(3000, 6000)))))
    assert img.size == (1200, 2400)
    png = photo("PNG", mode="RGBA", color=(0, 0, 0, 0))
    img = Image.open(io.BytesIO(clean_receipt_image(png)))
    assert img.getpixel((5, 5)) == (255, 255, 255)  # saydam alan siyah olmaz


def test_accepted_formats():
    second = Image.new("RGB", (40, 80))
    mpo = photo("MPO", save_all=True, append_images=[second])
    for data in (photo("JPEG"), photo("PNG"), photo("WEBP"), mpo):
        assert Image.open(io.BytesIO(clean_receipt_image(data))).format == "JPEG"


@pytest.mark.parametrize(
    "data",
    [b"", b"%PDF-1.7 fis", photo()[:200], photo("GIF"), photo("PNG", size=(8000, 7000), mode="1")],
    ids=["bos", "pdf", "yarim", "gif", "dev-boyut"],
)
def test_invalid_images_rejected(data):
    with pytest.raises(InvalidImage):
        clean_receipt_image(data)


# -------------------------------------------------------------------- uç noktalar


@pytest.fixture
def use_reader(client):
    def _use(reader):
        app.dependency_overrides[get_receipt_reader] = lambda: reader

    return _use


def _post(api, user, data=None, **headers):
    return api.client.post(
        "/receipts/ai",
        content=photo() if data is None else data,
        headers={"Content-Type": "image/jpeg", **(api.auth(user) if user else {}), **headers},
    )


def test_endpoint_returns_draft_without_storing(api, use_reader, db):
    from sqlalchemy import func, select

    from app.models import Receipt

    fake = FakeGemini(gemini_reply(GOOD))
    use_reader(fake.reader)
    user = api.register()
    status = api.client.get("/receipts/ai", headers=api.auth(user)).json()
    assert status == {"enabled": True, "provider": "google"}

    before = db.scalar(select(func.count()).select_from(Receipt))
    r = _post(api, user)
    assert r.status_code == 200, r.text
    body = r.json()
    assert body["merchant"] == "ÖRNEK MARKET"
    assert body["items"][0] == {
        "name": "SÜT 1 L",
        "qty": 2,
        "unit_price_kurus": 3450,
        "line_total_kurus": 6900,
        "confidence": 1,
    }
    assert db.scalar(select(func.count()).select_from(Receipt)) == before


def test_login_required(api, use_reader):
    fake = FakeGemini()
    use_reader(fake.reader)
    assert _post(api, None).status_code == 401
    assert api.client.get("/receipts/ai").status_code == 401
    assert fake.requests == []


def test_disabled_without_key(api, use_reader):
    use_reader(None)
    user = api.register()
    status = api.client.get("/receipts/ai", headers=api.auth(user)).json()
    assert status == {"enabled": False, "provider": None}
    assert _post(api, user).status_code == 503


def test_bad_uploads_never_reach_the_model(api, use_reader):
    fake = FakeGemini()
    use_reader(fake.reader)
    user = api.register()
    assert _post(api, user, b"resim degil").status_code == 422
    assert _post(api, user, b"x" * (MAX_UPLOAD_BYTES + 1)).status_code == 413

    def chunks():  # Content-Length göndermeyen istemci
        for _ in range(16):
            yield b"x" * 1024 * 1024

    assert _post(api, user, chunks()).status_code == 413
    assert fake.requests == []


@pytest.mark.parametrize(
    ("reply", "code"),
    [(gemini_reply({**GOOD, "is_receipt": False}), 422), (error(429), 503), (error(403), 503)],
)
def test_model_errors_mapped(api, use_reader, reply, code):
    """Sağlayıcının 401/403'ü istemciye yansımaz; yoksa uygulama oturumu kapatırdı."""
    use_reader(FakeGemini(reply).reader)
    r = _post(api, api.register())
    assert r.status_code == code
    assert isinstance(r.json()["detail"], str)


def test_rate_limits(api, use_reader, monkeypatch):
    n = RULES["receipt-ai-user"].limit
    fake = FakeGemini(*[gemini_reply(GOOD)] * (n + 1))
    use_reader(fake.reader)
    user, other = api.register(), api.register()
    monkeypatch.setattr(get_settings(), "rate_limit_enabled", True)

    assert all(_post(api, user).status_code == 200 for _ in range(n))
    assert _post(api, user).status_code == 429
    assert _post(api, other).status_code == 200  # başka kullanıcı etkilenmez
    assert len(fake.requests) == n + 1

    # Ortak günlük tavan dolunca hiçbir hesap modele ulaşamaz
    for _ in range(RULES["receipt-ai-all"].limit - n - 1):
        limiter.hit("receipt-ai-all", "*")
    assert _post(api, other).status_code == 429
    assert len(fake.requests) == n + 1
