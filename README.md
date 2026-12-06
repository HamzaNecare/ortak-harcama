# Ortak Harcama — Bitirme Projesi

Fiş tarama ve (simüle) banka ödemesi destekli ortak harcama yönetimi mobil uygulaması.
Ayrıntılı plan: [PROJE_PLANI.md](PROJE_PLANI.md)

```
app/                     Flutter mobil uygulaması (Android öncelikli)
packages/receipt_parser/ Saf Dart fiş ayrıştırıcı (uygulama + değerlendirme ortak kullanır)
backend/                 FastAPI + PostgreSQL arka ucu
dataset/                 Karartılmış fiş görüntüleri (images/) ve etiketleri (labels/)
eval/                    OCR değerlendirme betikleri ve sonuçları
docs/                    Güvenlik kontrol listesi, dağıtım, rapor
scripts/                 Geliştirme yardımcıları (Docker başlatma, APK imza anahtarı)
```

## Gereksinimler
- Flutter (stable) — `C:\dev\flutter\bin` PATH'te
- Android SDK — `D:\dev\android-sdk` (`ANDROID_HOME`); Gradle önbelleği `D:\dev\gradle`
  (`GRADLE_USER_HOME`), emülatörler `D:\dev\android-avd` (`ANDROID_AVD_HOME`).
  C: sürücüsünde yer az olduğu için hepsi D:'de.
- Emülatör: `bitirme_pixel` (Pixel 7, Android 36). Başlatmak için:
  `D:\dev\android-sdk\emulator\emulator.exe -avd bitirme_pixel -gpu host`
- Python 3.12+
- Docker Desktop

### OCR değerlendirmesi (cihazda ML Kit)
Gerçek fişler `dataset/images` + `dataset/labels` altındayken, emülatör ya da USB'li telefon bağlıyken:
```bash
bash eval/run_mlkit_eval.sh
```
Rapor `eval/results/` altına yazılır (toplam doğruluğu ≥%90, satır doğruluğu ≥%75 hedefleriyle).
Ardışık düzeni sentetik fişlerle denemek için:
```bash
python eval/make_synthetic_receipts.py --out eval/synthetic --count 12
IMAGES=eval/synthetic/images LABELS=eval/synthetic/labels RUN=synthetic bash eval/run_mlkit_eval.sh
```

### Cihazda ML Kit testi
```bash
cd app && flutter test integration_test/ocr_on_device_test.dart -d emulator-5554
```

## Çalıştırma

### 1. Veritabanı
```bash
docker compose up -d --wait db
```
Docker Desktop açılmıyorsa (4.43'teki kilitli soket hatası) bunun yerine:
```bash
powershell -ExecutionPolicy Bypass -File scripts/start-dev.ps1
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

### 4. Telefondan web ile deneme (iPhone dahil)
Uygulama ve API tek adresten sunulur ([scripts/dev_proxy.py](scripts/dev_proxy.py): `/` → web derlemesi,
`/api` → FastAPI), böylece tünel adresi değişse de yeniden derleme gerekmez:
```bash
cd app && flutter build web --dart-define=API_BASE_URL=same-origin
python scripts/dev_proxy.py --port 8080          # arka uç ayrıca 127.0.0.1:8000'de çalışırken
cloudflared tunnel --no-autoupdate --url http://localhost:8080   # https://….trycloudflare.com verir
```
Aynı Wi-Fi'da tünelsiz `http://<bilgisayar-ip>:8080` de olur; ama düz HTTP'de tarayıcı güvenli depoyu
(Web Crypto) vermez, oturum yalnızca bellekte tutulur ve sayfa yenilenince yeniden giriş gerekir.
Sunucu internete açılacaksa `backend/.env` içinde `JWT_SECRET` ve `PAYMENT_WEBHOOK_SECRET` rastgele olmalı.
Kamera/OCR web'de kapalıdır.

## Testler
```bash
cd backend && .venv/Scripts/pytest -q          # Postgres açıksa şema testleri de koşar
cd packages/receipt_parser && dart test
cd app && flutter test
```

## Dağıtım ve güvenlik
- Sunucuyu internete açma ve imzalı sürüm APK'sı: [docs/dagitim.md](docs/dagitim.md)
- OWASP API Top 10 + KVKK kontrol listesi ve ilgili testler: [docs/guvenlik.md](docs/guvenlik.md)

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
  Uygulama her ödeme GİRİŞİMİ için bir `Idempotency-Key` üretir; ağ hatasından sonra "Tekrar dene"
  aynı anahtarı gönderir (sunucu ikinci ödeme açmaz), tutar değişirse yeni anahtar üretilir.
