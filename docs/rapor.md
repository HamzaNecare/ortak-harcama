<!--
BİTİRME RAPORU — TASLAK 1 (14 Aralık 2026)

- Yapı: MAKÜ Bucak BTF bitirme projesi şablonu. Metin son hâlini alınca Word şablonuna aktarılacak
  (Times New Roman, 12 punto, 1,5 satır aralığı; dizinler Word'de otomatik üretilir).
- [DOLDURULACAK: …] işaretli yerler henüz ölçülmemiş ya da bilinmeyen bilgilerdir. Tahminle
  doldurulmamalıdır. Hepsini listelemek için:  grep -n "DOLDURULACAK" docs/rapor.md
- Yazılan her sayının kaynağı EK 4'tedir; sayı değişirse orası da güncellenir.
-->

**T.C.**
**BURDUR MEHMET AKİF ERSOY ÜNİVERSİTESİ**
**BUCAK BİLGİSAYAR VE BİLİŞİM FAKÜLTESİ**
**[DOLDURULACAK: bölüm adı] BÖLÜMÜ**

**BİTİRME PROJESİ**

# FİŞ TARAMA VE BANKA ÖDEMESİ DESTEKLİ ORTAK HARCAMA YÖNETİMİ MOBİL UYGULAMASI

**Hamza Uğur NEÇARE**

**Danışman: Dr. Öğr. Üyesi Mehmet Ümit AK** [DOLDURULACAK: danışman adını ve unvanını doğrula]

**BURDUR, 2027**

---

# TEŞEKKÜR

[DOLDURULACAK: teşekkür metni — danışman, fiş toplamaya yardım edenler, test katılımcıları, aile; en fazla bir sayfa]

---

# SİMGELER VE KISALTMALAR DİZİNİ

| Kısaltma | Açıklama |
|---|---|
| ACID | Bölünmezlik, Tutarlılık, Yalıtım, Kalıcılık (Atomicity, Consistency, Isolation, Durability) |
| API | Uygulama Programlama Arayüzü |
| APK | Android Uygulama Paketi |
| DP | Dinamik Programlama |
| EXIF | Fotoğraf dosyasındaki üst veri (konum, zaman, cihaz modeli) |
| FAST | Fonların Anlık ve Sürekli Transferi |
| FCM | Firebase Cloud Messaging |
| HMAC | Özet Tabanlı İleti Doğrulama Kodu |
| IDOR | Güvensiz Doğrudan Nesne Başvurusu |
| JWT | JSON Web Token |
| KVKK | 6698 sayılı Kişisel Verilerin Korunması Kanunu |
| OCR | Optik Karakter Tanıma |
| OWASP | Open Worldwide Application Security Project |
| SUS | Sistem Kullanılabilirlik Ölçeği |
| TCMB | Türkiye Cumhuriyet Merkez Bankası |
| *b<sub>i</sub>* | *i* kişisinin net bakiyesi (kuruş) |
| *T* | Bölüşülecek tutar (kuruş) |
| *w<sub>i</sub>*, *W* | *i* kişisinin ağırlığı, ağırlıkların toplamı |

---

# ÖZET

**Bitirme Projesi**

**Fiş Tarama ve Banka Ödemesi Destekli Ortak Harcama Yönetimi Mobil Uygulaması**

**Hamza Uğur NEÇARE**

Burdur Mehmet Akif Ersoy Üniversitesi, Bucak Bilgisayar ve Bilişim Fakültesi, [DOLDURULACAK: bölüm] Bölümü

Danışman: Dr. Öğr. Üyesi Mehmet Ümit AK — [DOLDURULACAK: ay, yıl, sayfa sayısı]

Bu çalışmada arkadaş gruplarının, ev arkadaşlarının ve birlikte seyahat eden kişilerin ortak harcamalarını tek bir akışta yönetebildiği bir mobil uygulama geliştirilmiştir. Uygulama, Türkçe yazar kasa fişini telefon kamerasıyla okuyup düzenlenebilir bir harcama taslağına dönüştürmekte, harcamayı eşit, oransal ya da ürün bazında bölüşmekte, grup içi borçları en az sayıda transferle kapatacak biçimde sadeleştirmekte ve borcun mükerrer ödemeye karşı korunan simüle bir ödeme akışıyla kapatılmasını sağlamaktadır. Mobil uygulama Flutter, sunucu FastAPI ve PostgreSQL ile geliştirilmiştir. Fiş önce cihaz üzerinde Google ML Kit ve kural tabanlı bir ayrıştırıcıyla okunmakta, okunan kalemler fiş toplamını tutmadığında kullanıcının onayıyla bir yapay zekâ modeline başvurulmaktadır. Para tutarları kuruş cinsinden tamsayı olarak tutulmuş, artan kuruşlar en büyük kalan yöntemiyle dağıtılmıştır. Ayrıca her kullanıcının haftalık harcama payı, kendi geçmişinden Elastic Net regresyonuyla, önümüzdeki 12 aydaki payı ise Linear Regression ile tahmin edilmektedir.

Bölüşme motoru 3.000 rastgele senaryoyla sınanmış ve tamamında payların toplamı bölüşülen tutara eşit çıkmıştır. Borç sadeleştirme algoritması 2.800 rastgele senaryoda bütün bakiyeleri kapatmıştır. Aynı ödeme için eşzamanlı gönderilen 20 istekte tek bir ödeme kaydı oluşmuştur. Açık bir veri setinden seçilen ve geliştirme sırasında kullanılmayan 100 gerçek Türkçe fişte, telefonda çalışan okuma fiş toplamlarının %73'ünü, ürün satırlarının %49,1'ini doğru okumuştur; bu değerler %90 ve %75 hedeflerinin altındadır. Sunucuda çalışan açık bir görüntü-dil modeli aynı fişlerde toplamların %99'unu, satırların %81,7'sini; uygulamadaki gibi yalnızca telefonun doğrulayamadığı fişler modele gönderildiğinde ise birleşik akış %97'sini ve %76,1'ini doğru okumuştur. Açık bir veri setinde regresyon modelleri, gelecek haftanın harcamasını son 8 haftanın ortalamasından yaklaşık %22 daha az hatayla tahmin etmiştir. [DOLDURULACAK: kullanılabilirlik testinde ortalama görev süresi ve SUS puanı]

**Anahtar Kelimeler:** ortak harcama, optik karakter tanıma, fiş okuma, borç sadeleştirme, idempotentlik, harcama tahmini, mobil uygulama

---

# ABSTRACT

**Undergraduate Study**

**A Mobile Application for Shared Expense Management with Receipt Scanning and Bank Payment Support**

**Hamza Uğur NEÇARE**

Burdur Mehmet Akif Ersoy University, Bucak Faculty of Computer and Informatics, Department of [DOLDURULACAK: bölümün İngilizce adı]

Supervisor: Asst. Prof. Dr. Mehmet Ümit AK — [DOLDURULACAK: ay, yıl, sayfa sayısı]

In this study, a mobile application was developed that allows groups of friends, housemates and travel companions to manage shared expenses in a single flow. The application reads Turkish cash register receipts with the phone camera and turns them into an editable expense draft, splits the expense equally, proportionally or item by item, simplifies the debts within the group so that they are settled with the minimum number of transfers, and lets users settle a debt through a simulated payment flow that is protected against duplicate payments. The mobile application was built with Flutter, and the server with FastAPI and PostgreSQL. A receipt is first read on the device with Google ML Kit and a rule-based parser; when the items do not add up to the receipt total, an artificial intelligence model is consulted with the user's consent. Monetary amounts are stored as integers in kuruş, and leftover kuruş are distributed with the largest remainder method. In addition, each user's weekly share of the spending is forecast from their own history with Elastic Net regression.

The splitting engine was tested with 3,000 random scenarios, and in all of them the shares added up exactly to the amount being split. The debt simplification algorithm settled all balances in 2,800 random scenarios. When 20 concurrent requests were sent for the same payment, only one payment record was created. On 100 real Turkish receipts from an open dataset, held out during development, on-device reading got 73% of the receipt totals and 49.1% of the item lines right, below the 90% and 75% targets. On the same receipts, an open vision-language model running on our own server got 99% of the totals and 81.7% of the lines right; the combined flow used in the application, which sends only the receipts the phone cannot verify, got 97% and 76.1%. On an open dataset, the regression models forecast the next week's spending with about 22% less error than the average of the last 8 weeks. [DOLDURULACAK: results of the usability test]

**Keywords:** shared expenses, optical character recognition, receipt parsing, debt simplification, idempotency, spending forecast, mobile application

---

# 1. GİRİŞ

## 1.1. Problemin Tanımı

Arkadaş grupları, ev arkadaşları ve birlikte seyahat eden kişiler ortak harcamalarını çoğunlukla mesajlaşma uygulamaları, elle tutulan notlar ya da hesap tablolarıyla takip etmektedir. Restoran hesabı, ortak market alışverişi veya seyahat gideri gibi durumlarda herkesin payının elle hesaplanması gerekmekte; indirim, servis ücreti ve kişiye özel ürünler bu hesabı zorlaştırmaktadır. Hesap çoğu zaman pratik olduğu için eşit bölünmektedir. Oysa eşit bölüşmenin tüketimi artırdığı ve katılımcıların çoğunun bireysel ödemeyi tercih ettiği bir saha deneyinde gösterilmiştir (Gneezy vd., 2004).

Paylar belirlendikten sonra da süreç bitmemektedir. Kimin kime ne kadar borçlu olduğu ayrıca takip edilmekte, banka bilgileri tek tek paylaşılmakta ve ödemeler hatırlatılmaktadır. Bu durum hesap hatalarına, unutulan borçlara ve aynı borcun iki kez ödenmesine yol açabilmektedir.

## 1.2. Projenin Amacı ve Kapsamı

Projenin amacı; fiş okuma, bölüşme, borç takibi ve ödeme adımlarını tek bir mobil uygulamada birleştirmektir. Geliştirilen sistemde kullanıcılar grup oluşturabilmekte ya da davet kodu veya karekodla bir gruba katılabilmekte, harcamaları elle ya da fiş fotoğrafıyla girebilmekte, harcamayı eşit, oransal veya ürün bazında bölüşebilmekte, borç ve alacaklarını güncel olarak görebilmekte, harcamalarının aylık ve kategoriye göre özetini ve bu haftaki paylarının tahminini inceleyebilmekte, kira gibi düzenli giderlerin her ay kendiliğinden eklenmesini sağlayabilmekte ve borçlarını simüle bir ödeme akışıyla kapatabilmektedir.

Kullanıcının banka hesabından transfer başlatmak, 6493 sayılı Kanun kapsamında TCMB izni gerektiren bir ödeme hizmetidir. Bu nedenle ödeme adımı gerçek para hareketi içermeyen bir simülasyon olarak geliştirilmiş ve ilgili tüm ekranlarda "SİMÜLASYON" ibaresiyle belirtilmiştir. Mağaza yayını, çoklu para birimi ve çevrimdışı eşitleme kapsam dışında bırakılmıştır.

## 1.3. Başarı Ölçütleri

Öneri formunda tanımlanan ölçütler Tablo 1.1'de verilmiştir.

**Tablo 1.1.** Projenin başarı ölçütleri ve bu taslak yazılırkenki durumları

| No | Ölçüt | Hedef | Durum |
|---|---|---|---|
| 1a | Fiş toplamının doğru okunma oranı (50 fiş) | ≥ %90 | Sağlandı: açık veri setinden 100 saklı gerçek fişte, uygulamadaki akışla %97 (yalnızca telefonda %73, yalnızca yapay zekâyla %99) (Bölüm 4.2.2) |
| 1b | Ürün satırlarının (ad, adet, fiyat) doğru okunma oranı | ≥ %75 | Sağlandı: aynı fişlerde, uygulamadaki akışla %76,1 (yalnızca telefonda %49,1, yalnızca yapay zekâyla %81,7) (Bölüm 4.2.2) |
| 2 | Payların toplamının fiş toplamına eşitliği | Tüm senaryolar | Sağlandı (Bölüm 4.3) |
| 3 | Mükerrer ödeme kaydı | 0 | Sağlandı (Bölüm 4.5) |
| 4a | Fiş çekiminden borç kapatmaya kadar geçen ortalama süre | < 3 dakika | Ölçülmedi (Bölüm 4.8) |
| 4b | SUS puanı (en az 8 kullanıcı) | ≥ 70 | Ölçülmedi (Bölüm 4.8) |

## 1.4. Raporun Düzeni

Bölüm 2'de ilgili çalışmalar ve kavramlar özetlenmiştir. Bölüm 3'te kullanılan araçlar, sistemin mimarisi, algoritmalar ve test yöntemi açıklanmıştır. Bölüm 4'te elde edilen bulgular tartışılmış, Bölüm 5'te sonuçlar ve öneriler verilmiştir.

---

# 2. GENEL BİLGİLER

Bu bölüm, öneri formundaki literatür taramasının projede kullanılan tasarım kararlarını destekleyen kısmının özetidir.

## 2.1. Ortak Harcamanın Davranışsal Yönü

Gneezy vd. (2004), altı kişilik gruplarla bir restoranda yaptıkları saha deneyinde, hesap eşit bölündüğünde katılımcıların daha fazla tükettiğini ve bunun verimlilik kaybına yol açtığını göstermiştir. Crokidakis ve Sigaud (2025) ise grup büyüdükçe bireysel tüketim farklarının birbirini dengelediğini modellemiştir; buna göre iki ila dört kişilik küçük gruplarda eşit bölüşmenin doğurduğu farklar daha belirgin olabilir. Bu bulgular, eşit bölüşmenin yanında ürün bazında bölüşme seçeneğinin de sunulmasını desteklemektedir.

Perry ve Ferreira (2018), ödemeyi tek bir an olarak değil; hazırlık, ödeme ve sonrasındaki kayıt tutmayı kapsayan bir süreç olarak ele almaktadır. Tandon vd. (2022) ise Venmo uygulamasında varsayılan olarak herkese açık olan ödeme notlarının istenmeyen gizlilik sızıntılarına yol açtığını göstermiştir. Bu nedenle geliştirilen sistemde harcama ve ödeme kayıtları yalnızca grup üyelerine gösterilmektedir.

## 2.2. Mevcut Uygulamalar

Öneri aşamasında incelenen başlıca uygulamalar Splitwise ve tricount olmuştur (Tablo 2.1).

**Tablo 2.1.** İncelenen uygulamalar ile geliştirilen sistemin karşılaştırması

| Çözüm | Fiş okuma | Bölüşme | Ödeme |
|---|---|---|---|
| Splitwise (Splitwise, Inc., t.y.) | OCR ile kalemlere ayırma, yalnızca ücretli sürümde; Türkçe arayüz yok | Eşit, yüzde, pay, tam tutar | Nakit kaydı; ABD ve Hindistan'a özgü entegrasyonlar |
| tricount (tricount, t.y.) | Fiş fotoğrafı eklenir, içeriği okunmaz | Eşit veya kişiye özel pay | Ödeme isteği; bunq kartı entegrasyonu |
| **Geliştirilen sistem** | Türkçe fişte cihaz üzerinde OCR, gerektiğinde onaylı yapay zekâ okuması, zorunlu kullanıcı kontrolü | Eşit, oransal, ürün bazında | Mükerrer ödemeye karşı korunan simülasyon |

Uygulamalara ait bilgiler 2 Kasım 2026 tarihli incelemeye dayanmaktadır.

## 2.3. Fiş Görüntülerinden Bilgi Çıkarımı

Fiş okuma iki aşamalı bir problemdir: görüntüdeki metnin tanınması ve tanınan metinden ürün, adet, fiyat ve toplam gibi alanların çıkarılması. Huang vd. (2019), 1.000 taranmış fişten oluşan SROIE veri setiyle düzenledikleri yarışmanın sonucunda bilgi çıkarımı görevinin hâlâ zor olduğunu belirtmiştir. Xu vd. (2020), metni ve metnin sayfadaki konumunu birlikte öğrenen LayoutLM modeliyle bu görevdeki başarımı artırmıştır. Kim vd. (2022) ise OCR hatalarının sonraki adımlara taşındığına dikkat çekerek, görüntüden doğrudan yapılandırılmış çıktı üreten Donut modelini önermiştir.

Türkçe için durum daha sınırlıdır. Göksu Öztürk vd. (2025), 38 çalışmayı inceledikleri derlemede açık veri seti eksikliğini ve tekrarlanabilir kıyaslama setlerinin yokluğunu temel engeller arasında saymıştır. Türkçe fişler özelinde Yıldızak vd. (2024), OCR kullanan LayoutLMv3 ile OCR kullanmayan Donut modellerini karşılaştırmıştır. Sivas Cumhuriyet Üniversitesi'nden bir ekip ise Türkiye'nin farklı sektörlerinden toplanmış 1.068 fiş fotoğrafını ürün düzeyindeki etiketleriyle açık lisansla paylaşmıştır (SCU-CENG, 2025). Bu çalışmadaki gerçek fiş ölçümü bu veri setiyle yapılmıştır.

Bu çalışmada iki yaklaşım birlikte kullanılmıştır. Birinci adım, cihaz üzerinde çalışan hazır bir OCR motoru (Google, t.y.) ile kural tabanlı ayrıştırmadır. İkinci adım, görüntüden doğrudan yapılandırılmış çıktı üreten çok kipli bir yapay zekâ modelidir ve yalnızca birinci adım yetersiz kaldığında devreye girer.

## 2.4. Borç Sadeleştirme Problemi

Bir gruptaki borçları kapatmak için yapılacak transferler yalnızca kişilerin net bakiyelerine bağlıdır. Pătcaş (2012), borçları en az sayıda transferle kapatma probleminin kuvvetli anlamda NP-zor olduğunu kanıtlamıştır. Pătcaş ve Bartha (2019), *n* kişilik her örneğin en fazla *n* − 1 transferle çözülebildiğini ve en iyi çözümün, kişilerin bakiyeleri toplamı sıfır olan en fazla sayıda ayrık gruba bölünmesine denk olduğunu göstermiştir. Arkadaş grupları küçük olduğundan kesin çözüm pratikte hesaplanabilir.

## 2.5. Para Hesaplarında Doğruluk

İkili kayan noktalı gösterimde 0,1 gibi ondalık değerler tam olarak temsil edilememekte ve yuvarlama hataları birikebilmektedir (Goldberg, 1991). Fowler (2002), bir tutarı verilen oranlara göre hiç kuruş kaybetmeden bölen bir dağıtma işlemi tanımlamıştır; örneğin 10 TL üç kişiye 3,34 + 3,33 + 3,33 TL olarak dağıtılır. Artan kuruşların kime yazılacağı sorusu, seçimlerde sandalye dağıtımı problemine benzemektedir. Hamilton (en büyük kalan) yönteminde paylar önce aşağı yuvarlanır, artan birimler kesirli kısmı en büyük olanlara verilir (Balinski ve Young, 2001).

## 2.6. Ödeme İşlemlerinde Tutarlılık

Haerder ve Reuter (1983), veri tabanı işlemlerinin dört temel özelliğini ACID kısaltmasıyla adlandırmıştır. Banka gibi dış bir sisteme bağlı ödemeler tek bir veri tabanı işlemine sığmadığından, Garcia-Molina ve Salem (1987) tarafından önerilen saga yaklaşımıyla kısa adımlara ayrılabilir.

Helland (2012), dağıtık sistemlerde iletilerin kaybolabileceğini, çoğalabileceğini ve sırasının değişebileceğini vurgulayarak idempotentliği güvenilir sistemlerin temel özelliği olarak ele almıştır. HTTP standardında POST yöntemi idempotent kabul edilmemektedir (Fielding vd., 2022). Jena ve Dalal (2025) tarafından hazırlanan standart taslağı, bu eksikliği gidermek için istemcinin aynı işlemin tekrarlarında aynı anahtarı gönderdiği `Idempotency-Key` başlığını tanımlamaktadır.

## 2.7. Türkiye'deki Ödeme Altyapısı ve Yasal Çerçeve

Türkiye'de kişiden kişiye anlık ödeme altyapısı olan FAST, 8 Ocak 2021'de kullanıma açılmıştır (TCMB, 2021). Bankalar 1 Aralık 2022'den itibaren açık bankacılık hizmetlerini BKM'nin geliştirdiği GEÇİT altyapısı üzerinden sunmaya başlamıştır (TCMB, 2022). Kullanıcı adına ödeme emri başlatmak, 6493 sayılı Kanun'da düzenlenen ve TCMB izni gerektiren bir hizmettir (6493 sayılı Kanun, 2013; 7192 sayılı Kanun, 2019). Bu çerçeve, projede ödeme katmanının değiştirilebilir bir arayüz arkasında simülasyon olarak tasarlanmasının gerekçesidir.

---

# 3. MATERYAL VE YÖNTEM

## 3.1. Materyal

### 3.1.1. Yazılım Araçları

Projede kullanılan başlıca araçlar Tablo 3.1'de verilmiştir. Tamamı açık kaynaklı ya da ücretsiz katmanı bulunan araçlardır.

**Tablo 3.1.** Kullanılan yazılım araçları

| Katman | Araç | Sürüm | Kullanım amacı |
|---|---|---|---|
| Mobil uygulama | Flutter (Dart) | 3.50.0 | Tek kod tabanıyla Android, iOS ve web |
| | flutter_riverpod | 3.5.0 | Durum yönetimi |
| | go_router | 18.1.4 | Ekranlar arası yönlendirme |
| | dio | 5.11.1 | Sunucuyla HTTP iletişimi |
| | google_mlkit_text_recognition | 1.0.3 | Cihaz üzerinde metin tanıma |
| | mobile_scanner / qr_flutter | 7.5.1 / 4.1.0 | Davet karekodunun okunması / gösterilmesi |
| | flutter_secure_storage | 11.2.0 | Oturum anahtarının güvenli saklanması |
| Sunucu | Python | ≥ 3.12 | Sunucu dili |
| | FastAPI | 0.163.1 | REST API |
| | SQLAlchemy / Alembic | 2.1.8 / 1.20.1 | Veri erişimi / şema sürümleme |
| | Pillow | 13.0.0 | Fiş görüntüsünün doğrulanması ve temizlenmesi |
| | Ollama | 0.40.25 | Açık modelin sunucuda çalıştırılması |
| | Qwen3-VL | 4B Instruct, Q4_K_M | Yapay zekâ ile fiş okuma |
| | Gemini API | gemini-3.8-flash | İsteğe bağlı ikinci okuyucu (ölçülmedi) |
| Veri tabanı | PostgreSQL | 16 | Kalıcı veri |
| Model eğitimi | scikit-learn / pandas | 1.7.2 / 2.3.3 | Harcama tahmini modellerinin bilgisayarda eğitilmesi ve karşılaştırılması |
| Test | pytest / Hypothesis | 9.2.0 / 6.170.15 | Birim ve özellik tabanlı testler |
| Altyapı | Docker, GitHub Actions | — | Yerel ortam, dağıtım imajı, sürekli tümleştirme |

### 3.1.2. Donanım

Geliştirme Windows 11 yüklü bir kişisel bilgisayarda, cihaz testleri Pixel 7 profilli bir Android emülatöründe (API 36) yapılmıştır. Web sürümü bir iPhone'un tarayıcısında da denenmiştir. [DOLDURULACAK: OCR doğruluğunun ve süresinin ölçüldüğü en az iki gerçek Android telefonun modelleri]

### 3.1.3. Fiş Veri Seti

Değerlendirme için en az 50 gerçek Türkçe fişin en az altı farklı işletme türünden toplanması planlanmıştır. Ham fotoğraflardaki kart numarası, ad-soyad, telefon ve benzeri kişisel bilgiler karartılmakta, ham görüntüler sürüm kontrolüne alınmamaktadır. Her fiş için ürün adı, adet, birim fiyat, satır tutarı, indirim, servis ücreti ve toplam elle etiketlenmektedir (EK 2).

Proje süresince yeterli sayıda fiş toplanamadığından gerçek fiş ölçümü açık bir veri setiyle yapılmıştır (SCU-CENG, 2025). MIT lisanslı bu veri setinde Türkiye'nin farklı sektörlerinden, çeşitli telefonlarla çekilmiş 1.068 fiş fotoğrafı bulunmaktadır. Fotoğraflarda bulanıklık, eğiklik, solma, kıvrılma ve yırtılma gibi gerçek koşullar vardır; bir kısmı yan çekilmiştir. Her fiş için işletme adı, tarih, toplam, toplam KDV ve ürün listesi (ad, KDV oranı, satır tutarı; bazı satırlarda adet) etiketlenmiştir.

Etiketler bu çalışmanın şemasına (EK 2) bir betikle çevrilmiş ve denetlenmiştir (`eval/prepare_scu.py`). Etiketlerde indirim alanı bulunmadığından, ürün tutarlarının toplamı fiş toplamını aşıyorsa aradaki fark indirim sayılmıştır (62 fiş). Ürün tutarlarının toplamı fiş toplamından az olan 15 fiş hatalı etiketli kabul edilmiştir. Bunlarla birlikte okunamayan tutar ya da ad içeren 5 fiş ve telefonda karşılaşılmayan biçimdeki (TIFF, BMP) 4 fiş çıkarılmıştır. Kalan 1.044 fişten sabit bir rastgelelikle iki küme seçilmiştir:

- **Geliştirme kümesi** (100 fiş, 246 satır, 66 işletme): ayrıştırıcının hatalarını incelemek ve kurallarını iyileştirmek için kullanılmıştır.
- **Saklı küme** (100 fiş, 230 satır, 65 işletme): yalnızca son ölçümde bir kez kullanılmış, hataları incelenmemiştir.

Fişlerin %63'ü tek ürünlüdür (akaryakıt, otopark, restoran). İki kümede de tek ve çok ürünlü fişlerin oranı veri setindekiyle aynı tutulmuştur. [DOLDURULACAK: planlanan 50 kişisel fiş yerine açık veri setinin kullanılmasına ilişkin danışman onayı]

Ölçüm düzeninin uçtan uca çalıştığını doğrulamak için ayrıca 12 sentetik fiş (8 market, 4 restoran; toplam 58 ürün satırı) üretilmiştir. Sentetik görüntülere rastgele soluk mürekkep, ±2,5° eğiklik, bulanıklık, gürültü ve JPEG sıkıştırması uygulanmıştır. Bu fişler gerçek veri setinin yerini tutmamaktadır.

## 3.2. Sistem Mimarisi

Sistem; mobil uygulama, sunucu ve veri tabanından oluşmaktadır (Şekil 3.1). Fiş ayrıştırıcı, uygulamadan bağımsız saf Dart paketi olarak yazılmıştır. Aynı paket hem uygulamada hem de değerlendirme betiğinde kullanıldığından, ölçülen doğruluk uygulamadaki davranışı yansıtmaktadır.

```mermaid
flowchart TB
  subgraph mobil["Mobil uygulama (Flutter)"]
    ui["Ekranlar"] --> durum["Durum yönetimi"]
    kamera["Kamera / galeri"] --> mlkit["ML Kit metin tanıma"]
    mlkit --> ayristirici["receipt_parser"]
    ayristirici --> ui
  end
  subgraph sunucu["Sunucu (FastAPI)"]
    api["REST API + yetki denetimi"] --> bolusme["Bölüşme motoru"]
    api --> borc["Bakiye ve borç sadeleştirme"]
    api --> odeme["Ödeme servisi"]
    api --> okuyucu["ReceiptReader arayüzü"]
    odeme --> banka["PaymentProvider arayüzü: simüle banka"]
  end
  durum -- "HTTPS / JSON" --> api
  okuyucu -- "yalnızca kullanıcı onayıyla" --> yerel["Ollama: Qwen3-VL 4B (kendi bilgisayarımız)"]
  okuyucu -. "isteğe bağlı" .-> gemini["Gemini API"]
  api --> db[("PostgreSQL")]
```

**Şekil 3.1.** Sistemin genel mimarisi

Dış hizmetlere bağlı iki bileşen soyut arayüzlerin arkasına yerleştirilmiştir. `PaymentProvider` arayüzü simüle bankanın ileride lisanslı bir sağlayıcıyla, `ReceiptReader` arayüzü ise yapay zekâ modelinin değiştirilmesine olanak tanımaktadır. Nitekim geliştirme sırasında bulut hizmetinden (Gemini) kendi sunucumuzdaki açık modele bu arayüz sayesinde, uygulama ekranları değişmeden geçilmiştir.

## 3.3. Veri Modeli

Veri modelinin ödeme ve bölüşmeyle ilgili kısmı Şekil 3.2'de gösterilmiştir.

```mermaid
erDiagram
  USERS ||--o{ GROUP_MEMBERS : "uyedir"
  GROUPS ||--o{ GROUP_MEMBERS : "icerir"
  GROUPS ||--o{ EXPENSES : "harcamalari"
  EXPENSES ||--o{ EXPENSE_ITEMS : "kalemleri"
  EXPENSE_ITEMS ||--o{ ITEM_ASSIGNMENTS : "paylasanlari"
  EXPENSES ||--o{ EXPENSE_SHARES : "paylari"
  GROUPS ||--o{ PAYMENTS : "odemeleri"
  PAYMENTS ||--o{ PAYMENT_EVENTS : "bildirimleri"
  GROUPS ||--o{ RECURRING_EXPENSES : "duzenli giderleri"
  RECURRING_EXPENSES ||--o{ RECURRING_PARTICIPANTS : "paylasanlari"
  RECURRING_EXPENSES |o--o{ EXPENSES : "olusturur"
  EXPENSES {
    uuid id PK
    bigint total_kurus
    bigint discount_kurus
    bigint service_kurus
    enum split_type
    enum category
    date spent_on
  }
  RECURRING_EXPENSES {
    uuid id PK
    bigint amount_kurus
    int day_of_month
    date next_on
  }
  EXPENSE_SHARES {
    uuid expense_id PK
    uuid user_id PK
    bigint share_kurus
  }
  PAYMENTS {
    uuid id PK
    bigint amount_kurus
    enum status
    string idempotency_key
    string request_hash
  }
  PAYMENT_EVENTS {
    uuid id PK
    string provider_event_id UK
  }
```

**Şekil 3.2.** Veri modelinin temel tabloları

Tasarımda üç kural izlenmiştir:

1. **Tutarlar tamsayıdır.** Bütün para tutarları kuruş cinsinden 64 bit tamsayı olarak tutulmuş, para hesabında kayan noktalı sayı kullanılmamıştır. Tartılı ürünlerin miktarı ondalıklıdır; ancak bölüşme hesabı miktar üzerinden değil, satır tutarı üzerinden yapılmaktadır.
2. **Bakiye saklanmaz.** Net bakiyeler her sorguda harcama payları ve başarılı ödemelerden hesaplanmaktadır. Böylece bakiye ile hareketler arasında tutarsızlık oluşamaz.
3. **Birincil anahtarlar tahmin edilemez.** Sıralı tamsayılar yerine rastgele UUID kullanılmıştır.

Şemada ayrıca anlık bildirim, IBAN ve fiş kaydı için ayrılmış alanlar bulunmaktadır. Bunlar bu sürümde kullanılmamaktadır.

## 3.4. Fiş Okuma

### 3.4.1. Genel Akış

Fiş okuma akışı Şekil 3.3'te verilmiştir. Temel ilke, okuma sonucunun kesin kabul edilmemesidir: her sonuç kullanıcıya düzenlenebilir bir taslak olarak sunulmakta ve kalemlerin toplamı fişte yazan toplamla karşılaştırılmaktadır.

```mermaid
flowchart TD
  foto["Fiş fotoğrafı"] --> cihaz{"Cihazda OCR var mı?"}
  cihaz -- "evet" --> ocr["ML Kit + kural tabanlı ayrıştırıcı"]
  ocr --> tutarli{"Kalemler fiş toplamını tutuyor mu?"}
  tutarli -- "evet" --> taslak["Düzenlenebilir taslak"]
  tutarli -- "hayır" --> onay{"Yapay zekâya gönderilsin mi?"}
  cihaz -- "hayır (web)" --> onay
  onay -- "kullanıcı onayladı" --> ai["Sunucu: görüntüyü temizle, modele okut, doğrula"]
  onay -- "kendim düzelteyim" --> taslak
  ai --> taslak
  taslak --> kontrol["Toplam kontrolü + kullanıcı onayı"]
  kontrol --> kayit["Harcama kaydı"]
```

**Şekil 3.3.** Fiş okuma akışı

Tutarlılık koşulu Denklem (3.1) ile tanımlanmıştır:

```math
\sum_{j} k_j - \text{indirim} + \text{servis} = \text{fiş toplamı} \tag{3.1}
```

Burada *k<sub>j</sub>*, *j* kaleminin satır tutarıdır. Koşul sağlanmadığında fark ekranda gösterilmekte ve kullanıcı "Kontrol ettim, farka rağmen kaydet" seçeneğini işaretlemeden harcama kaydedilememektedir.

### 3.4.2. Satırların Oluşturulması ve Eğiklik Düzeltmesi

ML Kit, ürün adlarını ve fiyatları çoğu zaman ayrı metin blokları olarak döndürmektedir. Bu blokların aynı fiş satırında birleştirilmesi için düşey merkezleri karşılaştırılmaktadır. Fotoğraf hafif dönmüşse satırın sağ ucundaki fiyat bir üst ya da alt satırla karışabildiğinden önce eğiklik tahmin edilmektedir.

Sola dayalı satırların sol kenarları, düz bir fotoğrafta düşey bir çizgi oluşturur. Ardışık sol kenar noktaları arasındaki eğimlerin ortancası fotoğrafın dönme miktarını verir. Ortanca kullanılması, ortalanmış başlık gibi aykırı satırların etkisini azaltmaktadır. Tahmin ±0,15 (yaklaşık ±8,5°) ile sınırlandırılmıştır. Düzeltilmiş düşey merkezleri arasındaki fark, ortanca satır yüksekliğinin yarısından az olan bloklar aynı satıra yerleştirilmektedir.

Bu yöntem küçük açılar içindir. Gerçek fişlerin yaklaşık dörtte biri telefon yan tutularak çekilmiştir. ML Kit bu fotoğraflardaki yazıyı okuyabilmekte, ancak kutuları fotoğrafın kendi koordinatlarında verdiğinden bir satırın parçaları alt alta görünmektedir. Bu nedenle her satır için ML Kit'in verdiği köşe noktalarından yazının yönü hesaplanmaktadır. Satırların en az %60'ının yönü aynı çeyreğe (90°, 180° ya da 270°) düşüyorsa bütün kutular o kadar geri döndürülmektedir. 90°'nin katlarıyla döndürme kayıpsızdır; kalan küçük eğikliği yukarıdaki yöntem düzeltmektedir.

### 3.4.3. Kural Tabanlı Ayrıştırma

Oluşturulan her satır; başlık, ürün, miktar, indirim, servis, KDV, toplam veya ödeme bilgisi olarak sınıflandırılmaktadır. Başlıca kurallar şunlardır:

- Anahtar kelimeler, Türkçe karakterler ve OCR'ın karıştırdığı rakamlar (0/O, 1/I) sadeleştirildikten sonra aranır; böylece "T0PLAM" da tanınır.
- Satır sonundaki tutarda harf olarak okunan rakamlar düzeltilir (ör. `*34,5O` → `*34,50`). Düzeltilen satırın güven değeri düşürülür.
- "2 AD X 12,50" veya "0,745 KG X 49,90" biçimindeki satırlar ürün değil, izleyen ürünün miktarıdır. Miktar ile birim fiyatın çarpımı satır tutarından 1 kuruştan fazla sapıyorsa satır belirsiz sayılır.
- Bir ürünün hemen altındaki indirim o üründen, diğer indirimler fişin genelinden düşülür.
- Toplam satırından sonraki ödeme ve para üstü bilgileri yok sayılır.

Geliştirme kümesindeki hatalar incelenerek gerçek fişlerde sık görülen şu OCR hataları için kurallar eklenmiştir:

- **Ürün adına karışan KDV oranı.** `%08` gibi oranlar çoğu zaman `S08`, `508`, `Z08`, `X8` biçiminde okunmakta ve ürün adının sonuna eklenmektedir. Türkiye'deki oranlara (0, 1, 8, 10, 18, 20) uyan bu parçalar silinmektedir. Öneksiz `20` gibi sayılar gerçek ürün adının parçası olabileceği için silinmemektedir.
- **Anahtar kelimelerin yanlış okunması.** `KDV` yerine `KDY` ya da `KDU`; `TOPLAM` yerine `TOPL AM`, `TOPLM` ya da `TOPAM`; `NAKİT` yerine `NAK İT` okunabilmektedir. Bu satırlar ürün sanılmamaktadır.
- **Tutar biçimi.** Tutarın önündeki yıldız `#`, `×`, `+` ya da `$`; kuruş ayırıcısı boşluk ya da tire olarak okunabilmektedir (`#900, 00`, `*200-00`).
- **Satır düzeni.** Ürün adı ile tutarı ayrı satırlara düşebilmektedir. Tutarı olmayan bir `TOPKDV` satırının ardından KDV tutarı `TOPLAM` satırına, asıl toplam bir alt satıra kayabilmektedir. Tartılı ürün satırları küçük harfle (`0,350 kg x 56,95`), akaryakıtta birim fiyat üç ondalıkla (`39,430`) yazılabilmektedir.
- **Harf yerine sıfır.** Harflerin arasındaki sıfır O harfine çevrilmektedir (`0TOPARK` → `OTOPARK`).

Güven değeri 0,9'un altında olan kalemler düzeltme ekranında vurgulanmaktadır.

### 3.4.4. Yapay Zekâ ile Okuma

Öneri formunda, cihazdaki okumanın yetersiz kaldığı durumlar için sunucuda Tesseract ve OpenCV kullanılması öngörülmüştü. Danışmanın projeye yapay zekâ eklenmesi yönündeki önerisi üzerine bu adım, görüntüden doğrudan yapılandırılmış çıktı üreten bir yapay zekâ modeliyle değiştirilmiştir. Böylece OCR hatalarının ayrıştırma adımına taşınması sorunu (Kim vd., 2022) bu yolda ortadan kalkmakta, cihazda OCR bulunmayan web sürümünde de fiş fotoğrafı okunabilmektedir.

Okuma şu adımlardan oluşmaktadır:

1. **Onay:** Fotoğraf cihazdan çıkmadan önce, her fotoğraf için ayrı onay istenir. Onay penceresinde fotoğrafı kimin okuyacağı (uygulamanın sunucusu ya da Google) ve kişisel bilgi içeren fişlerin gönderilmemesi gerektiği belirtilir.
2. **Düzeltme ve temizleme:** Telefon, ML Kit'in bulduğu yazı alanını ve yazının yönünü fotoğrafla birlikte gönderir. Sunucu görüntüyü doğrular, bu alana göre kırpar, yazı düz duracak biçimde döndürür ve yeniden kodlar. Böylece konum, çekim zamanı ve telefon modeli gibi üst veriler silinir.
3. **Okuma:** Model önce fotoğrafta fiş olup olmadığını belirtir, sonra fişteki satırları aynen aktarır, ardından ürünleri ve toplamı önceden tanımlanmış bir JSON şemasına uygun biçimde yazar. Yanıt akarken okunur; fotoğrafta fiş yoksa ya da model aynı satırı tekrarlamaya başlarsa işlem hemen kesilir.
4. **Hesap ve doğrulama:** Tutarların kuruşa çevrilmesi, miktar satırlarının ürünlerle eşleştirilmesi ve indirimlerin düşülmesi modele bırakılmaz, sunucudaki kurallarla yapılır. Yarım kalan ya da sınır dışı değer içeren yanıtlar reddedilir. Kalemler toplamı tutmuyorsa sunucu bunu düzeltmez, farkı kullanıcı görür.

Okuyucu olarak, 4 milyar parametreli açık bir görüntü-dil modeli olan Qwen3-VL'nin (Bai vd., 2025) nicemlenmiş sürümü, 8 GB belleğe sahip bir dizüstü ekran kartında (NVIDIA RTX 4060) çalıştırılmıştır. Başlangıçta kullanılması planlanan bulut hizmetinin ücretsiz katmanı günde 20 istekle sınırlıdır ve gönderilen içerik ürün geliştirmede kullanılabilmektedir. Kendi sunucumuzdaki modelde istek sınırı yoktur ve fotoğraf üçüncü tarafa gitmemektedir. Bulut okuyucusu isteğe bağlı olarak korunmuştur.

Model yeniden eğitilmemiş, yalnızca yönergesi ve çevresindeki kurallar geliştirme kümesinde düzenlenmiştir. En belirleyici karar modelin ve kodun görev paylaşımıdır. İlk denemede model rakamları doğru okuduğu hâlde kuruşa çevirirken basamak hatası yapmıştır (4,75 TL için 4.750 kuruş). Geliştirme kümesinin ilk 20 fişinde, tutarların modelden fişte yazdığı gibi istenmesi ve çevirmenin koda bırakılması toplam doğruluğunu %60'tan %80'e; satırların önce aynen yazdırılması, boş yanıta izin verilmemesi ve miktarların koddaki çarpım kontrolüyle eşleştirilmesi ise %100'e çıkarmıştır. Miktar satırı, konumuna göre değil, miktar ile birim fiyatın çarpımı hangi ürünün tutarını veriyorsa ona atanmaktadır. Tutarı aktarılan satırlarda bulunmayan ürünler belirsiz olarak işaretlenmektedir.

Fotoğraf ve okuma sonucu sunucuda saklanmamaktadır. Bölüşme hesabında yapay zekâ kullanılmamaktadır; hesap her durumda Bölüm 3.5'teki motorla yapılmaktadır.

## 3.5. Bölüşme Motoru

*T* kuruşluk bir tutarın *w<sub>i</sub>* ağırlıklarıyla bölüşülmesinde her kişinin payı önce aşağı yuvarlanır:

```math
s_i = \left\lfloor \frac{T \cdot w_i}{W} \right\rfloor, \qquad W = \sum_i w_i \tag{3.2}
```

Artan $r = T - \sum_i s_i$ kuruş, $(T \cdot w_i) \bmod W$ değeri en büyük olan *r* kişiye birer kuruş olarak verilir. Eşitlik durumunda kişi kimliğinin sırası kullanılır; dolayısıyla aynı girdi her zaman aynı sonucu üretir. Yöntem yalnızca tamsayı işlemi içermektedir ve şu iki özelliği sağlamaktadır: payların toplamı *T*'ye eşittir ve her pay kendi tam değerinden bir kuruştan az sapar.

Eşit bölüşmede bütün ağırlıklar 1, oransal bölüşmede kullanıcının girdiği oranlardır. Ürün bazında bölüşmede her kalem, onu paylaşan kişiler arasında ayrı ayrı dağıtılarak ara toplamlar bulunur; indirim ve servis ücreti daha sonra bu ara toplamlara orantılı olarak dağıtılır. Tablo 3.2'de bir örnek verilmiştir.

**Tablo 3.2.** Ürün bazında bölüşme örneği (TL)

| | Ayşe | Can | Toplam |
|---|---:|---:|---:|
| Lahmacun (Ayşe) | 120,00 | — | 120,00 |
| Ayran (Ayşe) | 25,00 | — | 25,00 |
| Kebap (Can) | — | 280,00 | 280,00 |
| Salata (ortak) | 45,00 | 45,00 | 90,00 |
| **Ara toplam** | **190,00** | **325,00** | **515,00** |
| İndirim | −19,00 | −32,50 | −51,50 |
| Servis | 11,07 | 18,93 | 30,00 |
| **Ödenecek pay** | **182,07** | **311,43** | **493,50** |

Asıl hesap sunucuda yapılmaktadır. Uygulamada kullanıcı seçim yaptıkça payların anında görünmesi için motorun Dart karşılığı da yazılmıştır. İki gerçekleştirimin aynı sonucu verdiği, 206 ortak test vektörüyle denetlenmektedir. Sunucu, payların toplamı harcama tutarına eşit değilse kaydı reddetmektedir.

## 3.6. Bakiye Hesabı ve Borç Sadeleştirme

Bir kişinin net bakiyesi Denklem (3.3) ile hesaplanmaktadır:

```math
b_i = \text{ödediği harcamalar} - \text{payları} + \text{gönderdiği ödemeler} - \text{aldığı ödemeler} \tag{3.3}
```

Grup içinde bakiyelerin toplamı her zaman sıfırdır. Bakiyesi sıfır olmayan *n* kişi için gereken en az transfer sayısı, bu kişilerin toplamı sıfır olan en fazla *g* ayrık gruba bölünebilmesi durumunda *n* − *g*'dir (Pătcaş ve Bartha, 2019). *g* değeri, kişi alt kümeleri üzerinde dinamik programlamayla bulunmaktadır:

```math
dp[S] = \max_{i \in S} dp[S \setminus \lbrace i \rbrace] + \begin{cases} 1, & \sum_{i \in S} b_i = 0 \\ 0, & \text{diğer} \end{cases} \tag{3.4}
```

$dp$ tablosu üzerinde geriye doğru izlenerek gruplar elde edilmekte, her grup kendi içinde en büyük borçlu ile en büyük alacaklıyı eşleştiren açgözlü yöntemle kapatılmaktadır. Algoritmanın zaman karmaşıklığı $O(2^n \cdot n)$'dir. 15'ten fazla kişinin bakiyesi sıfırdan farklıysa yalnızca açgözlü yöntem kullanılmaktadır; bu yöntem en fazla *n* − 1 transfer üretir, ancak en iyi sonucu garanti etmez.

Örneğin −6, +6, +9, +1 ve −10 bakiyeli beş kişide açgözlü yöntem 4 transfer üretirken kesin yöntem ilk iki kişiyi ayrı bir grup olarak bulmakta ve 3 transfer yeterli olmaktadır.

Sadeleştirme, kişinin kime ödeyeceğini değiştirebilmektedir. Bu nedenle kullanıcıya hem sadeleştirilmiş plan hem de harcamalardan doğan asıl borçlar gösterilmektedir.

## 3.7. Simüle Ödeme Akışı

Ödeme akışı Şekil 3.4'te, ödeme durumları Tablo 3.3'te verilmiştir.

```mermaid
sequenceDiagram
  participant U as Uygulama
  participant S as Sunucu
  participant V as Veri tabanı
  participant B as Simüle banka
  U->>U: Girişim için Idempotency-Key üret
  U->>S: Ödeme başlat (alıcı, tutar, anahtar)
  S->>V: Kilit al, borcu yeniden hesapla, tutarı doğrula
  S->>V: Ödemeyi BEKLEMEDE olarak yaz
  S->>B: initiate()
  B-->>S: Sağlayıcı referansı
  S-->>U: BEKLEMEDE
  U->>B: Simüle banka ekranında onayla ya da reddet
  B->>S: HMAC imzalı sonuç bildirimi
  S->>V: Bildirimi bir kez işle, nihai durumu yaz
  U->>S: Durum sorgusu
  S-->>U: BAŞARILI ya da BAŞARISIZ
```

**Şekil 3.4.** Simüle ödemenin adımları (simüle banka, sunucunun içinde ayrı bir bileşen olarak çalışmaktadır)

**Tablo 3.3.** Ödeme durumları

| Durum | Anlamı | Borç | Yeniden deneme |
|---|---|---|---|
| Beklemede | Banka sonucu henüz gelmedi | Açık | Yeni ödeme açılamaz; aynı anahtar aynı ödemeyi döndürür |
| Başarılı | Banka onayladı | Kapanır | Gerekmez |
| Başarısız | Reddedildi ya da 15 dakika içinde sonuç gelmedi | Açık kalır | Yeni anahtarla yapılabilir |

Mükerrer ödemeye karşı birbirini tamamlayan dört önlem alınmıştır:

1. **İdempotentlik anahtarı:** Uygulama her ödeme girişimi için bir anahtar üretir ve ağ hatasından sonraki denemede aynı anahtarı gönderir. Anahtar, veri tabanında kullanıcıyla birlikte benzersizdir. Aynı anahtar farklı bir istekle gelirse, saklanan istek özeti sayesinde reddedilir.
2. **Danışma kilidi (advisory lock):** Aynı kişinin aynı gruptaki ödeme açma istekleri PostgreSQL kilidiyle sıraya sokulur. Böylece farklı anahtarlarla gelen eşzamanlı istekler de iki bekleyen ödeme oluşturamaz.
3. **Bildirim kimliği:** Sağlayıcı bildirimleri benzersiz kimlikleriyle kaydedilir; aynı bildirim birden çok kez gelse de bir kez işlenir. Nihai duruma ulaşan ödeme bir daha değişmez.
4. **Sunucuda doğrulama:** Alıcı ve tutar, istemciden geldiği hâliyle kabul edilmez; sunucudaki güncel borç planıyla karşılaştırılır.

Bakiyeler yalnızca başarılı ödemelerden hesaplandığı için ödemenin başarılı olarak işaretlenmesi ile borcun kapanması aynı veri tabanı işleminde gerçekleşmektedir. Uygulama, bekleyen ödemenin durumunu 3 saniyede bir ve arka plandan ön plana döndüğünde sorgulamaktadır.

### 3.7.1. Düzenli Harcamalar

Kira ve internet gibi sabit tutarlı giderler için kullanıcı ayın gününü seçmekte, harcama her ay sunucu tarafından eklenmektedir. Seçilen gün bir ayda yoksa o ayın son günü kullanılmaktadır. Sunucu, günü gelen kuralları açılışta ve saatte bir denetlemektedir; kapalı kaldığı aylar açılışta kendi tarihleriyle eklenmektedir.

Mükerrer kayıt burada da iki katmanla önlenmektedir. Harcama eklenirken ilgili kural satırı kilitlenmekte, kilidi alamayan süreç o kuralı atlamaktadır. Ayrıca veri tabanındaki benzersizlik kısıtı, aynı kuralın aynı güne ikinci bir harcama yazmasını reddetmektedir.

## 3.8. Haftalık Harcama Tahmini

Danışmanın önerisiyle, her kullanıcının ortak harcamalardaki payının bir sonraki dönemde ne kadar olacağı denetimli öğrenmeyle, regresyon modelleriyle tahmin edilmiştir. Hedefin gerçek değeri geçmiş veride zaten bulunduğundan ayrıca etiketleme gerekmemektedir. Grubun tahmini, üyelerin tahminlerinin toplamıdır; ayrı bir model kullanılmamaktadır.

Uygulamada henüz gerçek kullanıcı geçmişi bulunmadığından modeller açık bir veri setiyle eğitilmiş ve sınanmıştır: İngiltere'deki bir çevrim içi mağazanın Aralık 2009 – Aralık 2011 arasındaki 1.067.371 satış satırı ve 5.942 müşterisi (Chen, 2012; CC BY 4.0 lisanslı). Her müşterinin haftalık ve aylık net harcaması, uygulamadaki kişinin dönemlik payının yerine kullanılmıştır. Bu müşterilerin önemli bir kısmı düzensiz alım yapan işletmelerdir; dolayısıyla bulgular yöntemin işe yarayıp yaramadığını göstermekte, uygulamadaki doğruluğu göstermemektedir.

Tahmin için kişinin son W döneminin tutarları kullanılmıştır (haftalık tahminde W = 8, aylıkta W = 6). Tutarlar kişinin bu dönemlerdeki ortalamasına (*s*) bölünmüş, model sonraki dönemin *s*'ye oranını tahmin etmiştir. Böylece öznitelikler para birimine ve fiyat düzeyine bağlı kalmamakta, sterlin cinsinden veriyle eğitilen model Türk lirasıyla kullanılabilmektedir. Öznitelikler; son dönemlerin oranları, oranların standart sapması, harcama yapılan dönemlerin oranı ve oranların doğrusal eğimidir. Harcama büyüklüğü, yılın ayı ve fatura sayısı da denenmiştir. Bunlar para birimine ve mağazanın satış dönemlerine bağlı olduğu, birlikte çıkarıldıklarında da sınama hatası azaldığı için modelde kullanılmamıştır.

Linear Regression, Elastic Net (Zou ve Hastie, 2005) ve Random Forest (Breiman, 2001) modelleri scikit-learn kütüphanesiyle (Pedregosa vd., 2011) karşılaştırılmıştır. Elastic Net'in düzenleme katsayıları ve Random Forest'ın ayarları, eğitim kümesinde kişiye göre bölünmüş çapraz doğrulamayla seçilmiştir. Modeller üç basit yöntemle de karşılaştırılmıştır: geçen dönemin aynısı, son *k* dönemin ortalaması ve son W dönemin ortalaması.

Veri hem kişiye hem zamana göre ayrılmıştır. Modeller, rastgele seçilen müşterilerin %80'inin Haziran 2011'den önceki dönemleriyle eğitilmiş; geri kalan %20'nin Haziran–Kasım 2011 dönemleriyle sınanmıştır. Böylece başarı, modelin hiç görmediği kişilerde ve eğitimden sonraki dönemlerde ölçülmüştür. Ana ölçüt göreli hatadır: |tahmin − gerçek| / *s* değerlerinin ortalaması. Bu ölçüt her kişiye eşit ağırlık vermektedir. Yanında ortalama mutlak hata (MAE) verilmiştir. Bir model ile en iyi basit yöntem arasındaki farkın %95 güven aralığı, sınama kişileri yeniden örneklenerek (bootstrap, 1.000 tekrar) hesaplanmıştır.

Uygulamada kullanılan model bilgisayarda bir kez eğitilmekte, sunucuya yalnızca katsayıları konmaktadır. Sunucuda ek bir kütüphane gerekmemekte ve kullanıcı verisi dışarı gönderilmemektedir. Bir kişinin bu haftaki tahmini; değişken harcamasının tahmini ile o hafta günü gelen düzenli giderlerdeki payının toplamıdır. Düzenli giderlerin (Bölüm 3.7.1) tutarı ve günü bilindiğinden bunlar tahmin edilmemekte, geçmişteki tutarları da modele verilmemektedir. Hafta içinde tahmin aşılmışsa şimdiye kadar harcanan tutar gösterilmektedir. Gruptaki ilk harcaması 8 haftadan yeni olan kişiye tahmin verilmemektedir. Herkes yalnızca kendi payının ve grubun toplamının tahminini görmektedir.

**Önümüzdeki ayların tahmini.** Uygulama, gelecek aydan başlayarak 12 ayın tahminini de vermektedir. Burada da Linear Regression, Elastic Net ve Random Forest karşılaştırılmış, Linear Regression seçilmiştir. Model her hedef ay için, o ayın tutarının kişinin son 12 aydaki ortalamasına oranını dört girdiden tahmin etmektedir: son 3 ayın ortalaması, geçen yılın aynı ayı, ayların oynaklığı (standart sapma) ve harcama yapılan ayların oranı. Mevsim farkı böylece mağazanın takviminden değil, kişinin kendi geçen yılından gelmektedir. Düzenli giderler burada da tahmin edilmemekte, bilinen tutarlarıyla eklenmektedir. Geçmişi 12 aydan kısa olan kişiye tahmin verilmemektedir. Geçmişi 24 ayı bulan kişiye, tahmin edilen aylar geçmiş sayılarak ondan sonraki 12 ayın kaba toplamı ve aynı hesabın bir yıl önce yapılması durumunda yıllık toplamda ne kadar yanılacağı da gösterilmektedir.

Modeller aynı veri setinde sınanmıştır. İlk 12 ay geçmiş, sonraki 12 ay hedef alınmış; ilk ayda alışverişi olan 943 müşteri rastgele ikiye bölünmüştür. Birlikte yaşayan kişilerin giderleri düzenli olduğundan modeller, eğitim yarısındaki düzenli müşterilerle (12 ayın en az 10'unda harcaması olan 62 kişi) eğitilmiş ve öteki yarıda sınanmıştır. Seçim, eğitim yarısında kişiye göre bölünmüş çapraz doğrulamayla yapılmıştır. Uygulamaya konan katsayılar iki yarıdaki 118 düzenli kişinin tamamıyla yeniden hesaplanmıştır. Veri 24 ay olduğundan tek bir başlangıç noktası vardır ve ikinci yılın tahmini ölçülememiştir.

## 3.9. Güvenlik ve Kişisel Verilerin Korunması

Güvenlik denetimi OWASP API Security Top 10 (OWASP Foundation, 2023) listesi ölçüt alınarak yapılmış ve her risk için alınan önlem, varsa onu sınayan otomatik testle eşleştirilmiştir. Öne çıkan önlemler şunlardır:

- **Yetkilendirme:** Grup kaynaklarına ait her uç nokta önce grup üyeliğini denetler. Üye olmayan kullanıcıya grubun varlığı da bildirilmez.
- **Kimlik doğrulama:** Şifreler Argon2id ile özetlenir. Hatalı girişte hangi alanın yanlış olduğu belirtilmez. Giriş denemeleri hem IP adresi hem e-posta başına sınırlandırılmıştır.
- **Davet kodları:** 31 karakterlik alfabeden 8 karakter üretilir (31<sup>8</sup> ≈ 8,5 × 10<sup>11</sup> olasılık) ve katılma denemeleri sınırlandırılır. Karekodla açılan davet bağlantısı kullanıcıyı kendiliğinden gruba eklemez, onay ister.
- **Yapılandırma:** Sunucu, üretim ortamında varsayılan gizli anahtarlarla açılmaz. Yanıtlara güvenlik başlıkları eklenir.
- **Cihazda saklama:** Oturum anahtarı Android Keystore / iOS Keychain destekli güvenli depoda tutulur.

Verilerin amaçla bağlantılı, sınırlı ve ölçülü işlenmesi ilkesi (6698 sayılı Kanun, 2016) doğrultusunda kullanıcıdan yalnızca ad, e-posta ve şifre alınmaktadır. Gerçek banka bilgisi istenmemektedir. Fiş fotoğrafı cihazda okunduktan sonra silinmekte, sunucuya yalnızca kullanıcının onayıyla gönderilmekte ve orada saklanmamaktadır.

Yapay zekâ ile okuma, uygulamanın kendi sunucusunda çalışan bir modelle yapılmaktadır; bu yolda fotoğraf üçüncü tarafa ya da yurt dışına aktarılmamaktadır. İsteğe bağlı bulut hizmetinin ücretsiz katmanında ise gönderilen içerik ürün geliştirmede kullanılabilmekte ve insanlar tarafından incelenebilmektedir; hizmet koşullarında kişisel bilgi gönderilmemesi istenmektedir (Google, 2026). Bu nedenle gerçek kullanıcılarla yapılacak testte sunucudaki modelin kullanılması planlanmıştır.

## 3.10. Test ve Değerlendirme Yöntemi

### 3.10.1. Yazılım Testleri

Bölüşme ve borç sadeleştirme modülleri, Hypothesis kütüphanesiyle özellik tabanlı olarak sınanmıştır. Bu yaklaşımda tek tek örnekler yerine her girdide sağlanması gereken kurallar yazılmakta ve kütüphane bu kuralları bozmaya çalışan rastgele girdiler üretmektedir. Kesin borç sadeleştirme algoritmasının sonucu, bütün bölümlemeleri deneyen bağımsız bir kaba kuvvet çözümüyle karşılaştırılmıştır.

Ödeme modülünün eşzamanlılık testlerinde 20 iş parçacığı aynı anda gerçek PostgreSQL veri tabanına istek göndermektedir. Testlerin korumaları gerçekten sınadığını görmek için ilgili korumalar geçici olarak bozulmuş ve testlerin başarısız olduğu doğrulanmıştır. Yapay zekâ ile okuma testleri, gerçek hizmete bağlanmadan sahte yanıtlarla yapılmıştır.

### 3.10.2. Fiş Okuma Doğruluğu

Bir fişin toplamı, etiketteki tutarla kuruşu kuruşuna aynıysa doğru sayılmaktadır. Bir ürün satırı ise ancak şu üç koşul birlikte sağlandığında doğru kabul edilmektedir:

- Ad benzerliği en az 0,80 olmalıdır. Benzerlik, Türkçe karakter ve büyük/küçük harf farkları giderildikten sonra 1 − (Levenshtein uzaklığı / uzun adın karakter sayısı) olarak hesaplanır.
- Adet ya da ağırlık aynı olmalıdır (±0,001).
- Satır tutarı kuruşu kuruşuna aynı olmalıdır.

Açık veri setinde adet, satırların yalnızca yaklaşık %30'unda etiketlenmiştir. Adedi etiketlenmemiş satırda adet karşılaştırılmamakta, satır ad ve tutara göre değerlendirilmektedir. Adet doğruluğu yalnızca adedi etiketli satırlar üzerinden hesaplanmaktadır.

Satır doğruluğu, doğru satır sayısının etiketli satır sayısına oranıdır. Kesinlik, duyarlılık ve F1 değerleri ile okuma süresinin ortancası ve 90. yüzdelik değeri de raporlanmaktadır. Cihazdaki okuma ve yapay zekâ aynı fişlerde aynı ölçütlerle değerlendirilmektedir. Yapay zekânın yönergesi ve kuralları geliştirme kümesinde tamamlanıp dondurulduktan sonra saklı küme tek bir kez okutulmuştur. Süresinde yanıt alınamayan ya da reddedilen fiş ölçümden çıkarılmamakta, yanlış sayılmaktadır.

### 3.10.3. Kullanılabilirlik Testi

En az 8 katılımcının uygulamayı kendi telefonunda kullanarak fiş çekme, ürünleri kişilere atama, borcu görüntüleme ve borcu kapatma görevlerini tamamlaması planlanmıştır. Görev süreleri kaydedilecek, ardından 10 maddelik SUS ölçeği (Brooke, 1996) uygulanacaktır. Her katılımcının puanı Denklem (3.5) ile hesaplanacaktır; *x<sub>m</sub>*, *m* numaralı maddeye verilen 1–5 arası yanıttır:

```math
SUS = 2{,}5 \left[ \sum_{m \in \lbrace 1,3,5,7,9 \rbrace} (x_m - 1) + \sum_{m \in \lbrace 2,4,6,8,10 \rbrace} (5 - x_m) \right] \tag{3.5}
```

[DOLDURULACAK: katılımcı sayısı ve özellikleri, test tarihi, görev senaryoları (EK 3)]

## 3.11. Öneri Formuna Göre Yapılan Değişiklikler

**Tablo 3.4.** Öneri formundan ayrılan noktalar

| Konu | Öneri formu | Gerçekleşen | Gerekçe |
|---|---|---|---|
| Yedek fiş okuma | Sunucuda Tesseract ve OpenCV | Sunucuda çalışan açık modelle, kullanıcı onaylı yapay zekâ okuması | Danışmanın yapay zekâ eklenmesi önerisi; web sürümünde de fiş okunabilmesi; fotoğrafın üçüncü tarafa gitmemesi |
| Anlık bildirim | Firebase Cloud Messaging | [DOLDURULACAK: yapıldı / kapsamdan çıkarıldı] | [DOLDURULACAK] |
| Ek özellikler | Yer almıyor | Harcama özeti, düzenli harcamalar ve karekodla gruba katılma eklendi | Düzenli giderlerin elle tekrar girilmemesi ve gruba katılmanın kolaylaşması |
| Harcama tahmini | Yer almıyor | Her kullanıcının haftalık payı ve önümüzdeki 12 aydaki payı regresyonla tahmin edilmektedir | Danışmanın makine öğrenmesi yöntemlerinden birinin kullanılması önerisi |
| iOS | macOS erişimi olursa test | Yerel iOS derlemesi yapılmadı; iPhone'da web sürümü denendi | iOS derlemesi macOS ve Xcode gerektirmektedir |

---

# 4. ARAŞTIRMA BULGULARI VE TARTIŞMA

## 4.1. Geliştirilen Uygulama

Uygulamada giriş ve kayıt, grup listesi, grup ayrıntısı, harcama ekleme ve düzenleme, fiş taslağını düzeltme, harcama ayrıntısı, harcama özeti, düzenli harcamalar, davet onayı, borç-alacak, ödeme başlatma ve ödeme durumu ekranları bulunmaktadır. Harcama eklenirken geçmiş bir gün seçilebilir; kayıtlı bir harcamayı yalnızca ekleyen kişi ya da grup kurucusu değiştirebilir. Sunucu 27 uç noktadan oluşan bir REST API sunmaktadır (EK 1).

Harcama özetinde bir ayın toplamı, kategorilere dağılımı ve son aylardaki gidişi gösterilmekte; kullanıcı grubun toplamı ile kendi payı arasında geçiş yapabilmektedir. Kategori kullanıcı tarafından seçilmekte, özet saklanmayıp her istekte harcama kayıtlarından hesaplanmaktadır. Özet ekranının başında, kullanıcının bu haftaki payının tahmini, şimdiye kadar harcadığı tutar, son haftalardaki ortalaması ve grubun tahmini toplamı gösterilmektedir. Ekranın sonunda önümüzdeki 12 ayın tahmini ay ay ve toplam olarak yer almaktadır.

[DOLDURULACAK: ekran görüntüleri — Şekil 4.1 grup ve borç ekranı, Şekil 4.2 fiş taslağı ve toplam kontrolü, Şekil 4.3 simüle ödeme ekranı]

## 4.2. Fiş Okuma Sonuçları

### 4.2.1. Sentetik Fişlerle Ön Ölçüm

12 sentetik fişin Android emülatöründe ML Kit ve kural tabanlı ayrıştırıcıyla okunmasından elde edilen sonuçlar Tablo 4.1'dedir.

**Tablo 4.1.** Sentetik fişlerde cihaz üzerinde okuma sonuçları (12 fiş, 58 satır)

| Ölçüt | Sonuç |
|---|---:|
| Fiş toplamı doğruluğu | %100,0 (12/12) |
| Ürün satırı doğruluğu (duyarlılık) | %96,6 (56/58) |
| Kesinlik | %100,0 (56/56) |
| F1 | %98,2 |
| Toplamı kalemleriyle tutarlı fiş oranı | %83,3 (10/12) |
| Okuma süresi, ortanca / 90. yüzdelik | 1.461 ms / 1.977 ms |

Okunamayan iki satırda da neden aynıdır: OCR motoru tutarın son rakamını atlamış (`*89,90` yerine `*89,9`; `*69,00` yerine `*69,0`) ve ayrıştırıcı iki ondalık basamak içermeyen bu değerleri tutar olarak kabul etmemiştir. Ayrıştırıcının hiç yanlış ürün satırı üretmemesi, belirsiz bir değeri tahmin etmek yerine satırı atlamasının sonucudur.

Asıl önemli bulgu, eksik satır içeren iki fişin ikisinin de toplam kontrolünde tutarsız olarak işaretlenmiş olmasıdır. Başka bir deyişle bu küçük örneklemde okuma hatalarının tamamı kullanıcıya bildirilmiştir. Bu iki fiş, yapay zekâ ile okumanın önerileceği durumlara da örnektir.

Bu sonuçlar ihtiyatla yorumlanmalıdır. Sentetik fişler tek bir yazı tipiyle ve bilinen biçimlere göre üretilmiştir; gerçek fişlerdeki kırışıklık, gölge, solma ve biçim çeşitliliğini temsil etmemektedir. Süreler de gerçek telefonda değil, emülatörde ölçülmüştür. Bu nedenle Tablo 4.1, Tablo 1.1'deki 1a ve 1b ölçütlerinin sağlandığı anlamına gelmemektedir.

### 4.2.2. Gerçek Fişlerle Ölçüm

Açık veri setinden seçilen fişler (Bölüm 3.1.3) Android emülatöründe ML Kit ile okunmuş ve ayrıştırıcıyla değerlendirilmiştir. Ayrıştırıcının üç sürümü aynı OCR çıktıları üzerinde karşılaştırılmıştır (Tablo 4.2): ilk sürüm, yan fotoğrafları döndüren sürüm ve geliştirme kümesinden çıkarılan OCR hatası kurallarının eklendiği son sürüm.

**Tablo 4.2.** Gerçek fişlerde ayrıştırıcı sürümlerinin sonuçları (ML Kit, Android emülatörü)

| Ayrıştırıcı | Geliştirme: toplam | Geliştirme: satır | Saklı: toplam | Saklı: satır |
|---|---:|---:|---:|---:|
| İlk sürüm | %44 | %35,0 | %37 | %29,1 |
| + yan fotoğrafların döndürülmesi | %62 | %52,0 | %56 | %35,7 |
| + OCR hatası kuralları (son sürüm) | %80 | %66,7 | **%73** | **%49,1** |

**Tablo 4.3.** Son sürümün saklı kümedeki ayrıntılı sonuçları (100 fiş, 230 satır)

| Ölçüt | Sonuç |
|---|---:|
| Fiş toplamı doğruluğu | %73,0 |
| Ürün satırı doğruluğu (duyarlılık) | %49,1 (113/230) |
| Ad / adet / tutar doğruluğu | %63,9 / %64,4 / %66,5 |
| Kesinlik / F1 | %61,4 / %54,6 |
| Yan çekilmiş fişlerde (22 fiş) toplam / satır | %95 / %42,3 |
| Tek ürünlü fişlerde (63 fiş) toplam / satır | %68 / %39,7 |
| Toplamı kalemleriyle tutarlı fiş oranı | %46,0 |
| Tutarlı bulunan fişlerde toplamın doğru olma oranı | %95,7 (44/46) |
| Okuma süresi, ortanca / 90. yüzdelik | 1.430 ms / 2.262 ms |

Cihazdaki okuma tek başına Tablo 1.1'deki hedeflere ulaşamamıştır: saklı kümede toplam doğruluğu %73 (hedef %90), satır doğruluğu %49,1'dir (hedef %75). Yine de iki iyileştirmenin her biri, kurallar yazılırken hiç bakılmamış saklı kümede de belirgin bir artış sağlamıştır; toplam doğruluğu %37'den %73'e çıkmıştır. Geliştirme ve saklı küme arasındaki fark (satırda %66,7'ye karşı %49,1), kuralların bir kısmının geliştirme kümesindeki fişlere özgü kaldığını göstermektedir. Bu nedenle raporlanan sonuç saklı kümedekidir.

Uygulama açısından en önemli bulgu toplam kontrolüyle ilgilidir. Ayrıştırıcı, kalemlerinin toplamı fiş toplamını tutan fişleri "tutarlı" olarak işaretlemektedir. Saklı kümede tutarlı işaretlenen 46 fişin 44'ünde toplam doğrudur. Tutarsız işaretlenen fişlerde kullanıcı farkı görmekte ve onaylamadan kaydedememektedir (Bölüm 3.4.1). Tutarlı görünüp hatalı olan fişlerin çoğunda tutarlar doğru, ürün adları hatalıdır; bu hatalar düzeltme ekranında görülebilmektedir.

Geliştirme kümesinde kalan hataların başlıca nedenleri şunlardır:

- OCR'ın tutarın bir rakamını atlaması ya da yanlış okuması (`*100,0`, `*72,0)`).
- Ürün adı ile KDV oranının tek parça okunması (`YENEKST28`).
- Ürün adının tutarın altına düşmesi.
- Etiketteki adın fişte yazandan farklı olması (ör. fişte `TAVUK`, etikette `Yemek`). Bu son durum ölçümden kaynaklanan bir hatadır ve tek ürünlü restoran fişlerinde satır doğruluğunu düşürmektedir.

Süreler emülatörde ölçülmüştür; gerçek telefonlardaki süreler farklı olabilir.

**Tablo 4.4.** Gerçek fişlerde okuma yöntemlerinin karşılaştırılması

| Yöntem | Cihaz | Fiş sayısı | Toplam doğruluğu | Satır doğruluğu | F1 | Ortanca süre | 90. yüzdelik |
|---|---|---:|---:|---:|---:|---:|---:|
| ML Kit + ayrıştırıcı | Android emülatörü (API 36) | 100 (saklı) | %73,0 | %49,1 | %54,6 | 1.430 ms | 2.262 ms |
| ML Kit + ayrıştırıcı | [DOLDURULACAK: cihaz 1] | | | | | | |
| ML Kit + ayrıştırıcı | [DOLDURULACAK: cihaz 2] | | | | | | |
| Yapay zekâ (Qwen3-VL 4B) | Sunucu (RTX 4060 Laptop, 8 GB) | 100 (saklı) | **%99,0** | **%81,7** | %85,3 | 6.868 ms | 11.371 ms |
| Birlikte (önce cihaz, gerekirse yapay zekâ) | Emülatör + sunucu | 100 (saklı) | **%97,0** | **%76,1** | %79,2 | 5.254 ms | 11.991 ms |

Birlikte kullanım satırı, uygulamadaki akışın karşılığıdır ve iki ölçümün fiş bazındaki sonuçlarından hesaplanmıştır: cihazın kalemleri toplamı tutuyorsa cihazın, tutmuyorsa yapay zekânın sonucu alınmıştır (`eval/combine_results.py`). 100 fişin 54'ü yapay zekâya gitmektedir. Bu fişlerde süre iki okumanın toplamıdır; fotoğrafın yüklenme ve kullanıcının onay süresi dâhil değildir.

Yapay zekâ, cihazdaki okumanın toplamını bulamadığı ya da yanlış bulduğu 27 fişin 26'sında toplamı doğru okumuş, cihazın doğru okuduğu hiçbir toplamı bozmamıştır. Okunamayan tek fişte model aynı satırı tekrarlamaya başladığı için işlem kesilmiş ve kullanıcıya hata döndürülmüştür. Kalemleri toplamı tutan 91 fişin 91'inde de toplam doğrudur. İyileşme hem tek ürünlü (63 fiş; satırda 25'ten 58 doğruya) hem çok ürünlü fişlerde (37 fiş, 167 satır; 88'den 130 doğruya) görülmektedir.

Bu tür modellerde fişte olmayan bir ürünün uydurulması önemli bir risktir. Modelin yazdığı 211 ürün satırının 207'si etiketteki bir satırla eşleşmiş, 4'ü eşleşmemiştir. Saklı kümenin hataları incelenmediğinden bu 4 satırın uydurma mı, etiket farkı mı olduğu belirlenmemiştir. Fiş içermeyen 5 görüntüyle yapılan küçük denemede model beşini de reddetmiştir.

Yapay zekâ tek başına, birlikte kullanımdan daha doğrudur. Bunun nedeni, cihazda toplamı tutan bazı fişlerde ürün adlarının hatalı kalmasıdır. Buna karşın uygulamada önce cihaz kullanılmaktadır: fişlerin yaklaşık yarısında fotoğraf telefondan hiç çıkmamakta, sonuç 1-2 saniyede alınmakta ve sunucu kapalıyken de fiş okunabilmektedir. Birlikte kullanım iki hedefi de sağlamakta, ancak satır doğruluğu hedefi (%75) küçük bir farkla aşılmaktadır.

Geliştirme ve saklı küme sonuçları birbirine yakındır (yapay zekâda toplam %96 ve %99, satır %89,4 ve %81,7). Kümeler 100'er fişten oluştuğu için birkaç puanlık farklar rastlantısal olabilir. Geliştirme kümesinde kalan hataların başlıca nedenleri, etiketteki adın ya da tutarın fişte yazandan farklı olması, indirimin üründen düşülmüş ya da ayrı satır olarak etiketlenmesi ve soluk akaryakıt fişlerinde litre ya da ürün adının yanlış okunmasıdır.

## 4.3. Bölüşme Motoru Sonuçları

Bölüşme motoru üç ayrı kuralla ve her biri 1.000 rastgele senaryoyla sınanmıştır: genel dağıtım, eşit bölüşme ve indirim ile servis ücreti içeren ürün bazında bölüşme. Senaryolarda en fazla 12 kişi ve 100 milyon TL'ye kadar tutarlar kullanılmıştır. Bütün senaryolarda;

- payların toplamı bölüşülen tutara kuruşu kuruşuna eşit çıkmış,
- genel dağıtımda her pay, tam değerinden bir kuruştan az sapmış,
- eşit bölüşmede en büyük ve en küçük pay arasındaki fark bir kuruşu geçmemiş,
- negatif pay oluşmamıştır.

Sunucudaki Python ve uygulamadaki Dart gerçekleştirimleri 206 ortak test vektörünün tamamında aynı sonucu vermiştir. Bu sonuçlarla Tablo 1.1'deki 2 numaralı ölçüt sağlanmıştır.

## 4.4. Borç Sadeleştirme Sonuçları

Borç sadeleştirme modülü beş özellik testiyle ve toplam 2.800 rastgele senaryoyla sınanmıştır (Tablo 4.5).

**Tablo 4.5.** Borç sadeleştirme modülünün özellik tabanlı testleri

| Sınanan özellik | Senaryo | Sonuç |
|---|---:|---|
| Transferler bütün bakiyeleri sıfırlar, transfer sayısı en fazla *n* − 1'dir | 1.000 | Sağlandı |
| Asıl borçlar ile sadeleştirilmiş plan aynı net bakiyeleri kapatır | 1.000 | Sağlandı |
| Kesin yöntem, kaba kuvvetle bulunan en az transfer sayısına ulaşır (en fazla 7 kişi) | 300 | Sağlandı |
| Kesin yöntem açgözlü yöntemden fazla transfer üretmez | 300 | Sağlandı |
| 15 kişiyi aşan gruplarda yedek yöntem bütün borçları kapatır | 200 | Sağlandı |

Kesin yöntemin çalışma süresi, her grup büyüklüğü için 30 rastgele örnekle ölçülmüştür (Tablo 4.6).

**Tablo 4.6.** Kesin borç sadeleştirme süresi

| Kişi sayısı | Ortanca (ms) | En uzun (ms) |
|---:|---:|---:|
| 5 | 0,04 | 0,25 |
| 8 | 0,25 | 0,67 |
| 10 | 0,82 | 1,28 |
| 12 | 4,79 | 6,11 |
| 15 | 44,0 | 52,8 |

*Geliştirme bilgisayarında, Python 3.13 ile, yalnızca algoritmanın süresi ölçülmüştür.*

Süre kişi sayısıyla üstel olarak artmakla birlikte, seçilen üst sınır olan 15 kişide yaklaşık 50 ms'de kalmaktadır. Bu süre kullanıcının fark edeceği bir gecikme yaratmamaktadır. Dolayısıyla genel hâlde NP-zor olan problem, uygulamanın hedeflediği grup büyüklüğünde kesin olarak çözülebilmektedir.

## 4.5. Ödeme Akışı Sonuçları

Ödeme modülü 13 işlevsel ve 4 eşzamanlılık testiyle sınanmıştır. Eşzamanlılık testlerinin sonuçları Tablo 4.7'de verilmiştir.

**Tablo 4.7.** Ödeme modülünün eşzamanlılık testleri (20 eşzamanlı istek)

| Senaryo | Beklenen | Gözlenen |
|---|---|---|
| Aynı anahtarla 20 ödeme isteği (çift dokunma, ağ hatası sonrası tekrar) | Tek ödeme; bütün istekler aynı ödemeyi görür | Sağlandı |
| Farklı anahtarlarla 20 ödeme isteği (birden çok cihaz) | Tek bekleyen ödeme; 19 istek reddedilir | Sağlandı |
| Aynı banka bildiriminin 20 kez gelmesi | Bildirim bir kez işlenir | Sağlandı |
| Çelişen "başarılı" ve "başarısız" bildirimleri | Tek ve değişmeyen nihai durum | Sağlandı |

Uygulama tarafında; yanıtın kaybolması durumunda yeniden denemenin aynı anahtarı kullandığı, tutar değiştiğinde yeni anahtar üretildiği, kısmi ödeme yapılabildiği ve borçtan fazla tutarın reddedildiği arayüz testleriyle doğrulanmıştır. Hiçbir senaryoda mükerrer ödeme kaydı oluşmamış, böylece Tablo 1.1'deki 3 numaralı ölçüt sağlanmıştır.

İdempotentlik anahtarı tek başına yeterli değildir: kullanıcı aynı borcu iki cihazdan ödemeye çalıştığında anahtarlar farklı olur ve benzersizlik kısıtı devreye girmez. Bu durumda mükerrer ödemeyi engelleyen, danışma kilidi ile bekleyen ödeme denetiminin birlikte kullanılmasıdır.

## 4.6. Harcama Tahmini Sonuçları

Sınama kümesinde haftalık tahminde 661 kişinin 7.393 haftası, aylık tahminde 655 kişinin 2.795 ayı bulunmaktadır. Sonuçlar Tablo 4.8 ve Tablo 4.9'da verilmiştir.

**Tablo 4.8.** Gelecek haftanın tahmini (sınama kümesi; MAE sterlin cinsinden)

| Yöntem | Göreli hata | MAE |
|---|---:|---:|
| Geçen haftanın aynısı | 1,746 | 168,8 |
| Son 4 haftanın ortalaması | 1,675 | 150,4 |
| Son 8 haftanın ortalaması | 1,614 | 141,6 |
| Linear Regression | 1,261 | 112,3 |
| Elastic Net | 1,262 | 112,1 |
| Random Forest | 1,257 | 110,3 |

**Tablo 4.9.** Gelecek ayın tahmini (sınama kümesi; MAE sterlin cinsinden)

| Yöntem | Göreli hata | MAE |
|---|---:|---:|
| Geçen ayın aynısı | 1,686 | 297,2 |
| Son 3 ayın ortalaması | 1,546 | 237,3 |
| Son 6 ayın ortalaması | 1,558 | 233,3 |
| Linear Regression | 1,484 | 229,2 |
| Elastic Net | 1,484 | 229,4 |
| Random Forest | 1,487 | 228,0 |

Haftalık tahminde üç model de en iyi basit yöntemin göreli hatasını yaklaşık %22, ortalama mutlak hatasını yaklaşık %21 azaltmıştır. Elastic Net ile son 8 haftanın ortalaması arasındaki farkın %95 güven aralığı [−0,365; −0,341] olup sıfırı içermemektedir. Aylık tahminde kazanç daha küçüktür (göreli hatada yaklaşık %4, güven aralığı [−0,090; −0,032]). Üç modelin sonuçları birbirine çok yakın olduğundan, uygulamada en az parametreyle açıklanabilen Elastic Net tercih edilmiştir.

Öğrenilen model kabaca şu kuralı uygulamaktadır: bir sonraki haftanın tahmini, son 8 haftanın ortalamasının 0,50 + 0,50 × (harcama yapılan haftaların oranı) katıdır; son haftaların tutarlarının ağırlığı çok küçüktür. Her hafta harcayan kişide tahmin ortalamaya yakın çıkmakta, ara sıra harcayan kişide ortalamanın altına inmektedir. Basit ortalamalar düzensiz harcayan kişilerde bir sonraki dönemi fazla tahmin etmekte; kazancın büyük kısmı bu kişilerden gelmektedir. Son dönemlerinin neredeyse tamamında harcama yapan düzenli kişilerde modeller ile ortalamalar arasındaki fark küçüktür.

Yılın ayı ve harcama büyüklüğü öznitelikleri modele eklendiğinde aylık tahminde modeller son 3 ayın ortalamasından daha kötü sonuç vermiştir (Elastic Net'te göreli hata 1,616). Yılın ayı özniteliği, eğitim verisindeki tek bir yılbaşı döneminin yoğunluğunu ezberlemiştir. Bu karşılaştırma aynı sınama kümesinde yapıldığından, öznitelik seçiminin sonuçları bir miktar iyimser göstermiş olabileceği not edilmelidir.

Göreli hataların 1'in üzerinde olması, hatanın kişinin kendi ortalamasından büyük olduğu anlamına gelmektedir. Bunun nedeni veri setindeki müşterilerin çoğunun düzensiz alım yapmasıdır; ev giderleri daha düzenli olduğundan uygulamada hatanın daha küçük olması beklenmektedir. Eğitim kümesindeki çapraz doğrulama hatalarından hesaplanan %80'lik tahmin aralıkları, sınamada gerçek değerlerin aylıkta %74'ünü, haftalıkta %85'ini kapsamıştır. Aralıklar hedeflenen olasılığı tutturamadığından uygulamada aralık yerine "yaklaşık" ifadesi kullanılmıştır.

**Tablo 4.10.** Sonraki 12 ayın tahmini, göreli hata (düzenli: 12 ayın en az 10'unda harcaması olan 56 kişi; hepsi: 472 kişi)

| Yöntem | Düzenli: aylık | Düzenli: 12 ay toplamı | Hepsi: aylık | Hepsi: 12 ay toplamı |
|---|---:|---:|---:|---:|
| Son ayın aynısı | 0,862 | 0,673 | 1,402 | 1,290 |
| Geçen yılın aynı ayı | 0,686 | 0,357 | 1,161 | 0,659 |
| Son 12 ayın ortalaması | 0,630 | 0,357 | 1,142 | 0,659 |
| Son 6 ayın ortalaması | 0,633 | 0,366 | 0,942 | 0,595 |
| Doğrusal eğilim (tam) | 0,819 | 0,615 | 1,080 | 0,879 |
| Mevsim karışımı (payı 0,5) | 0,622 | 0,357 | 1,122 | 0,659 |
| Linear Regression | 0,540 | 0,278 | 0,662 | 0,504 |
| Elastic Net | 0,540 | 0,278 | 0,662 | 0,503 |
| Random Forest | 0,558 | 0,304 | 0,804 | 0,477 |

Uygulamanın hedeflediği düzenli kişilerde üç regresyon modeli de bütün basit yöntemlerden iyi sonuç vermiştir. Linear Regression, son 12 ayın ortalamasına göre aylık hatayı 0,630'dan 0,540'a, 12 ayın toplamındaki hatayı %35,7'den %27,8'e indirmiştir (aylık farkın %95 güven aralığı [−0,133; −0,052]). Eğitim yarısındaki çapraz doğrulamada aylık hata Linear Regression'da 0,560, Elastic Net'te 0,564, Random Forest'ta 0,573 olmuştur. Aradaki farklar küçüktür; hatası en düşük ve hesabı en kolay açıklanan Linear Regression seçilmiştir.

Eğitim kişilerinin seçimi sonucu belirgin biçimde etkilemiştir. Bütün müşterilerle eğitilen ilk model, zamanla alışverişi bırakanları öğrendiğinden her ay aynı tutarı harcayan bir kişiye bile ilk ay için ortalamasının %57'sini tahmin etmiştir. Düzenli müşterilerle eğitilen modelde bu sorun görülmemektedir. Hedefin kaçıncı ay olduğu bilgisi de denenmiş, hatayı azaltmadığı ve mağazanın sonbahar yoğunluğunu öğrendiği için çıkarılmıştır. Bu denemelerde sınama yarısının sonuçları da görüldüğünden Tablo 4.10'daki değerler bir miktar iyimser olabilir.

Model geçen yılın aynı ayındaki farkın yaklaşık dörtte birini gelecek yıla taşımaktadır. Bu nedenle geçen yazı pahalı geçen bir grupta gelecek yaz da öne çıkmakta, ancak tatil gibi bir defalık giderler aynen tekrarlanmamaktadır. Model fiyat artışını ayrıca hesaba katmamaktadır; fiyatların hızla arttığı dönemlerde düşük tahmin etmesi beklenir.

[DOLDURULACAK: Türkiye'den gönüllü kullanıcıların izinle alınan, anonimleştirilmiş harcama geçmişleriyle aynı karşılaştırma]

## 4.7. Yazılım Testleri ve Güvenlik

**Tablo 4.11.** Otomatik testlerin özeti

| Bileşen | Test sayısı | Durum |
|---|---:|---|
| Sunucu (PostgreSQL 16) | 237 | Tamamı geçti (yerel bilgisayar, 28 Aralık 2026) |
| Fiş ayrıştırıcı | 63 | Tamamı geçti |
| Mobil uygulama | 85 | Tamamı geçti |

Sunucu testlerinde yapay zekâ modelinin yerine sahte yanıtlar kullanılmıştır. Düzenli harcamanın 20 eşzamanlı süreçte yalnızca bir kez eklendiği ve aynı harcamayı aynı anda düzenleyen 20 isteğin kalemlerinin birbirine karışmadığı da PostgreSQL üzerinde doğrulanmıştır.

Güvenlik testlerinde; grup üyesi olmayan kullanıcıların grup, harcama, bakiye ve ödeme kayıtlarına erişemediği, art arda şifre ve davet kodu denemelerinin engellendiği, geçersiz imzalı banka bildirimlerinin reddedildiği ve sunucunun üretim ortamında varsayılan anahtarlarla açılmadığı doğrulanmıştır. Denetim listesinin tamamı proje deposundaki `docs/guvenlik.md` dosyasındadır. Bağımsız bir sızma testi yapılmamıştır.

## 4.8. Kullanılabilirlik Testi Sonuçları

**Tablo 4.12.** Görev süreleri ve SUS puanları

| Katılımcı | Fiş çekiminden borç kapatmaya süre (sn) | Yardımsız tamamladı mı? | SUS puanı |
|---|---:|---|---:|
| K1 | [DOLDURULACAK] | | |
| … | | | |
| **Ortalama** | | | |

[DOLDURULACAK: hedeflerle (< 3 dakika, SUS ≥ 70) karşılaştırma, gözlenen sorunlar ve yapılan düzeltmeler; puanın Bangor vd. (2008) verileriyle yorumlanması]

## 4.9. Sınırlılıklar

- Fiş ayrıştırıcının kuralları önce bilinen fiş biçimlerinden, sonra açık veri setinin 100 fişlik geliştirme kümesinden yola çıkılarak yazılmıştır. Geliştirme ve saklı küme arasındaki fark, kuralların bir kısmının bu fişlere özgü kaldığını göstermektedir.
- Gerçek fiş ölçümünde kullanılan veri setinin fişleri ağırlıkla tek bir bölgeden (Sivas) toplanmış görünmektedir. Etiketlerde adet çoğunlukla, indirim ise her zaman boştur; bazı etiketlerdeki ürün adı fişte yazandan farklıdır (ör. `Yemek`). Ölçüm emülatörde yapılmıştır; telefon kamerasıyla çekilen fotoğraflar farklı sonuç verebilir.
- Yapay zekâ ile okuma, ekran kartlı bir bilgisayarın açık olmasını gerektirir ve model bir seferde tek fiş okur; eşzamanlı kullanımda bekleme süresi ölçülmemiştir. Web sürümünde cihazda OCR bulunmadığından yazının yönü bilinmemekte, yan çekilmiş fişlerde doğruluk düşebilmektedir.
- Fiş veri seti Mart 2025'ten beri herkese açıktır, kullanılan modelin teknik raporu ise Kasım 2025 tarihlidir. Modelin bu fişleri eğitimde görmüş olma olasılığı dışlanamamıştır. Sonuç, daha önce yayımlanmamış fişlerle doğrulanmalıdır.
- Tutarlılık kontrolü, birbirini dengeleyen iki hatayı ya da tutarı doğru, adı yanlış okunan bir ürünü yakalayamaz. Kullanıcı kontrolü bu nedenle zorunludur.
- Harcama tahmini modeli bir mağazanın müşteri verisiyle eğitilmiştir; Türkiye'deki ev ve arkadaş grubu harcamalarında doğruluğu ölçülmemiştir. Model yalnızca ortak harcamalardaki payı görmektedir, kişinin toplam harcamasını tahmin etmemektedir. Önümüzdeki 12 ayın tahmini tek bir başlangıç noktasıyla sınanmış, ondan sonraki yılın doğruluğu ise ölçülememiştir; fiyat artışındaki değişim ve beklenmedik giderler öngörülememektedir.
- Ödeme bir simülasyondur; gerçek bir sağlayıcının gecikme ve hata davranışları sınanmamıştır.
- İstek sınırı sayaçları sunucu belleğinde tutulmaktadır; birden çok sunucu süreciyle çalışıldığında ortak bir sayaç gereklidir.
- Oturum anahtarları sunucudan iptal edilememekte, 7 günlük süreleri dolana kadar geçerli kalmaktadır.
- KVKK kapsamındaki hesap silme ve verileri dışa aktarma işlevleri henüz bulunmamaktadır. [DOLDURULACAK: eklenirse bu maddeyi kaldır]

---

# 5. SONUÇ

Bu çalışmada Türkçe fiş okuma, ürün bazında bölüşme, borç sadeleştirme ve mükerrer ödemeye karşı korunan bir ödeme akışını birleştiren bir mobil uygulama geliştirilmiştir.

Para hesabının doğruluğu ve ödeme tutarlılığıyla ilgili hedeflere ulaşılmıştır. Rastgele üretilen 3.000 bölüşme senaryosunun tamamında payların toplamı bölüşülen tutara eşit çıkmış, 20 eşzamanlı istek içeren senaryolarda mükerrer ödeme oluşmamıştır. Borçları en az transferle kapatma problemi, 15 kişiye kadar olan gruplarda yaklaşık 50 ms içinde kesin olarak çözülmüştür.

Fiş okumada hedeflere, cihazdaki okuma ile sunucudaki yapay zekânın birlikte kullanılmasıyla ulaşılmıştır. Açık bir veri setinden seçilen ve geliştirme sırasında hiç bakılmamış 100 gerçek Türkçe fişte, cihaz üzerindeki okuma fiş toplamlarının %73'ünü (hedef %90), ürün satırlarının %49,1'ini (hedef %75) doğru okumuştur. Yan çekilmiş fotoğrafları döndürmek ve gerçek fişlerde sık görülen OCR hataları için kurallar eklemek, toplam doğruluğunu %37'den %73'e çıkarmıştır. Toplam kontrolü güvenilir bir uyarı işlevi görmüştür: tutarlı bulunan fişlerin %95,7'sinde toplam doğrudur. Aynı fişlerde, sunucuda çalışan 4 milyar parametreli açık bir model toplamların %99'unu ve satırların %81,7'sini doğru okumuştur. Yalnızca telefonun doğrulayamadığı 54 fişin modele gönderildiği birleşik akışta bu oranlar %97 ve %76,1'dir. Bu başarımda belirleyici olan, modelden yalnızca yazılanı aktarmasının istenmesi ve bütün hesabın kurallara bırakılmasıdır. Satırların yaklaşık dörtte biri hâlâ en az bir alanda hatalı olduğundan sonuç kullanıcıya bir taslak olarak sunulmakta, son karar kullanıcıya bırakılmaktadır.

Harcama tahmininde, danışmanın önerdiği regresyon yöntemlerinden üçü açık bir veri setinde basit yöntemlerle karşılaştırılmıştır. Regresyon, haftalık tahminde hatayı yaklaşık %22 azaltmış; aylık tahminde ise son 3 ayın ortalamasından ancak küçük bir farkla iyi sonuç vermiştir. Uygulamada haftalık tahmin için Elastic Net'in katsayıları kullanılmaktadır. Önümüzdeki 12 ay için düzenli müşterilerle eğitilen Linear Regression kullanılmıştır; yıllık toplamdaki hata son 12 ayın ortalamasına göre azalmış, yine de yaklaşık %28 olmuştur.

[DOLDURULACAK: kullanılabilirlik testinin sonucu]

Çalışmanın devamında şunlar önerilmektedir:

- OCR'ın son basamağını düşürdüğü tutarların, miktar ve birim fiyat bilinen satırlarda çarpım yoluyla tamamlanması ve kullanıcıya belirsiz olarak gösterilmesi,
- Yapay zekâ ile okumanın daha önce yayımlanmamış fişlerle ve daha büyük modellerle ölçülmesi, küçük modelin Türkçe fişlerle ince ayarının denenmesi,
- Ödeme arayüzünün TCMB izinli bir ödeme hizmeti sağlayıcısının test ortamına bağlanması,
- Karartılmış Türkçe fiş veri setinin, gerekli izinler alınarak araştırmacılara açılması,
- Harcama tahmininin, kullanıcıların izniyle toplanan Türkçe harcama geçmişleriyle yeniden eğitilmesi ve kategori bazında tahminin denenmesi.

---

# KAYNAKLAR

6493 sayılı Ödeme ve Menkul Kıymet Mutabakat Sistemleri, Ödeme Hizmetleri ve Elektronik Para Kuruluşları Hakkında Kanun, 2013. Resmî Gazete, 27 Haziran 2013, Sayı: 28690.

6698 sayılı Kişisel Verilerin Korunması Kanunu, 2016. Resmî Gazete, 7 Nisan 2016, Sayı: 29677.

7192 sayılı Ödeme ve Menkul Kıymet Mutabakat Sistemleri, Ödeme Hizmetleri ve Elektronik Para Kuruluşları Hakkında Kanun ile Bazı Kanunlarda Değişiklik Yapılmasına Dair Kanun, 2019. Resmî Gazete, 22 Kasım 2019, Sayı: 30956.

Balinski, M.L., Young, H.P., 2001. Fair Representation: Meeting the Ideal of One Man, One Vote, Second Edition. Brookings Institution Press, Washington.

Bai, S., Cai, Y., Chen, R., vd., 2025. Qwen3-VL technical report. arXiv:2511.21631. https://arxiv.org/abs/2511.21631 (Erişim Tarihi: 25.12.2026)

Bangor, A., Kortum, P.T., Miller, J.T., 2008. An empirical evaluation of the System Usability Scale. International Journal of Human-Computer Interaction, 24(6), 574-594.

Breiman, L., 2001. Random forests. Machine Learning, 45(1), 5-32.

Brooke, J., 1996. SUS: A "quick and dirty" usability scale. Usability Evaluation in Industry (Ed. Jordan, P.W., Thomas, B., Weerdmeester, B.A., McClelland, I.L.), Taylor & Francis, London, 189-194.

Chen, D., 2012. Online Retail II [Veri seti]. UCI Machine Learning Repository. https://doi.org/10.24432/C5CG6D

Crokidakis, N., Sigaud, L., 2025. A statistical physics perspective on fairness in shared expenses: The bar bill analogy. arXiv:2507.23542 (Ön baskı).

Fielding, R., Nottingham, M., Reschke, J., 2022. HTTP Semantics. RFC 9110, RFC Editor. https://doi.org/10.17487/RFC9110

Fowler, M., 2002. Patterns of Enterprise Application Architecture. Addison-Wesley, Boston.

Garcia-Molina, H., Salem, K., 1987. Sagas. Proceedings of the 1987 ACM SIGMOD International Conference on Management of Data, 249-259.

Gneezy, U., Haruvy, E., Yafe, H., 2004. The inefficiency of splitting the bill. The Economic Journal, 114(495), 265-280.

Goldberg, D., 1991. What every computer scientist should know about floating-point arithmetic. ACM Computing Surveys, 23(1), 5-48.

Google, 2026. Gemini API Additional Terms of Service. https://ai.google.dev/gemini-api/terms (Erişim Tarihi: 14.12.2026)

Google, t.y. Text recognition v2, ML Kit. https://developers.google.com/ml-kit/vision/text-recognition (Erişim Tarihi: 02.11.2026)

Göksu Öztürk, M., Özkan Şahin, D., Kılıç, E., 2025. Turkish optical character recognition under the lens: A systematic review of language-specific challenges, dataset scarcity, and open-source limitations. IEEE Access, 13, 168977-168997.

Haerder, T., Reuter, A., 1983. Principles of transaction-oriented database recovery. ACM Computing Surveys, 15(4), 287-317.

Helland, P., 2012. Idempotence is not a medical condition: An essential property for reliable systems. Queue, 10(4), 30-46.

Huang, Z., Chen, K., He, J., Bai, X., Karatzas, D., Lu, S., Jawahar, C.V., 2019. ICDAR2019 competition on scanned receipt OCR and information extraction. 2019 International Conference on Document Analysis and Recognition (ICDAR). https://doi.org/10.1109/ICDAR.2019.00244

Jena, J., Dalal, S., 2025. The Idempotency-Key HTTP Header Field. Internet-Draft draft-ietf-httpapi-idempotency-key-header-07, Internet Engineering Task Force.

Kim, G., Hong, T., Yim, M., Nam, J., Park, J., Yim, J., Hwang, W., Yun, S., Han, D., Park, S., 2022. OCR-free document understanding transformer. Computer Vision – ECCV 2022, Springer, 498-517.

OWASP Foundation, 2023. OWASP API Security Top 10 2023. https://owasp.org/API-Security/editions/2023/en/0x00-header/ (Erişim Tarihi: [DOLDURULACAK])

Pătcaş, C., 2012. The debts' clearing problem's relation with complexity classes. Acta Mathematica Academiae Paedagogicae Nyíregyháziensis, 28(2), 217-226.

Pătcaş, C., Bartha, A., 2019. Evolutionary solving of the debts' clearing problem. Acta Universitatis Sapientiae, Informatica, 11(2), 142-158.

Pedregosa, F., Varoquaux, G., Gramfort, A., Michel, V., Thirion, B., Grisel, O., Blondel, M., Prettenhofer, P., Weiss, R., Dubourg, V., Vanderplas, J., Passos, A., Cournapeau, D., Brucher, M., Perrot, M., Duchesnay, E., 2011. Scikit-learn: Machine learning in Python. Journal of Machine Learning Research, 12, 2825-2830.

Perry, M., Ferreira, J., 2018. Moneywork: Practices of use and social interaction around digital and analog money. ACM Transactions on Computer-Human Interaction, 24(6), Makale 41.

SCU-CENG, 2025. Turkish Receipt Dataset [Veri seti]. Sivas Cumhuriyet Üniversitesi Bilgisayar Mühendisliği. https://github.com/SCU-CENG/Receipt-Dataset (Erişim Tarihi: 15.12.2026)

Splitwise, Inc., t.y. Splitwise (Mobil uygulama). https://apps.apple.com/app/id458023433 (Erişim Tarihi: 02.11.2026)

Tandon, R., Charnsethikul, P., Arora, I., Murthy, D., Mirkovic, J., 2022. I know what you did on Venmo: Discovering privacy leaks in mobile social payments. Proceedings on Privacy Enhancing Technologies, 2022(3), 200-221.

TCMB, 2021. FAST Sisteminin açılmasına ilişkin basın duyurusu, 8 Ocak 2021. Türkiye Cumhuriyet Merkez Bankası, Ankara.

TCMB, 2022. Açık bankacılık basın duyurusu, 1 Aralık 2022, Sayı: 2022-48. Türkiye Cumhuriyet Merkez Bankası, Ankara.

tricount, t.y. tricount features. https://www.tricount.com/en/features (Erişim Tarihi: 02.11.2026)

Xu, Y., Li, M., Cui, L., Huang, S., Wei, F., Zhou, M., 2020. LayoutLM: Pre-training of text and layout for document image understanding. Proceedings of the 26th ACM SIGKDD International Conference on Knowledge Discovery & Data Mining, 1192-1200.

Yıldızak, B., Çalışkan, E.E., Aydın, T., 2024. A comparative study of layout based and OCR-free models for Turkish receipt documents. 2024 Innovations in Intelligent Systems and Applications Conference (ASYU). https://doi.org/10.1109/ASYU62119.2024.10757023

Zou, H., Hastie, T., 2005. Regularization and variable selection via the elastic net. Journal of the Royal Statistical Society: Series B (Statistical Methodology), 67(2), 301-320.

---

# EKLER

## EK 1. Sunucunun Uç Noktaları

| Yöntem | Adres | İşlev |
|---|---|---|
| GET | `/health` | Sunucu ve veri tabanı durumu |
| POST | `/auth/register` | Kayıt |
| POST | `/auth/login` | Giriş |
| GET | `/me` | Oturumdaki kullanıcı |
| POST | `/groups` | Grup oluşturma |
| GET | `/groups` | Kullanıcının grupları ve net bakiyeleri |
| GET | `/groups/{id}` | Grup ayrıntısı ve üyeler |
| POST | `/groups/join` | Davet koduyla katılma |
| POST | `/groups/{id}/expenses` | Harcama ekleme |
| GET | `/groups/{id}/expenses` | Harcama listesi |
| GET | `/groups/{id}/expenses/{eid}` | Harcama ayrıntısı, kalemler ve paylar |
| PUT | `/groups/{id}/expenses/{eid}` | Harcama düzenleme (ekleyen kişi ya da grup kurucusu) |
| DELETE | `/groups/{id}/expenses/{eid}` | Harcama silme (ekleyen kişi ya da grup kurucusu) |
| GET | `/groups/{id}/summary` | Aylık ve kategoriye göre harcama özeti |
| GET | `/groups/{id}/forecast` | Bu haftanın tahmini: kendi payım ve grubun toplamı |
| GET | `/groups/{id}/forecast/months` | Önümüzdeki 12 ayın (24 aylık geçmiş varsa sonraki 12 ayın da) tahmini |
| POST | `/groups/{id}/recurring` | Düzenli harcama ekleme |
| GET | `/groups/{id}/recurring` | Düzenli harcama listesi |
| DELETE | `/groups/{id}/recurring/{rid}` | Düzenli harcamayı durdurma (ekleyen kişi ya da grup kurucusu) |
| GET | `/groups/{id}/balances` | Bakiyeler, asıl borçlar ve sadeleştirilmiş plan |
| POST | `/groups/{id}/payments` | Simüle ödeme başlatma (`Idempotency-Key` zorunlu) |
| GET | `/groups/{id}/payments` | Ödeme geçmişi |
| GET | `/groups/{id}/payments/{pid}` | Ödeme durumu |
| POST | `/groups/{id}/payments/{pid}/simulated-bank` | Simüle banka kararı |
| POST | `/payments/callback` | İmzalı banka bildirimi |
| GET | `/receipts/ai` | Yapay zekâ ile okuma açık mı? |
| POST | `/receipts/ai` | Fiş fotoğrafını yapay zekâ ile okuma |

## EK 2. Fiş Etiket Şeması

```json
{
  "id": "r001",
  "store_type": "zincir_market",
  "condition": ["solmus", "kirisik"],
  "items": [
    { "name": "SÜT 1 L", "qty": 2, "unit_price_kurus": 3450, "line_total_kurus": 6900 },
    { "name": "DOMATES", "qty": 0.745, "unit_price_kurus": 4990, "line_total_kurus": 3718 }
  ],
  "discount_kurus": 0,
  "service_kurus": 0,
  "total_kurus": 10618
}
```

## EK 3. Kullanılabilirlik Testi Belgeleri

[DOLDURULACAK: görev senaryoları, onam metni, SUS anketi ve ham yanıtlar]

## EK 4. Rapordaki Sayıların Kaynakları

*Bu ek, rapor hazırlanırken sayıların izlenebilmesi içindir; teslimden önce kaldırılabilir.*

| Bölüm | Sayı | Kaynak |
|---|---|---|
| 3.1.1 | Sürümler | `app/pubspec.lock`, `backend/.venv` (14 Aralık 2026) |
| 3.1.3, 4.2.1 | 12 fiş, 58 satır, Tablo 4.1 | `eval/results/synthetic-emulator.json`; kayıtlı OCR çıktılarından 14 Aralık 2026'da yeniden puanlandı |
| 4.2.1 | Okunamayan iki satır | `eval/ocr/synthetic-emulator/s001.json`, `s004.json` |
| 3.1.3 | 1.068 / 1.044 fiş, ayıklama nedenleri, küme seçimi | `eval/prepare_scu.py`; `eval/results/scu-labels-check.json` (15 Aralık 2026) |
| 4.2.2 | Tablo 4.2, 4.3, 4.4 | `eval/results/mlkit-scu-dev.json`, `mlkit-scu-holdout.json`; ham OCR `eval/ocr/mlkit-scu-*`. Önceki ayrıştırıcı sürümleri aynı OCR çıktılarıyla yeniden puanlandı (15 Aralık 2026) |
| 4.3 | 3 × 1.000 senaryo, 206 vektör | `backend/tests/test_split.py`, `testdata/split_vectors.json` |
| 4.4 | 2.800 senaryo | `backend/tests/test_settle.py` |
| 4.4 | Tablo 4.6 | `simplify()` süresi, her *n* için 30 rastgele örnek, 14 Aralık 2026 |
| 4.5 | 13 + 4 test, 20 istek | `backend/tests/test_payments.py`, `test_payments_concurrency.py` |
| 3.8, 4.6 | Veri seti, Tablo 4.8, 4.9, güven aralıkları, kapsama | `eval/forecast/forecast_eval.py`; `eval/results/forecast-week.json`, `forecast-month.json` (15 Aralık 2026) |
| 3.8, 4.6 | Sonraki 12 ay, Tablo 4.10 | `eval/forecast/longterm_eval.py`; `eval/results/forecast-longterm.json`, `backend/app/forecast/longterm_model.json` (28 Aralık 2026) |
| 4.6 | 1,616 (ay ve büyüklük öznitelikleriyle) | Aynı betiğin öznitelikler çıkarılmadan önceki çalıştırması, 15 Aralık 2026 |
| 4.6 | 0,50 + 0,50 × oran | `backend/app/forecast/weekly_model.json` |
| 4.7 | 86 test | GitHub Actions, `6f5b5ab` sürümü, 7 Aralık 2026 |
| 4.7 | 32, 43 test | Yerel çalıştırma, 14 Aralık 2026 |
| 4.7 | 9, 60, 73 test | Yerel çalıştırma, 15 Aralık 2026 |
