# Güvenlik ve KVKK Kontrol Listesi

Ölçüt: **OWASP API Security Top 10 (2023)**. Her madde için önlem ve onu sınayan otomatik test
verilmiştir. Testler `backend/tests/` ve `app/test/` altındadır; `pytest` ve `flutter test` ile koşar.

| # | Risk | Önlem | Test |
|---|---|---|---|
| API1 | Nesne düzeyinde yetki (IDOR) | Grup kaynaklı her uç nokta önce `require_membership` çağırır; üye olmayana kaynağın varlığı bile söylenmez (**404**). Ödeme kararı yalnızca ödeyene açıktır (403). | `test_groups.py`, `test_expenses.py`, `test_summary.py::test_outsider_gets_404`, `test_recurring.py::test_outsider_and_other_group_get_404`, `test_payments.py::test_non_member_cannot_touch_payments`, `::test_only_payer_can_decide_at_bank` |
| API2 | Kimlik doğrulama | Argon2id şifre özeti; JWT (HS256, `exp`+`sub` zorunlu, algoritma sabit); kullanıcı sayımına karşı tek tip hata + sahte özetle sabit süre; giriş **IP ve e-posta başına** istek sınırı. | `test_auth.py`, `test_security.py::test_login_brute_force_blocked_per_email`, `::test_login_limited_per_ip_across_emails` |
| API3 | Nesne özelliği düzeyinde yetki | Yanıt şemaları açıkça tanımlı (`UserOut` şifre özeti/IBAN içermez). Ödeme tutarı ve alıcısı istemciden alınıp **sunucudaki borç planından doğrulanır**; istemci `status`, `payer` gibi alanları gönderemez. | `test_payments.py::test_amount_and_receiver_validated_against_debts` |
| API4 | Sınırsız kaynak tüketimi | Kayıt (IP), giriş (IP+e-posta), gruba katılma (kullanıcı), ödeme başlatma (kullanıcı), yapay zekâ ile fiş okuma (kullanıcı + tüm sunucu için günlük tavan) sınırları; yüklenen fotoğraf en fazla 15 MB ve 50 megapiksel; 429 + `Retry-After`. Tutarlar üst sınırlı (100 milyon TL), metin alanları uzunluk sınırlı; bir grupta en fazla 50 düzenli harcama. | `test_security.py`, `test_receipt_ai.py::test_rate_limits`, `::test_bad_uploads_never_reach_the_model` |
| API5 | İşlev düzeyinde yetki | Yönetim uç noktası yok; simüle banka kararı yalnızca ödemenin sahibine; webhook yalnızca geçerli HMAC imzasıyla. | `test_payments.py::test_callback_signature_and_duplicate_events` |
| API6 | Hassas iş akışlarına sınırsız erişim | Mükerrer ödeme: kullanıcıya özel idempotentlik anahtarı + istek özeti, kişi başına advisory lock, bekleyen ödeme varken yenisi 409; davet kodu tahminine sınır (8 karakter, 31 karakterli alfabe ≈ 8,5×10¹¹ olasılık). Davet bağlantısı/karekodu kullanıcıyı kendiliğinden gruba eklemez, onay ister; okunan bağlantı açılmaz, yalnızca içindeki kod alınır. Düzenli harcama aynı gün için iki kez eklenemez (satır kilidi + UNIQUE). | `test_payments_concurrency.py` (20 paralel istek), `test_security.py::test_invite_code_guessing_limited`, `test_recurring.py::test_database_rejects_same_rule_and_day_twice`, `app/test/invite_test.dart` |
| API7 | SSRF | Sunucu kullanıcıdan aldığı bir adrese istek atmaz; yapay zekâ isteği yalnızca sunucu ayarındaki adrese (yerel Ollama) ya da sabit adresli Gemini API'sine gider. | — |
| API8 | Yanlış güvenlik yapılandırması | `ENVIRONMENT=production` iken varsayılan JWT/webhook anahtarı veya geliştirme veritabanı şifresiyle sunucu **açılmaz**; /docs kapalı; HSTS; `nosniff`, `X-Frame-Options: DENY`, `CSP: default-src 'none'`, `Cache-Control: no-store`. CORS yalnızca localhost (web önizleme). Uygulama sürüm derlemesinde düz HTTP kapalı (yalnızca HTTPS). Docker imajı root olmayan kullanıcıyla çalışır. | `test_security.py::test_security_headers`, `::test_production_refuses_dev_secrets`, `::test_production_hides_docs` |
| API9 | Envanter yönetimi | Tek sürüm API; tüm uç noktalar OpenAPI şemasında (geliştirmede /docs). | — |
| API10 | Üçüncü taraf API'lerin güvensiz kullanımı | Ödeme sağlayıcısı bildirimi HMAC-SHA256 ile doğrulanır (`compare_digest`), her bildirim kimliği tek kez işlenir (UNIQUE), sonuçlanmış ödeme bir daha değişmez. Yapay zekânın çıktısına güvenilmez: tutarlar ve kalem sayısı sunucuda doğrulanır, yarım kalan yanıt reddedilir, toplam kontrolü ve kullanıcı onayı zorunludur. Sağlayıcının anahtarı yalnızca sunucuda durur; adrese ve günlüğe yazılmaz. | `test_payments.py::test_callback_signature_and_duplicate_events`, `test_payments_concurrency.py`, `test_receipt_ai.py`, `test_receipt_local.py` |

## Mobil uygulama
- Oturum anahtarı `flutter_secure_storage` ile cihazın güvenli deposunda (Android Keystore) tutulur.
- 401 alınca anahtar silinir, kullanıcı giriş ekranına döner.
- Kamera izni fiş fotoğrafı ve davet karekodu içindir; karekod görüntüsü cihazda işlenir, kaydedilmez.
- Sürüm APK'sı kendi anahtarıyla imzalanır (`scripts/make-release-key.ps1`); anahtar repoya girmez.

## KVKK
| Konu | Uygulama |
|---|---|
| Veri en aza indirme | Yalnızca ad, e-posta ve şifre özeti tutulur. Gerçek banka bilgisi istenmez (ödeme simülasyondur). |
| Fiş görüntüleri | Önce cihazda okunur ve fotoğraf hemen ardından cihazdan silinir. Fotoğraf yalnızca kullanıcı **o fotoğraf için onay verirse** sunucuya gider ve orada, ayara göre sunucudaki modelle ya da Google Gemini ile okunur (aşağıda). Veri setindeki fişlerde kişisel bilgiler karartılır; ham fotoğraflar repoya girmez (`dataset/raw/`). |
| Yapay zekâya aktarım | Varsayılan tercih sunucudaki açık modeldir; fotoğraf üçüncü tarafa ve yurt dışına gitmez. Gemini açıksa onay penceresi alıcıyı (Google) ve verinin ürün geliştirmede kullanılabileceğini söyler. İki durumda da kişisel bilgi görünüyorsa gönderilmemesi istenir. Sunucu fotoğrafı ve sonucu **saklamaz**; görüntüyü yeniden kodlayarak GPS, çekim zamanı ve telefon modeli gibi üst verileri siler. |
| Aktarım güvenliği | Üretimde yalnızca HTTPS (HSTS). |
| Ödeme mevzuatı | Gerçek para transferi yapılmaz; tüm ödeme ekranları "SİMÜLASYON" etiketlidir (6493 sayılı Kanun kapsamında lisans gerektiren hizmet sunulmaz). |

## Bilinen sınırlar
- Gemini'nin **ücretsiz** katmanında Google gönderilen içeriği ürün geliştirmede kullanabilir ve kişisel veri
  gönderilmemesini ister. Bu yüzden gerçek kullanıcılarla testte sunucudaki model kullanılmalıdır; Gemini
  kullanılacaksa ücretli katman gerekir ve yurt dışına aktarımın KVKK yönü danışmanla netleştirilmelidir.
- Sunucudaki model bir seferde tek fiş okur; aynı anda çok kullanıcı isterse sıra beklenir.
- İstek sınırı sayaçları süreç belleğindedir; tek süreçli dağıtımda yeterli, ölçeklenirse Redis gerekir.
- JWT iptal listesi yoktur; çıkış yapınca anahtar cihazdan silinir ama süresi (7 gün) dolana kadar geçerlidir.
- Davet kodunun süresi yoktur ve yenilenemez: karekodu gören herkes (ör. paylaşılan bir ekran görüntüsünden) gruba katılabilir.
- Hesap silme / veri dışa aktarma (KVKK md. 11 talepleri) uç noktası henüz yok.
