"""Yerel modelle (Ollama) fiş okuma. Hiçbir test gerçek modele istek atmaz (MockTransport)."""

import base64
import io
import json

import httpx
import pytest
from PIL import Image, ImageDraw

from app.core.config import Settings
from app.main import app
from app.receipts import reader as reader_module
from app.receipts.image import TextRegion, clean_receipt_image
from app.receipts.local_reader import OllamaReader, early_receipt, parse_kurus
from app.receipts.reader import (
    GeminiReader,
    NotAReceipt,
    ReaderUnavailable,
    get_receipt_reader,
)

MODEL = "model-test:4b"


def photo(size=(40, 80), color="white") -> bytes:
    out = io.BytesIO()
    Image.new("RGB", size, color).save(out, "JPEG")
    return out.getvalue()


def answer(lines, items, total, discount="YOK", photo="fiş", merchant="ÖRNEK MARKET") -> dict:
    return {
        "photo": photo,
        "merchant": merchant,
        "lines": lines,
        "items": [{"name": n, "line_total": t} for n, t in items],
        "total": total,
        "discount": discount,
    }


SIMPLE = answer(["SÜT 1 L %1 *34,50", "TOPLAM *34,50"], [("SÜT 1 L", "34,50")], "34,50")
# Ürünler toplamı tutmuyor: yanıtın sonu beklenir
UNSURE = answer(["SÜT 1 L %1 *34,50", "TOPLAM *44,50"], [("SÜT 1 L", "34,50")], "44,50")


class FakeOllama:
    """Yanıtı gerçek sunucu gibi parça parça (satır başına bir JSON) akıtır."""

    def __init__(self, payload, *, reason="stop", status=200, models=(MODEL,)):
        self.text = payload if isinstance(payload, str) else json.dumps(payload, ensure_ascii=False)
        self.reason, self.status, self.models = reason, status, models
        self.requests: list[httpx.Request] = []
        self.sent_parts = 0

    def __call__(self, request: httpx.Request) -> httpx.Response:
        self.requests.append(request)
        if request.url.path == "/api/tags":
            return httpx.Response(200, json={"models": [{"name": m} for m in self.models]})
        if self.status != 200:
            return httpx.Response(self.status, json={"error": "hata"})
        return httpx.Response(200, content=self._parts())

    def _parts(self):
        for i in range(0, len(self.text), 12):
            self.sent_parts += 1
            chunk = {"message": {"content": self.text[i : i + 12]}, "done": False}
            yield (json.dumps(chunk) + "\n").encode()
        done = {"message": {"content": ""}, "done": True, "done_reason": self.reason}
        yield (json.dumps(done) + "\n").encode()

    @property
    def reader(self) -> OllamaReader:
        return OllamaReader(MODEL, "http://127.0.0.1:1/", transport=httpx.MockTransport(self))


def read(*args, **kwargs):
    return FakeOllama(answer(*args, **kwargs)).reader.read(photo())


def rows(draft):
    return [(i.name, i.qty, i.unit_price_kurus, i.line_total_kurus) for i in draft.items]


# --------------------------------------------------------------- metin → kuruş


@pytest.mark.parametrize(
    ("text", "kurus"),
    [
        ("*4,75", 475),
        ("1.234,50", 123450),
        ("250.00", 25000),
        ("*0,25", 25),
        ("37", 3700),
        ("550,19 TL", 55019),
        ("-4,13", -413),
        ("*-11,00", -1100),
        ("*6,45-", -645),
        ("₺ 12,00 -", -1200),
        ("YOK", None),
        ("", None),
        ("9" * 40, None),
    ],
)
def test_parse_kurus(text, kurus):
    assert parse_kurus(text) == kurus


# ---------------------------------------------------------------- fiş kuralları


def test_quantity_line_goes_to_the_item_it_multiplies_to():
    """Miktar satırı ürünün üstünde ya da altında olabilir; çarpımı tutan ürüne verilir."""
    d = read(
        [
            "2 AD X 12,50", "EKMEK %1 *25,00",
            "DOMATES %1 *14,83", "0,745 KG *19,90-B",
            "SU %1 *10,50", "6 x1,75",
            "TOPLAM *50,33",
        ],
        [("EKMEK %1", "*25,00"), ("DOMATES", "14,83"), ("SU", "10,50")],
        "50,33",
    )  # fmt: skip
    assert rows(d) == [
        ("EKMEK", 2, 1250, 2500),
        ("DOMATES", 0.745, 1990, 1483),
        ("SU", 6, 175, 1050),
    ]
    assert d.total_kurus == 5033
    assert all(i.confidence == 1 for i in d.items)
    assert d.model == MODEL


def test_fuel_rounding_accepted_but_unrelated_product_not():
    d = read(
        ["6,180 LT X 40,43", "MOTORIN *250,00", "TOP *250,00"], [("MOTORIN", "250,00")], "250,00"
    )
    assert rows(d) == [("MOTORIN", 6.18, 4043, 25000)]
    d = read(["3 AD X 10,00", "KALEM *31,00", "TOP *31,00"], [("KALEM", "31,00")], "31,00")
    assert rows(d) == [("KALEM", 1, 3100, 3100)]


def test_vat_rate_is_not_a_quantity():
    d = read(
        ["POŞET %20 *0,25", "SÜT %10 *5,00", "TOPLAM *5,25"],
        [("POŞET", "0,25"), ("SÜT", "5,00")],
        "5,25",
    )
    assert [i.qty for i in d.items] == [1, 1]


def test_discount_below_item_belongs_to_it_and_general_discount_stays():
    d = read(
        [
            "ÇİKOLATA %1 *16,50", "% 25 % İNDİRİM %1 *-4,13", "SÜT %1 *14,75",
            "ARA TOPLAM *27,12", "TUTAR İND. (MONEY) *-11,00", "TOPLAM *16,12",
        ],
        [("ÇİKOLATA", "16,50"), ("% 25 % İNDİRİM %1", "-4,13"), ("SÜT", "14,75")],
        "16,12",
        discount="-11,00",
    )  # fmt: skip
    assert [(i.name, i.line_total_kurus) for i in d.items] == [("ÇİKOLATA", 1237), ("SÜT", 1475)]
    assert (d.discount_kurus, d.total_kurus) == (1100, 1612)


def test_lost_minus_sign_recovered_from_transcribed_line():
    """Model satırda "*4,80-" yazıp ürün listesinde eksiyi unutabiliyor."""
    d = read(
        ["AYRAN *6,50", "PİLAV *41,50", "ARATOPLAM *48,00", "INDIRIM *4,80-", "TOPLAM *43,20"],
        [("AYRAN", "6,50"), ("PİLAV", "41,50"), ("ARATOPLAM", "48,00"), ("INDIRIM", "4,80")],
        "43,20",
        discount="4,80",  # aynı indirim iki kez bildirildi; iki kez düşülmez
    )
    assert [i.line_total_kurus for i in d.items] == [650, 4150]
    assert (d.discount_kurus, d.total_kurus) == (480, 4320)


def test_refund_is_taken_from_the_product_with_the_same_name():
    d = read(
        ["EKMEK *7,50", "SU *9,00", "EKMEK -7,50", "TOPLAM *9,00"],
        [("EKMEK", "7,50"), ("SU", "9,00"), ("EKMEK", "-7,50")],
        "9,00",
    )
    assert [(i.name, i.line_total_kurus) for i in d.items] == [("SU", 900)]


def test_product_with_discount_in_its_name_is_kept():
    d = read(
        ["SU *5,00", "DURU FRESH SABUN INDIRIM PAKETI *20,00", "TOPLAM *25,00"],
        [("SU", "5,00"), ("DURU FRESH SABUN INDIRIM PAKETI", "20,00")],
        "25,00",
    )
    assert [i.line_total_kurus for i in d.items] == [500, 2000]


def test_total_line_wins_over_amount_from_card_slip():
    d = read(["TEKEL *40,00", "TOPLAM *40,00", "TUTAR: 48,00TL"], [("TEKEL", "40,00")], "48,00")
    assert d.total_kurus == 4000


def test_mismatch_is_not_hidden():
    """Kalemler toplamı tutmuyorsa toplam da kalemler de değiştirilmez; farkı uygulama gösterir."""
    d = read(["SU *5,00", "TOPLAM *30,00"], [("SU", "5,00")], "30,00")
    assert (d.items[0].line_total_kurus, d.discount_kurus, d.total_kurus) == (500, 0, 3000)
    d = read(["SU *5,00", "KDV *0,05"], [("SU", "5,00")], "YOK")
    assert d.total_kurus is None


def test_amount_missing_from_transcript_is_flagged():
    d = read(["SU *5,00", "TOPLAM *12,00"], [("SU", "5,00"), ("HAYALET", "7,00")], "12,00")
    assert [i.confidence for i in d.items] == [1, 0.5]


# -------------------------------------------------------------------- okuyucu


def test_request_uses_small_image_and_schema():
    fake = FakeOllama(SIMPLE)
    fake.reader.read(clean_receipt_image(photo((3000, 6000))))
    (req,) = fake.requests
    assert str(req.url) == "http://127.0.0.1:1/api/chat"
    body = json.loads(req.content)
    assert body["model"] == MODEL
    assert body["format"]["required"][0] == "photo"  # ilk alan: fiş değilse hemen kesilir
    sent = Image.open(io.BytesIO(base64.b64decode(body["messages"][1]["images"][0])))
    assert max(sent.size) == 1600


def test_other_photo_rejected_without_waiting_for_the_rest():
    fake = FakeOllama(answer(["x" * 3000, "y"], [("KEDİ", "1,00")], "1,00", photo="başka"))
    with pytest.raises(NotAReceipt, match="bulunamadı"):
        fake.reader.read(photo())
    assert fake.sent_parts < 10


def test_endless_repetition_is_cut():
    fake = FakeOllama('{"photo": "fiş", "lines": [' + '"1 AD X 5,00", ' * 2000)
    with pytest.raises(NotAReceipt):
        fake.reader.read(photo())
    assert fake.sent_parts < 300


@pytest.mark.parametrize(
    ("payload", "reason"),
    [(UNSURE, "length"), ("{yarım json", "stop"), ("", "stop"), ({"photo": "fiş"}, "stop")],
)
def test_unusable_answers_are_not_receipts(payload, reason):
    with pytest.raises(NotAReceipt):
        FakeOllama(payload, reason=reason).reader.read(photo())


def test_no_priced_item_is_not_a_receipt():
    with pytest.raises(NotAReceipt):
        read(["YOK", "YOK"], [("YOK", "YOK")], "YOK")


def test_server_errors_are_unavailable():
    with pytest.raises(ReaderUnavailable):
        FakeOllama(SIMPLE, status=500).reader.read(photo())

    def down(request):
        raise httpx.ConnectError("kapalı")

    reader = OllamaReader(MODEL, "http://127.0.0.1:1", transport=httpx.MockTransport(down))
    assert reader.available() is False
    with pytest.raises(ReaderUnavailable):
        reader.read(photo())


def test_available_only_when_model_is_installed():
    assert FakeOllama(SIMPLE).reader.available() is True
    assert FakeOllama(SIMPLE, models=("baska:1b",)).reader.available() is False


def test_local_model_preferred_over_gemini(monkeypatch):
    def reader_for(**env):
        settings = Settings(_env_file=None, **env)
        monkeypatch.setattr(reader_module, "get_settings", lambda: settings)
        return get_receipt_reader.__wrapped__()

    for name in ("OLLAMA_MODEL", "GEMINI_API_KEY"):
        monkeypatch.delenv(name, raising=False)
    r = reader_for(ollama_model=f" {MODEL} ", gemini_api_key="k")
    assert isinstance(r, OllamaReader) and (r.model, r.provider) == (MODEL, "server")
    r = reader_for(gemini_api_key="k")
    assert isinstance(r, GeminiReader) and r.provider == "google"
    assert reader_for() is None


# ------------------------------------------------------------ fotoğrafı düzeltme


@pytest.mark.parametrize(("angle", "turn"), [(90, -90), (-90, 90), (180, 180)])
def test_sideways_receipt_is_cropped_and_straightened(angle, turn):
    """Yazı `angle` yönündeyse sonuçta fişin üstü (kırmızı) yukarı gelir, çevre kırpılır."""
    receipt = Image.new("RGB", (200, 400), "white")
    ImageDraw.Draw(receipt).rectangle((0, 0, 200, 60), fill="red")
    turned = receipt.rotate(turn, expand=True)
    scene = Image.new("RGB", (1000, 1000), "blue")
    scene.paste(turned, (300, 250))
    out = io.BytesIO()
    scene.save(out, "PNG")
    region = TextRegion(300, 250, 300 + turned.width, 250 + turned.height, angle)

    img = Image.open(io.BytesIO(clean_receipt_image(out.getvalue(), region)))
    assert img.width == pytest.approx(260, abs=4) and img.height == pytest.approx(460, abs=4)
    r, g, b = img.getpixel((img.width // 2, 50))
    assert r > 200 and g < 60 and b < 60
    assert min(img.getpixel((img.width // 2, img.height - 60))) > 200


def test_bad_region_does_not_lose_the_photo():
    for region in (TextRegion(500, 500, 400, 400, 0), TextRegion(9000, 9000, 9999, 9999, 0)):
        img = Image.open(io.BytesIO(clean_receipt_image(photo((400, 800)), region)))
        assert img.size == (400, 800)


# -------------------------------------------------------------- erken bitirme


def _early(lines):
    receipt = early_receipt("MARKET", lines)
    return receipt and [(i.name, i.qty, i.line_total_kurus) for i in receipt.items]


def test_finished_receipt_does_not_wait_for_the_rest():
    lines = ["2 X 3,00", "KEK %1 *6,00", "SU %1 *4,00", "TOPLAM *10,00"]
    slip = [f"POS SATIRI {n}" for n in range(40)]
    fake = FakeOllama(answer(lines + slip, [("BAŞKA", "10,00")], "10,00"))
    draft = fake.reader.read(photo())
    assert rows(draft) == [("KEK", 2, 300, 600), ("SU", 1, 400, 400)]
    assert (draft.merchant, draft.total_kurus) == ("ÖRNEK MARKET", 1000)
    assert fake.sent_parts < len(fake.text) / 12 / 3


def test_early_finish_reads_common_layouts():
    # Ad, oran ve tutar ayrı satırlarda; başlık, barkod ve KDV tutarı ürün değildir
    assert _early([
        "ÖRNEK SOK. NO 5", "Fiş No: 0026", "##8690709066500##", "ÇÖP TORBASI", "%18", "*10,95",
        "0,644 kg x 14,95", "KABAK 25", "%1", "*9,63", "KDV", "*1,82", "TOPLAM", "*20,58",
    ]) == [("ÇÖP TORBASI", 1, 1095), ("KABAK 25", 0.644, 963)]
    assert _early(["2 AD x 11,95 TL/AD", "** HAVLU %8 *23,90", "TOP *23,90"]) == [
        ("HAVLU", 2, 2390)
    ]


@pytest.mark.parametrize(
    "lines",
    [
        ["SÜT %1 *34,50"],  # TOPLAM henüz gelmedi
        ["SÜT %1 *34,50", "TOPLAM"],  # toplamın tutarı henüz gelmedi
        ["SÜT %1 *34,50", "TOPLAM *44,50"],  # ürünler toplamı tutmuyor
        ["MENÜ %10 *50,00", "INDIRIM *5,00-", "TOPLAM *45,00"],  # indirim
        ["PATATESLİ MENÜ", "M PM %10 *55,00", "TOPLAM *55,00"],  # ad bölünmüş
        ["YEMEK 38 *140,00", "TOPLAM *140,00"],  # %8 yerine 38 okunmuş
        ["0,630 KG X 61,90 %1 *39,00", "TOPLAM *39,00"],  # ürünün adı yok
    ],
)
def test_early_finish_waits_when_unsure(lines):
    assert early_receipt(None, lines) is None


def test_warm_up_loads_the_model_with_the_same_context():
    fake = FakeOllama(SIMPLE)
    fake.reader.warm_up()
    fake.reader.read(photo())
    load, chat = (json.loads(r.content) for r in fake.requests)
    assert fake.requests[0].url.path == "/api/generate" and "prompt" not in load
    assert load["model"] == chat["model"] and load["keep_alive"] == chat["keep_alive"]
    assert load["options"]["num_ctx"] == chat["options"]["num_ctx"]

    def down(request):
        raise httpx.ConnectError("kapalı")

    OllamaReader(MODEL, "http://127.0.0.1:1", transport=httpx.MockTransport(down)).warm_up()


# ----------------------------------------------------------------- uç noktalar


@pytest.fixture
def use_reader(client):
    def _use(reader):
        app.dependency_overrides[get_receipt_reader] = lambda: reader

    return _use


def _post(api, user, params=None):
    return api.client.post(
        "/receipts/ai",
        content=photo((400, 200)),
        params=params,
        headers={"Content-Type": "image/jpeg", **api.auth(user)},
    )


def test_status_tells_where_the_photo_goes(api, use_reader):
    auth = api.auth(api.register())
    fake = FakeOllama(SIMPLE)
    use_reader(fake.reader)
    status = api.client.get("/receipts/ai", headers=auth).json()
    assert status == {"enabled": True, "provider": "server"}
    assert fake.requests[-1].url.path == "/api/generate"  # model önceden yüklenir
    use_reader(FakeOllama(SIMPLE, models=()).reader)  # model yok: seçenek gizlenir
    status = api.client.get("/receipts/ai", headers=auth).json()
    assert status == {"enabled": False, "provider": None}


def test_endpoint_straightens_using_phone_ocr(api, use_reader):
    fake = FakeOllama(SIMPLE)
    use_reader(fake.reader)
    user = api.register()

    def sent_size():
        body = json.loads(fake.requests[-1].content)
        return Image.open(io.BytesIO(base64.b64decode(body["messages"][1]["images"][0]))).size

    r = _post(api, user)  # web: yazı alanı bilinmiyor
    assert r.status_code == 200, r.text
    assert r.json()["total_kurus"] == 3450
    assert sent_size() == (400, 200)

    region = {"left": 0, "top": 0, "right": 400, "bottom": 200, "angle": 90}
    assert _post(api, user, region).status_code == 200
    assert sent_size() == (200, 400)

    assert _post(api, user, {**region, "left": -5}).status_code == 422
    assert _post(api, user, {**region, "angle": "nan"}).status_code == 422
    assert len(fake.requests) == 2
