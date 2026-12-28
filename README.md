# Ortak Harcama — Bitirme Projesi

Fiş tarama ve (simüle) banka ödemesi destekli ortak harcama yönetimi mobil uygulaması.
Ayrıntılı plan: [PROJE_PLANI.md](PROJE_PLANI.md)

```
app/                     Flutter mobil uygulaması (Android öncelikli)
packages/receipt_parser/ Saf Dart fiş ayrıştırıcı (uygulama + değerlendirme ortak kullanır)
backend/                 FastAPI + PostgreSQL arka ucu
dataset/                 Karartılmış fiş görüntüleri (images/) ve etiketleri (labels/)
eval/                    OCR ve harcama tahmini değerlendirme betikleri, sonuçları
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

### Açık Türkçe fiş veri setiyle ölçüm
[SCU-CENG Turkish Receipt Dataset](https://github.com/SCU-CENG/Receipt-Dataset) (1.068 gerçek fiş, MIT).
İndirme ve bizim biçimimize çevirme komutları [eval/prepare_scu.py](eval/prepare_scu.py) içinde; betik
100 fişlik geliştirme ve 100 fişlik saklı küme seçer (`dataset/external/`, git'e girmez):
```bash
backend/.venv/Scripts/python -I eval/prepare_scu.py
IMAGES=dataset/external/scu/dev/images LABELS=dataset/external/scu/dev/labels RUN=mlkit-scu-dev \
    bash eval/run_mlkit_eval.sh
```
Ayrıştırıcıyı geliştirirken yalnızca **dev** kümesine bakılır; **holdout** kümesi son ölçüm içindir
(emülatör, yalnızca telefon: toplam %73, satır %49,1; yerel yapay zekâ: %99 / %81,7; uygulamadaki akış:
%97 / %76,1 — `eval/results/*-scu-holdout.json`).

### Yapay zekâ ile karşılaştırma
Aynı fişleri uygulamanın yapay zekâ okuyucusuna verip aynı ölçütlerle puanlar. `--reader local` bu
bilgisayardaki modeli kullanır (aşağıda, 5. adım). `--reader gemini` görüntüleri Google'a gönderir;
yalnızca **karartılmış** ya da açık veri setindeki fişlerle kullanılır.
```bash
(cd packages/receipt_parser && dart run bin/regions.dart ../../eval/ocr/mlkit-scu-dev \
    > ../../eval/ocr/regions-scu-dev.json)       # telefonun bulduğu yazı alanı ve yönü
backend/.venv/Scripts/python eval/run_ai_eval.py --reader local --images dataset/external/scu/dev/images \
    --regions eval/ocr/regions-scu-dev.json --out eval/ocr/local-scu-dev
(cd packages/receipt_parser && dart run bin/evaluate.dart --ocr ../../eval/ocr/local-scu-dev \
    --labels ../../dataset/external/scu/dev/labels --out ../../eval/results/local-scu-dev.json)
```
[eval/combine_results.py](eval/combine_results.py) iki ölçümden uygulamadaki akışın (önce telefon, toplam
tutmuyorsa yapay zekâ) sonucunu hesaplar.

### Harcama tahmini modeli
Haftalık tahminde kullanılan Elastic Net bilgisayarda eğitilir; sunucuya yalnızca katsayıları konur
([weekly_model.json](backend/app/forecast/weekly_model.json)). Deneme açık bir veri setiyle yapılır:
UCI Online Retail II (Chen, 2012, CC BY 4.0, https://doi.org/10.24432/C5CG6D). Zip dosyasını
`eval/forecast/data/` altına indir (git'e girmez), sonra:
```bash
py -3 -m venv eval/forecast/.venv
eval/forecast/.venv/Scripts/python -m pip install -r eval/forecast/requirements.txt
eval/forecast/.venv/Scripts/python eval/forecast/forecast_eval.py \
    --data eval/forecast/data/online_retail_ii.zip --export backend/app/forecast/weekly_model.json
```
Linear Regression, Elastic Net ve Random Forest'ı basit ortalamalarla karşılaştırır; sonuçlar
`eval/results/forecast-{month,week}.json` dosyalarına yazılır. Önümüzdeki 12 ayın tahmini
[longterm_eval.py](eval/forecast/longterm_eval.py) ile ölçülür (aynı `--data`; `--export backend/app/forecast/longterm_model.json`).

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
Chrome sürümü arayüz ve akışları denemek içindir. Cihazdaki kamera/OCR yalnızca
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
Cihazda OCR (ML Kit) web'de yoktur; fiş fotoğrafı web'de ancak aşağıdaki yapay zekâ açıksa okunur.

### 5. Yapay zekâ ile fiş okuma (isteğe bağlı)
Önce cihazdaki ML Kit + `receipt_parser` çalışır. Kalemler fiş toplamını tutmuyorsa (ya da web'de),
kullanıcı onaylarsa fotoğraf sunucuda yapay zekâya okutulur; sonuç yine düzeltilebilir bir taslaktır.

**Bu bilgisayardaki model (önerilen):** fotoğraf üçüncü tarafa gitmez, ücret ve istek sınırı yoktur.
1. [Ollama](https://ollama.com)'yı kur ve modeli indir (3,3 GB; 8 GB ekran kartında denendi):
   `ollama pull qwen3-vl:4b-instruct`
2. `backend/.env` dosyasına `OLLAMA_MODEL=qwen3-vl:4b-instruct` yaz ve arka ucu yeniden başlat.

Ollama kapalıysa seçenek uygulamada kendiliğinden gizlenir.

**Google Gemini:** <https://aistudio.google.com/apikey> adresinden aldığın anahtarı `GEMINI_API_KEY=`
satırına yaz (`OLLAMA_MODEL` boş olmalı). Ücretsiz katmanda `gemini-3.8-flash` günde 20 istekle sınırlıdır.

İkisi de yoksa seçenek görünmez, diğer her şey aynı çalışır. Başka bir sağlayıcı için [reader.py](backend/app/receipts/reader.py) içindeki `ReceiptReader` arayüzü uygulanır.
Veri koruma notları: [docs/guvenlik.md](docs/guvenlik.md).

### 6. Davet karekodu
Grup ekranındaki karekod web sürümünde `<sayfa-adresi>/#/join/KOD` bağlantısını taşır; arkadaşın telefonunun
kamerasıyla okutması yeterlidir. Sayfa `localhost` üzerinden açıldıysa karekod başka telefonda çalışmaz: tünel
ya da yerel ağ adresinden aç. Android uygulamasında "Gruba katıl" penceresindeki karekod düğmesi kamerayla okur.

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
- **Harcama tarihi:** özet `spent_on` (Türkiye takvimine göre gün) üzerinden hesaplanır, `created_at` üzerinden değil;
  geç eklenen düzenli bir gider kendi ayında görünür. Gelecek bir gün seçilemez.
- **Harcama düzenleme:** `PUT` harcamanın tamamını değiştirir, paylar baştan hesaplanır. Tarih gönderilmezse eski gün kalır.
  Oranlar saklanmaz; form onları kayıtlı paylardan geri bulur (`ratioFromShares`).
- **Düzenli harcamalar:** sunucu süreci açılışta ve saatte bir günü gelenleri ekler
  ([recurring.py](backend/app/services/recurring.py)); `UNIQUE(recurring_id, spent_on)` aynı ayın iki kez eklenmesini engeller.
- **Harcama tahmini:** her istekte hesaplanır, saklanmaz ([forecast.py](backend/app/api/forecast.py)).
  Model para birimine bağlı olmayan oranlarla çalışır; düzenli giderler tahmin edilmez, olduğu gibi eklenir.
  Herkes yalnızca kendi tahminini ve grubun toplamını görür.
- **Şema değişikliği:** model güncelle → `alembic revision --autogenerate -m "..."` → oluşan dosyayı gözden geçir → `alembic upgrade head`.
- **Fiş görüntüleri:** ham fotoğraflar `dataset/raw/` altında kalır (git'e girmez); yalnızca kişisel bilgileri karartılmış hâller `dataset/images/` altına konur.
- **Ödeme:** gerçek para transferi yoktur; tüm ödeme ekranları "SİMÜLASYON" etiketlidir (6493 sayılı Kanun).
  Uygulama her ödeme GİRİŞİMİ için bir `Idempotency-Key` üretir; ağ hatasından sonra "Tekrar dene"
  aynı anahtarı gönderir (sunucu ikinci ödeme açmaz), tutar değişirse yeni anahtar üretilir.
