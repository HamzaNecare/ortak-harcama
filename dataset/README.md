# Türkçe Fiş Veri Seti

Hedef: Hafta 5 sonuna kadar **≥ 50 fiş**, en az 6 farklı işletme türü
(zincir market, yerel market, kafe, restoran, eczane, akaryakıt…).

## Klasörler
- `raw/` — telefondan gelen ham fotoğraflar. **Git'e girmez** (`.gitignore`).
- `images/` — kişisel bilgileri karartılmış hâller: `r001.jpg`, `r002.jpg`, …
- `labels/` — her görüntü için aynı adla bir JSON: `r001.json`

## Açık veri seti: SCU-CENG Turkish Receipt Dataset
- Kaynak: https://github.com/SCU-CENG/Receipt-Dataset — 1.068 gerçek Türkçe fiş fotoğrafı ve
  etiketleri (firma, tarih, toplam, KDV, ürün adı ve satır tutarı). Lisans: MIT.
- `external/` altına indirilir, **git'e girmez**. İndirme ve bizim biçimimize çevirme:
  [eval/prepare_scu.py](../eval/prepare_scu.py). Denetim sonucu: `eval/results/scu-labels-check.json`.
- `external/scu/dev/` ayrıştırıcıyı iyileştirirken bakılan 100 fiş; `external/scu/holdout/`
  yalnızca son ölçümde kullanılan 100 fiş. İkisi de tek/çok satırlı fiş oranını korur.
- Etiketlerde adet çoğunlukla, indirim her zaman boştur: adet boşsa denetlenmez, satırların
  fiş toplamını aşan kısmı indirim sayılır (`discount_inferred`).

## Karartılacak alanlar
Kart numarasının görünen haneleri, ad-soyad, telefon, adres (bireysel), sadakat kartı no, onay/provizyon kodu.
İşletme adı, ürünler, fiyatlar, KDV ve toplam **karartılmaz**.

## Etiket şeması (`labels/rXXX.json`)
```json
{
  "id": "r001",
  "store_type": "zincir_market",
  "condition": ["solmus", "kirisik", "dusuk_isik"],
  "items": [
    { "name": "SÜT 1 L", "qty": 2, "unit_price_kurus": 3450, "line_total_kurus": 6900 },
    { "name": "DOMATES",  "qty": 0.745, "unit_price_kurus": 4990, "line_total_kurus": 3718 }
  ],
  "discount_kurus": 0,
  "service_kurus": 0,
  "total_kurus": 10618
}
```
`condition` boş dizi olabilir. Tutarlar kuruş cinsinden tamsayıdır.
