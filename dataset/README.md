# Türkçe Fiş Veri Seti

Hedef: Hafta 5 sonuna kadar **≥ 50 fiş**, en az 6 farklı işletme türü
(zincir market, yerel market, kafe, restoran, eczane, akaryakıt…).

## Klasörler
- `raw/` — telefondan gelen ham fotoğraflar. **Git'e girmez** (`.gitignore`).
- `images/` — kişisel bilgileri karartılmış hâller: `r001.jpg`, `r002.jpg`, …
- `labels/` — her görüntü için aynı adla bir JSON: `r001.json`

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
