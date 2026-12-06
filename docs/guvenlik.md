# Güvenlik ve KVKK Kontrol Listesi

Ölçüt: **OWASP API Security Top 10 (2023)**. Her madde için önlem ve onu sınayan otomatik test
verilmiştir. Testler `backend/tests/` ve `app/test/` altındadır; `pytest` ve `flutter test` ile koşar.

| # | Risk | Önlem | Test |
|---|---|---|---|
| API1 | Nesne düzeyinde yetki (IDOR) | Grup kaynaklı her uç nokta önce `require_membership` çağırır; üye olmayana kaynağın varlığı bile söylenmez (**404**). Ödeme kararı yalnızca ödeyene açıktır (403). | `test_groups.py`, `test_expenses.py`, `test_payments.py::test_non_member_cannot_touch_payments`, `::test_only_payer_can_decide_at_bank` |
| API2 | Kimlik doğrulama | Argon2id şifre özeti; JWT (HS256, `exp`+`sub` zorunlu, algoritma sabit); kullanıcı sayımına karşı tek tip hata + sahte özetle sabit süre; giriş **IP ve e-posta başına** istek sınırı. | `test_auth.py`, `test_security.py::test_login_brute_force_blocked_per_email`, `::test_login_limited_per_ip_across_emails` |
| API3 | Nesne özelliği düzeyinde yetki | Yanıt şemaları açıkça tanımlı (`UserOut` şifre özeti/IBAN içermez). Ödeme tutarı ve alıcısı istemciden alınıp **sunucudaki borç planından doğrulanır**; istemci `status`, `payer` gibi alanları gönderemez. | `test_payments.py::test_amount_and_receiver_validated_against_debts` |
| API4 | Sınırsız kaynak tüketimi | Kayıt (IP), giriş (IP+e-posta), gruba katılma (kullanıcı), ödeme başlatma (kullanıcı) sınırları; 429 + `Retry-After`. Tutarlar üst sınırlı (100 milyon TL), metin alanları uzunluk sınırlı. | `test_security.py` |
| API5 | İşlev düzeyinde yetki | Yönetim uç noktası yok; simüle banka kararı yalnızca ödemenin sahibine; webhook yalnızca geçerli HMAC imzasıyla. | `test_payments.py::test_callback_signature_and_duplicate_events` |
| API6 | Hassas iş akışlarına sınırsız erişim | Mükerrer ödeme: kullanıcıya özel idempotentlik anahtarı + istek özeti, kişi başına advisory lock, bekleyen ödeme varken yenisi 409; davet kodu tahminine sınır (8 karakter, 32 harfli alfabe ≈ 2⁴⁰). | `test_payments_concurrency.py` (20 paralel istek), `test_security.py::test_invite_code_guessing_limited` |
| API7 | SSRF | Sunucu kullanıcıdan aldığı bir adrese istek atmaz. | — |
| API8 | Yanlış güvenlik yapılandırması | `ENVIRONMENT=production` iken varsayılan JWT/webhook anahtarı veya geliştirme veritabanı şifresiyle sunucu **açılmaz**; /docs kapalı; HSTS; `nosniff`, `X-Frame-Options: DENY`, `CSP: default-src 'none'`, `Cache-Control: no-store`. CORS yalnızca localhost (web önizleme). Uygulama sürüm derlemesinde düz HTTP kapalı (yalnızca HTTPS). Docker imajı root olmayan kullanıcıyla çalışır. | `test_security.py::test_security_headers`, `::test_production_refuses_dev_secrets`, `::test_production_hides_docs` |
| API9 | Envanter yönetimi | Tek sürüm API; tüm uç noktalar OpenAPI şemasında (geliştirmede /docs). | — |
| API10 | Üçüncü taraf API'lerin güvensiz kullanımı | Ödeme sağlayıcısı bildirimi HMAC-SHA256 ile doğrulanır (`compare_digest`), her bildirim kimliği tek kez işlenir (UNIQUE), sonuçlanmış ödeme bir daha değişmez. | `test_payments.py::test_callback_signature_and_duplicate_events`, `test_payments_concurrency.py` |

## Mobil uygulama
- Oturum anahtarı `flutter_secure_storage` ile cihazın güvenli deposunda (Android Keystore) tutulur.
- 401 alınca anahtar silinir, kullanıcı giriş ekranına döner.
- Sürüm APK'sı kendi anahtarıyla imzalanır (`scripts/make-release-key.ps1`); anahtar repoya girmez.

## KVKK
| Konu | Uygulama |
|---|---|
| Veri en aza indirme | Yalnızca ad, e-posta ve şifre özeti tutulur. Gerçek banka bilgisi istenmez (ödeme simülasyondur). |
| Fiş görüntüleri | OCR cihazda yapılır; fotoğraf okunduktan hemen sonra cihazdan silinir, sunucuya **gönderilmez**. Veri setindeki fişlerde kişisel bilgiler karartılır; ham fotoğraflar repoya girmez (`dataset/raw/`). |
| Aktarım güvenliği | Üretimde yalnızca HTTPS (HSTS). |
| Ödeme mevzuatı | Gerçek para transferi yapılmaz; tüm ödeme ekranları "SİMÜLASYON" etiketlidir (6493 sayılı Kanun kapsamında lisans gerektiren hizmet sunulmaz). |

## Bilinen sınırlar
- İstek sınırı sayaçları süreç belleğindedir; tek süreçli dağıtımda yeterli, ölçeklenirse Redis gerekir.
- JWT iptal listesi yoktur; çıkış yapınca anahtar cihazdan silinir ama süresi (7 gün) dolana kadar geçerlidir.
- Hesap silme / veri dışa aktarma (KVKK md. 11 talepleri) uç noktası henüz yok.
