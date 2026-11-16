# Ortak Harcama — Bitirme Projesi

Fiş tarama ve (simüle) banka ödemesi destekli ortak harcama yönetimi mobil uygulaması.
Ayrıntılı plan: [PROJE_PLANI.md](PROJE_PLANI.md)

```
app/                     Flutter mobil uygulaması (Android öncelikli)
packages/receipt_parser/ Saf Dart fiş ayrıştırıcı (uygulama + değerlendirme ortak kullanır)
backend/                 FastAPI + PostgreSQL arka ucu
dataset/                 Karartılmış fiş görüntüleri (images/) ve etiketleri (labels/)
eval/                    OCR değerlendirme betikleri ve sonuçları
docs/                    Rapor, diyagramlar, test protokolleri
```

## Gereksinimler
- Flutter (stable) — `C:\dev\flutter\bin` PATH'te
- Android Studio + Android SDK + bir emülatör (veya USB hata ayıklama açık telefon)
- Python 3.12+
- Docker Desktop

## Çalıştırma

### 1. Veritabanı
```bash
docker compose up -d --wait db
```

### 2. Arka uç
```bash
cd backend
python -m venv .venv
.venv/Scripts/pip install -e ".[dev]"     # macOS/Linux: .venv/bin/pip
cp .env.example .env
.venv/Scripts/alembic upgrade head
.venv/Scripts/uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```
- Sağlık kontrolü: <http://localhost:8000/health>
- API belgeleri (OpenAPI/Swagger): <http://localhost:8000/docs>

### 3. Uygulama
```bash
cd app
flutter run -d chrome                                          # bilgisayarda, Chrome'da (en hızlı)
flutter run                                                    # Android emülatörü (10.0.2.2:8000)
flutter run --dart-define=API_BASE_URL=http://<bilgisayar-ip>:8000   # gerçek Android telefon
```
Chrome sürümü arayüz ve akışları denemek içindir. Kamera/OCR (Hafta 5+) yalnızca
Android emülatöründe veya telefonda test edilir.

**iOS:** iPhone derlemesi macOS + Xcode gerektirir; birincil hedef Android'dir.
Mac erişimi olursa aynı kod tabanı `flutter run` ile iPhone'da çalışır.

## Testler
```bash
cd backend && .venv/Scripts/pytest -q          # Postgres açıksa şema testleri de koşar
cd packages/receipt_parser && dart test
cd app && flutter test
```

## Sözleşmeler
- **Para:** her yerde kuruş cinsinden tamsayı (`int` / `BIGINT`). `float`/`double` kullanılmaz.
- **Bölüşme motoru iki dilde:** sunucu ([split.py](backend/app/services/split.py)) asıl hesabı yapar,
  uygulama ([split.dart](app/lib/features/expenses/split.dart)) yalnızca anlık önizleme içindir.
  İkisi [testdata/split_vectors.json](testdata/split_vectors.json) ile birbirine karşı test edilir.
  Motor davranışı bilerek değiştirilirse vektörler yeniden üretilir:
  `cd backend && .venv/Scripts/python scripts/gen_split_vectors.py`
- **Şema değişikliği:** model güncelle → `alembic revision --autogenerate -m "..."` → oluşan dosyayı gözden geçir → `alembic upgrade head`.
- **Fiş görüntüleri:** ham fotoğraflar `dataset/raw/` altında kalır (git'e girmez); yalnızca kişisel bilgileri karartılmış hâller `dataset/images/` altına konur.
- **Ödeme:** gerçek para transferi yoktur; tüm ödeme ekranları "SİMÜLASYON" etiketlidir (6493 sayılı Kanun).
