# Proje Planı — Fiş Tarama ve Ödeme Destekli Ortak Harcama Uygulaması

> Kaynak: Bitirme Projesi Öneri Formu (revize). Süre: ~13 hafta (16 Kasım 2026 – 14 Şubat 2027).
> Teslim tarihi farklıysa haftalar ölçeklenir; **sıralama değişmez**: çekirdek → OCR → ödeme → test.

## İlerleme

| Hafta | Durum | Not |
|---|---|---|
| 1 — Kurulum | ✅ | Monorepo, FastAPI + Postgres, Flutter, CI |
| 2 — Kimlik + gruplar | ✅ | Kayıt/giriş, davet koduyla katılma, IDOR testleri |
| 3 — Harcama + bölüşme | ✅ | Eşit/oransal/ürün bazında; 3×1.000 özellik testi; Python↔Dart 206 ortak vektör |
| 4 — Bakiye + sadeleştirme | ✅ | n ≤ 15 kesin DP, kaba kuvvetle doğrulandı; asıl/sadeleştirilmiş görünüm |
| 5 — Veri seti + kamera | 🟡 | Kamera/galeri + cihazda ML Kit hazır, emülatörde doğrulandı; ilk debug APK derlendi (M1). Gerçek fişler için açık SCU-CENG veri seti kullanıldı (100 geliştirme + 100 saklı). **2 gerçek Android telefonda deneme bekliyor** |
| 6 — Ayrıştırıcı + değerlendirme | 🟡 | Ayrıştırıcı + eğiklik düzeltmeli satır gruplama; cihazda değerlendirme düzeni (`eval/run_mlkit_eval.sh`). 12 sentetik fişte toplam %100, satır %96,6. 100 saklı gerçek fişte yalnızca telefonda toplam %73, satır %49,1 |
| 7 — Düzeltme ekranı | 🟡 kısmen | Fişten taslak, belirsiz kalem vurgusu, toplam kontrolü + zorunlu onay hazır. Tesseract yedeği yerine **yapay zekâ ile okuma** (danışman önerisi): toplam tutmuyorsa ya da web'de, kullanıcı onayıyla fotoğraf sunucudaki açık modele (Ollama, Qwen3-VL 4B) okutulur; Gemini isteğe bağlı kaldı |
| 8 — OCR iyileştirme | 🟡 öne alındı | 100 saklı fişte yapay zekâ toplam %99, satır %81,7; uygulamadaki akış (önce telefon, gerekirse yapay zekâ) %97 / %76,1: **iki hedef de sağlandı** (24-25 Aralık 2026, emülatör + RTX 4060). **2 gerçek telefonda ölçüm bekliyor** |
| 9 — Ödeme arka ucu | ✅ öne alındı | Simüle banka (HMAC imzalı bildirim), idempotentlik, advisory lock, zaman aşımı; 13 işlevsel + 4 eşzamanlılık testi (20 paralel istek), mutasyonla doğrulandı |
| 10 — Ödeme arayüzü + bildirim | 🟡 kısmen | Ödeme arayüzü hazır: "Öde" → kısmi/tam tutar → "SİMÜLASYON" etiketli simüle banka onayı → durum takibi (3 sn'de bir ve uygulama ön plana dönünce sorgu), ödeme geçmişi. Yanıt kaybolursa aynı anahtarla yeniden deneme (mutasyonla doğrulandı); 7 widget testi, gerçek arka uçla uçtan uca denendi. **FCM bildirimleri bekliyor** |
| 11 — Güvenlik + yayın | 🟡 kısmen | İstek sınırları (giriş IP+e-posta, kayıt, katılma, ödeme), güvenlik başlıkları, üretimde varsayılan anahtarla açılmama, /docs kapalı; OWASP API Top 10 + KVKK listesi (`docs/guvenlik.md`); üretim Docker imajı (root olmayan) doğrulandı; sürüm imzası ayarı; sürüm APK'sı (R8 kurallarıyla) derlendi ve emülatörde açıldı. **Barındırma hesabı + gerçek dağıtım ve 2 kişilik pilot bekliyor** |
| Ek özellikler | 🟡 | Harcama özeti (elle seçilen 8 kategori, son 12 ay, grubun toplamı / kendi payım), düzenli harcamalar (her ay kendiliğinden), karekodla gruba katılma, harcama düzenleme ve harcama tarihi seçme. Tarayıcıda uçtan uca denendi; migration'lar ve bütün sunucu testleri PostgreSQL'de geçti. **Karekod okuyucu gerçek Android kamerasında denenmeli** |
| Harcama tahmini | 🟡 | Danışman önerisi: her kişinin haftalık payı regresyonla tahmin ediliyor (özet ekranında "Bu hafta" kartı, `GET /groups/{id}/forecast`). Açık veri setinde (UCI Online Retail II) Linear Regression, Elastic Net ve Random Forest basit ortalamalarla karşılaştırıldı: haftalıkta göreli hata 1,61 → 1,26, aylıkta 1,55 → 1,48. Uygulamada Elastic Net katsayıları kullanılıyor. **Türkiye'den gerçek harcama geçmişiyle sınanmalı** |
| 12–13 | — | |

---

## 1. Kapsam (MoSCoW)

| Öncelik | Özellik |
|---|---|
| **Must** | Kayıt/giriş, grup oluşturma + davet, elle harcama, eşit/oransal/ürün bazında bölüşme, indirim/servis ücreti dağıtımı, borç-alacak ekranı, borç sadeleştirme, kamerayla fiş → ML Kit OCR → düzeltme ekranı → harcama, kalem toplamı–fiş toplamı kontrolü, simüle ödeme (beklemede/başarılı/başarısız + idempotentlik), APK |
| **Should** | Sunucu tarafı yapay zekâ ile okuma yedeği (yerel açık model; Tesseract + OpenCV yerine) ✅, FCM bildirimleri (hatırlatma, ödeme isteği, sonuç), asıl/sadeleştirilmiş borç görünümü, OCR değerlendirme modu |
| **Could** | iOS derlemesi, karekod ile ödeme bilgisi paylaşımı, karekodla gruba katılma ✅, harcama kategorileri/özet ✅, düzenli harcamalar ✅, regresyonla haftalık harcama tahmini ✅, karanlık tema ✅ |
| **Won't** | Gerçek para transferi, mağaza yayını, çoklu para birimi, çevrimdışı senkronizasyon |

---

## 2. Mimari

```
┌──────────────── Flutter (Android öncelikli) ────────────────┐
│ UI (go_router)  ─ State (Riverpod)  ─ Repository (dio)       │
│ Kamera (camera) → ML Kit Text Recognition → receipt_parser   │
│ flutter_secure_storage (JWT)   firebase_messaging (FCM)      │
└───────────────┬───────────────────────────────▲─────────────┘
                │ HTTPS / REST (JSON)           │ push
┌───────────────▼────────────── FastAPI ────────┴─────────────┐
│ auth · groups · expenses · balances · receipts · payments    │
│ Bölüşme motoru · Borç sadeleştirme · Yapay zekâ yedeği       │
│ PaymentProvider arayüzü ──► SimulatedProvider                │
│                             (ileride: lisanslı PSP / GEÇİT)  │
└───────────────┬──────────────────────────────────────────────┘
                ▼
           PostgreSQL (SQLAlchemy 2 + Alembic)
```

**Kritik tasarım kararı — tek ayrıştırıcı:** Fiş ayrıştırıcı (`receipt_parser`) saf Dart paketi olarak yazılır.
- Uygulama ML Kit'ten gelen satırları bu paketle ayrıştırır.
- Yapay zekâ yedeği (yerel Qwen3-VL, isteğe bağlı Gemini) fişi aktarır, hesabı kod yapar; sonuç aynı `ParsedReceipt` yapısına çevrilir ve aynı toplam kontrolünden geçer.
- Değerlendirme betiği de aynı paketi `dart run` ile kullanır → iki OCR motoru adil karşılaştırılır.

### Klasör yapısı (monorepo)
```
Bitirme/
├── app/                  # Flutter uygulaması
├── packages/receipt_parser/   # saf Dart: ayrıştırma + birim testleri
├── backend/              # FastAPI
│   ├── app/{api,core,models,schemas,services,payments}/
│   ├── alembic/
│   └── tests/
├── dataset/              # fiş görüntüleri (karartılmış) + etiketler (JSON)
├── eval/                 # OCR değerlendirme betikleri ve sonuçları
├── docs/                 # rapor, diyagramlar, test protokolleri
└── .github/workflows/    # CI
```

### Teknoloji listesi
| Katman | Seçim |
|---|---|
| Mobil | Flutter 3.x, Riverpod, go_router, dio, freezed/json_serializable, `google_mlkit_text_recognition`, `camera`/`image_picker`, `flutter_secure_storage`, `firebase_messaging` |
| Arka uç | Python 3.12, FastAPI, Pydantic v2, SQLAlchemy 2, Alembic, PyJWT + argon2, Ollama ve isteğe bağlı Gemini API (`httpx`), Pillow, `firebase-admin` |
| Test | pytest, **Hypothesis** (özellik tabanlı testler), httpx, `flutter_test`, `integration_test` |
| Altyapı | Docker Compose (yerel Postgres), GitHub Actions, ücretsiz barındırma (ör. Render/Fly.io + Neon/Supabase Postgres) |

---

## 3. Veri Modeli (ilk taslak)

| Tablo | Önemli alanlar |
|---|---|
| `users` | id, name, email, password_hash, iban (şifreli, opsiyonel), created_at |
| `groups` | id, name, invite_code, created_by |
| `group_members` | group_id, user_id, role, joined_at — **PK(group_id, user_id)** |
| `expenses` | id, group_id, payer_id, title, total_kurus, discount_kurus, service_kurus, split_type (EQUAL/RATIO/ITEMIZED), category, spent_on, receipt_id?, recurring_id?, created_at — **UNIQUE(recurring_id, spent_on)** |
| `expense_items` | id, expense_id, name, qty, unit_price_kurus, line_total_kurus, position (fişteki sıra) |
| `item_assignments` | item_id, user_id, weight — ürünü kim(ler) paylaşıyor |
| `expense_shares` | expense_id, user_id, share_kurus — **hesaplanmış nihai paylar** |
| `recurring_expenses` | id, group_id, payer_id, created_by, title, category, amount_kurus, split_type (EQUAL/RATIO), day_of_month, next_on |
| `recurring_participants` | recurring_id, user_id, weight |
| `receipts` | id, uploader_id, engine (MLKIT/TESSERACT), raw_lines(JSON), parse_ms, image_deleted_at |
| `payments` | id, group_id, from_user, to_user, amount_kurus, status (PENDING/SUCCEEDED/FAILED), idempotency_key + request_hash — **UNIQUE(from_user, idempotency_key)**, provider_ref UNIQUE, failure_reason, created_at, updated_at |
| `payment_events` | id, payment_id, provider_event_id **UNIQUE**, type, payload, received_at |
| `device_tokens` | user_id, fcm_token, platform |

**Kurallar**
- Tüm tutarlar **kuruş cinsinden `BIGINT`**; hiçbir yerde `float` yok (Dart'ta `int`, Python'da `int`).
- Bakiye tabloda saklanmaz; `expense_shares` ve `payments(SUCCEEDED)` üzerinden hesaplanır (tek doğruluk kaynağı).

---

## 4. Çekirdek Algoritmalar

### 4.1 Bölüşme motoru (backend `services/split.py`, Dart'ta ayna kopya önizleme için)
1. Ürün bazında: her kalem, atanan kişilere ağırlıklarına göre dağıtılır → kişi ara toplamları.
2. İndirim ve servis ücreti, kişilerin ara toplamlarına **orantılı** dağıtılır.
3. Her dağıtımda **en büyük kalan (Hamilton)** yöntemi: aşağı yuvarla → artan kuruşları kesirli kısmı en büyük olanlara ver (eşitlikte deterministik: user_id sırası).
4. **Değişmez (invariant):** `Σ share_kurus == total_kurus` — her kayıtta sunucuda assert edilir.

### 4.2 Borç sadeleştirme
- Net bakiye: `alacak − borç` (kişi başına).
- **Tam çözüm (n ≤ 15):** alt küme DP — `dp[mask] = max(dp[mask \ {i}]) + [sum(mask)==0]`; en az transfer = `sıfır olmayan kişi sayısı − dp[tüm]`. Karmaşıklık O(2ⁿ·n). Sıfır toplamlı her alt grup içinde açgözlü eşleştirme ile transferler üretilir.
- **Yedek (n > 15):** en büyük borçlu ↔ en büyük alacaklı açgözlü yöntem (≤ n−1 transfer).
- Arayüzde hem **asıl borçlar** hem **sadeleştirilmiş plan** gösterilir.

### 4.3 Fiş ayrıştırıcı (`receipt_parser`)
- Satırları y-koordinatına göre sırala, aynı satırdaki blokları birleştir.
- Normalleştirme: `O→0`, `l→1` (yalnızca sayısal bağlamda), `,` ondalık ayırıcı, `*` ön ekli tutarlar.
- Kalıplar: `ÜRÜN ... *12,50`, `2 X 6,25`, `2 AD`, `KG`, `TOPLAM`, `TOPKDV`, `KDV`, `İNDİRİM`, `SERVİS`, `NAKİT/KREDİ KARTI` (durdurma satırları), tarih/fiş no/VKN (yok sayılır).
- Çıktı: `{items:[{name, qty, unitPrice, lineTotal, confidence}], total, discount, warnings[]}`.
- **Tutarlılık kontrolü:** `Σ lineTotal − indirim (+ servis) == TOPLAM` değilse fark ekranda kırmızı işaretlenir; kullanıcı onaylamadan harcama kaydedilemez.

---

## 5. Ödeme Simülasyonu

```
[Öde'ye bas] → idempotency_key üret (UUID, cihazda sakla)
     → POST /payments  (Idempotency-Key başlığı)
         sunucu: tutar & alıcıyı borç kaydından hesapla (istemciye güvenme)
                 INSERT payment(status=PENDING)  ← UNIQUE(key) çakışırsa mevcut kaydı döndür
                 provider.initiate(...)
     → [Simüle banka onay ekranı — açıkça "SİMÜLASYON" etiketli]
     → provider callback (POST /payments/callback, provider_event_id UNIQUE)
         tek DB işleminde: status=SUCCEEDED + borç kapanır   |   status=FAILED, borç açık
     → FCM ile iki tarafa sonuç bildirimi
```
- `PaymentProvider` soyut sınıfı: `initiate()`, `get_status()`, `parse_callback()` → `SimulatedProvider` (ayarlanabilir gecikme, % başarısızlık, zaman aşımı).
- PENDING iken yeni ödeme açılmaz; aynı anahtarla durum sorgulanır. FAILED sonrası yeni anahtarla yeniden denenebilir.
- Uygulama arka plana alınıp dönünce bekleyen ödeme için durum sorgusu yapılır.

---

## 6. Haftalık Zaman Çizelgesi

| Hafta | Tarih | İş paketi | Çıktı |
|---|---|---|---|
| **1** | 16–22 Kas | Repo + monorepo iskeleti, Docker Compose (Postgres), FastAPI & Flutter iskeletleri, DB şeması + Alembic, OpenAPI sözleşmesi, Figma tel çerçeveler (10–12 ekran), CI (pytest, `flutter analyze/test`). **Fiş toplamaya başla (sürekli).** | Çalışan boş uygulama + API |
| **2** | 23–29 Kas | Kayıt/giriş (JWT + argon2), secure storage, grup oluşturma, davet kodu ile katılma, **grup üyeliği kontrolü (her uç noktada)** | Auth + grup akışı |
| **3** | 30 Kas–6 Ara | Elle harcama ekranı, bölüşme motoru (eşit/oransal/ürün bazında + indirim/servis + Hamilton), **Hypothesis ile ≥1.000 rastgele senaryo** | Bölüşme motoru + testleri |
| **4** | 7–13 Ara | Bakiye hesaplama, borç sadeleştirme (DP + açgözlü), borç-alacak ekranı (asıl / sadeleştirilmiş) | **M1: Çekirdek MVP APK** |
| **5** | 14–20 Ara | 50+ fiş tamamlanır, kişisel bilgiler karartılır, etiketleme (JSON şeması); kamera ekranı (çerçeve kılavuzu, flaş) + ML Kit entegrasyonu | Etiketli veri seti v1 |
| **6** | 21–27 Ara | `receipt_parser` paketi + birim testleri; uygulamada **OCR değerlendirme modu** (veri setini cihazda koşup JSON çıktısı) | Ayrıştırıcı v1 + ilk doğruluk ölçümü |
| **7** | 28 Ara–3 Oca | Düzeltme ekranı (kalem ekle/sil/düzenle, toplam uyarısı, kalemlere kişi atama), taslaktan harcama; sunucu `/receipts/ai` (Gemini ile okuma) | Uçtan uca fiş → harcama |
| **8** | 4–10 Oca | Değerlendirme döngüsü: hata analizi → kural iyileştirme; ML Kit + kurallar vs yapay zekâ, **2 cihazda** doğruluk ve süre raporu | **M2: OCR hedefleri (%90 / %75)** |
| **9** | 11–17 Oca | Ödeme backend: `PaymentProvider`, durum makinesi, idempotency, callback; **eşzamanlılık testleri** (aynı anahtarla paralel istekler, tekrar callback) | Ödeme servisi + testleri |
| **10** | 18–24 Oca | Ödeme UI (onay → simüle banka → durum takibi → yeniden deneme), FCM (ödeme isteği, hatırlatma, sonuç), çift dokunma / ağ kesintisi / arka plan senaryoları | **M3: Özellikler tamam** |
| **11** | 25–31 Oca | Güvenlik & KVKK: OWASP kontrol listesi, IDOR testleri, rate limit, fiş görüntüsü silme politikası, IBAN maskeleme; sunucuya deploy, APK imzalama; 2 kişilik pilot test | Yayına hazır sürüm |
| **12** | 1–7 Şub | **Kullanılabilirlik testi**: ≥8 kullanıcı, görev senaryoları, kronometre ile süre, SUS anketi; kritik düzeltmeler | Test raporu, SUS puanı |
| **13** | 8–14 Şub | Bitirme raporu, sunum, demo videosu, son ölçümlerin tabloları; **tampon** | Teslim paketi |

> Yılbaşı ve final sınavları 7.–9. haftalara denk geliyor; o haftalardaki iş yükü kasıtlı olarak "iyileştirme" ağırlıklı tutuldu. Gecikme olursa ilk kesilecekler: FCM hatırlatmaları → iOS.

---

## 7. Başarı Ölçütleri ↔ Test Planı

| # | Hedef (öneri formu) | Nasıl test edilecek | Araç / çıktı |
|---|---|---|---|
| 1a | Fiş **toplamı** doğruluğu ≥ %90 | 50 fişte `toplam == etiket` oranı | `eval/score.py` → tablo (motor × cihaz) |
| 1b | Ürün **satırları** (ad, adet, fiyat) ≥ %75 | Alan düzeyinde eşleşme; ad için normalleştirilmiş benzerlik ≥ 0.8 (ölçüt raporda tanımlanır) | Aynı betik; kesinlik/duyarlılık/F1 |
| 1c | Okuma süreleri | ML Kit (cihaz) ve yapay zekâ (sunucu) ayrı ayrı, ≥2 cihaz | ms cinsinden ortanca / p90 |
| 2 | Paylar toplamı = fiş toplamı (kuruşu kuruşuna) | Hypothesis ile ≥1.000 rastgele senaryo + net bakiyeler toplamı = 0 | pytest raporu |
| 3 | Hiç mükerrer ödeme yok | Çift dokunma, ağ kesintisi + tekrar, arka plan + tekrar, **aynı anda 2–50 paralel istek**, tekrar gelen callback | pytest + `asyncio.gather`; integration_test |
| 4a | Fiş çekme → borç kapama < 3 dk (ort.) | Görev tabanlı test, ≥8 kullanıcı, kendi telefonlarında | Süre tablosu |
| 4b | SUS ≥ 70 | Test sonrası 10 maddelik Türkçe SUS | SUS puanı + dağılım |

**Ek testler:** Yetkisiz grup erişimi (403), başkasının IBAN'ı (görünmemeli), sunucu tarafında tutar manipülasyonu reddi.

---

## 8. Riskler ve Önlemler

| Risk | Olasılık | Önlem |
|---|---|---|
| OCR satır doğruluğu %75'in altında kalır | Orta | Kurallar zincir bazında (BİM/A101/Migros/restoran) ayarlanır; düzeltme ekranı zorunlu; sonuç dürüstçe raporlanır |
| 50 fiş toplanamaz / çeşitlilik düşük | Düşük | 1. haftadan itibaren her gün fiş saklama; arkadaşlardan fiş fotoğrafı |
| Takvim kayması (sınav dönemi) | Orta | Haftalık kilometre taşları; "Could" maddeleri kesilir |
| Ücretsiz barındırma kısıtları (uyku modu vb.) | Orta | Demo öncesi uyandırma; yedek olarak yerel sunucu + ngrok |
| Test kullanıcısı bulunamaz | Düşük | 12. hafta öncesi sınıf arkadaşlarından 10 kişilik liste |
| Gerçek ödeme beklentisi | — | UI'de her ödeme ekranında "SİMÜLASYON" etiketi; raporda 6493 sayılı Kanun gerekçesi |

---

## 9. Teslim Kontrol Listesi
- [ ] Kaynak kod (GitHub, README ile kurulum talimatı)
- [ ] İmzalı APK + kurulum notu
- [ ] Çalışan arka uç adresi (veya Docker Compose ile yerel kurulum)
- [ ] Etiketli, karartılmış fiş veri seti + etiket şeması
- [ ] OCR değerlendirme raporu (motor × cihaz, doğruluk + süre)
- [ ] Bölüşme/borç/ödeme test raporları
- [ ] Kullanılabilirlik testi protokolü, ham süreler, SUS sonuçları
- [ ] Bitirme raporu (mimari, veri modeli, algoritmalar, sonuçlar, sınırlılıklar) + sunum + demo videosu

---

## 10. Bu Hafta Yapılacaklar (Hafta 1)
1. Flutter SDK, Android Studio, Python 3.12, Docker Desktop, Git kurulumlarını doğrula.
2. GitHub reposunu aç, yukarıdaki klasör yapısını oluştur.
3. `docker-compose.yml` (Postgres) + FastAPI "hello" + `/health` uç noktası.
4. `flutter create app` → Riverpod + go_router + dio iskeleti, giriş ekranı taslağı.
5. Veri modelini Alembic ilk migration'ı olarak yaz.
6. Figma'da ana ekranlar: Giriş, Gruplar, Grup detayı, Harcama ekle, Fiş çek, Düzeltme, Borçlar, Öde, Ödeme durumu.
7. Fiş toplamaya başla (hedef: hafta 5 sonunda ≥ 50, en az 6 farklı işletme türü).
