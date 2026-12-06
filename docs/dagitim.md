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
| `PORT` | hizmet veriyorsa otomatik |

Rastgele anahtar üretmek için:
```
python -c "import secrets; print(secrets.token_urlsafe(48))"
```
Varsayılan anahtarlarla ya da kısa anahtarla sunucu **bilerek açılmaz** (`docs/guvenlik.md`, API8).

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
Çıktı: `app/build/app/outputs/flutter-apk/app-release.apk`. Katılımcılara bu dosya gönderilir
(Android "bilinmeyen kaynaklardan yükleme" izni ister).
