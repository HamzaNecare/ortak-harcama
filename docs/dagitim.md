# Dağıtım (kullanılabilirlik testi için)

Kullanılabilirlik testinde katılımcılar uygulamayı kendi telefonlarında kullanacağı için arka
ucun internetten **HTTPS** ile erişilebilir olması gerekir (sürüm APK'sı düz HTTP'ye izin vermez).

## 1. Veritabanı
Herhangi bir yönetilen PostgreSQL 16 (ör. Neon, Supabase ücretsiz katmanı). Bağlantı adresini
SQLAlchemy biçimine çevir:
```
postgresql+psycopg://KULLANICI:SIFRE@SUNUCU/VERITABANI?sslmode=require
```

## 2. API sunucusu
`backend/Dockerfile` herhangi bir Docker barındırma hizmetinde (ör. Render, Fly.io, Railway)
çalışır. Açılışta `alembic upgrade head` ile şemayı günceller. Ortam değişkenleri:

| Değişken | Değer |
|---|---|
| `ENVIRONMENT` | `production` (imajda varsayılan) |
| `DATABASE_URL` | 1. adımdaki adres |
| `JWT_SECRET` | rastgele, ≥32 karakter |
| `PAYMENT_WEBHOOK_SECRET` | rastgele, ≥32 karakter |
| `OLLAMA_MODEL`, `OLLAMA_URL` | isteğe bağlı; yapay zekâ ile fiş okumayı kendi bilgisayarımızdaki modelle yapar ve Gemini'nin önüne geçer. Ekran kartı olmayan barındırmada kullanılamaz; `OLLAMA_URL` üçüncü tarafın sunucusu **olamaz**, çünkü uygulama kullanıcıya fotoğrafın başkasına gitmediğini söyler |
| `GEMINI_API_KEY` | isteğe bağlı; `OLLAMA_MODEL` de boşsa yapay zekâ ile fiş okuma kapalı (gerçek kullanıcılarla ücretli katman: `docs/guvenlik.md`) |
| `GEMINI_MODEL` | isteğe bağlı; varsayılan `gemini-3.8-flash` |
| `RECURRING_CHECK_SECONDS` | isteğe bağlı; günü gelen düzenli harcamaların denetlenme aralığı, varsayılan `3600`, `0` kapatır |
| `PORT` | hizmet veriyorsa otomatik |

Rastgele anahtar üretmek için:
```
python -c "import secrets; print(secrets.token_urlsafe(48))"
```
Varsayılan anahtarlarla ya da kısa anahtarla sunucu **bilerek açılmaz** (`docs/guvenlik.md`, API8).

Düzenli harcamaları sunucu süreci kendisi ekler, ayrı bir zamanlayıcı gerekmez. Ücretsiz barındırmada
sunucu uykuya geçerse kaçan aylar bir sonraki açılışta kendi tarihleriyle eklenir.

Yerelde üretim imajını denemek:
```
docker build -t ortak-harcama-api backend
docker run --rm -p 8001:8000 -e DATABASE_URL=... -e JWT_SECRET=... -e PAYMENT_WEBHOOK_SECRET=... ortak-harcama-api
```

## 3. Sürüm APK'sı
```
powershell -ExecutionPolicy Bypass -File scripts\make-release-key.ps1   # bir kez
cd app
flutter build apk --release --dart-define=API_BASE_URL=https://<api-adresi>
```
Web sürümü de yayınlandıysa `--dart-define=WEB_APP_URL=https://<web-adresi>` ekle: davet karekodu o zaman
bir bağlantı olur ve telefonun kendi kamerasıyla da açılır. Verilmezse yalnızca uygulama içinden okunur.
Çıktı: `app/build/app/outputs/flutter-apk/app-release.apk`. Katılımcılara bu dosya gönderilir
(Android "bilinmeyen kaynaklardan yükleme" izni ister).
