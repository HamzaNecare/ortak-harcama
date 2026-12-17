import 'dart:math';

import 'package:receipt_parser/receipt_parser.dart';
import 'package:test/test.dart';

const parser = ReceiptParser();

/// Tipik zincir market fişi (ÖKC biçimi): miktar satırı ürünün ÜSTÜNDE,
/// tartılı ürün, kaleme özel indirim, KDV ve ödeme satırları.
const marketReceipt = '''
ÖRNEK MARKET A.Ş.
ATATÜRK CAD. NO:1 KADIKÖY/İSTANBUL
TARİH: 16.11.2026        SAAT: 18:42
FİŞ NO: 0042
SÜT 1 L                  %1     *34,50
2 AD X 12,50
EKMEK                    %1     *25,00
0,745 KG X 49,90
DOMATES                  %1     *37,18
DETERJAN 3 KG            %20   *189,90
İNDİRİM                        *-20,00
TOPKDV                          *33,10
TOPLAM                         *266,58
KREDİ KARTI                    *266,58
*** MALİ DEĞERİ YOKTUR ***
''';

void main() {
  group('market fişi', () {
    final r = parser.parseText(marketReceipt);

    test('işletme adı', () => expect(r.merchant, 'ÖRNEK MARKET A.Ş.'));

    test('kalemler, miktarlar ve birim fiyatlar', () {
      expect(r.items.map((i) => (i.name, i.qty, i.unitPriceKurus, i.lineTotalKurus)), [
        ('SÜT 1 L', 1.0, 3450, 3450),
        ('EKMEK', 2.0, 1250, 2500),
        ('DOMATES', 0.745, 4990, 3718), // 0,745 × 49,90 = 37,1755 → 37,18
        ('DETERJAN 3 KG', 1.0, 18990, 16990), // indirim bu kaleme düşüldü
      ]);
    });

    test('toplam tutarlı, KDV ve ödeme satırları kalem sayılmadı', () {
      expect(r.totalKurus, 26658);
      expect(r.discountKurus, 0);
      expect(r.isConsistent, isTrue);
      expect(r.warnings, isEmpty);
    });
  });

  test('restoran: satır içi adet ve servis ücreti', () {
    final r = parser.parseText('''
LEZZET LOKANTASI
MASA: 12   GARSON: ALİ
LAHMACUN 2 AD              120,00
AYRAN                       25,00
KEBAP                      280,00
SERVİS %10                  42,50
TOPLAM                     467,50
NAKİT                      500,00
PARA ÜSTÜ                   32,50
''');
    expect(r.merchant, 'LEZZET LOKANTASI');
    expect(r.items.map((i) => (i.name, i.qty, i.lineTotalKurus)), [
      ('LAHMACUN', 2.0, 12000),
      ('AYRAN', 1.0, 2500),
      ('KEBAP', 1.0, 28000),
    ]);
    expect(r.items.first.unitPriceKurus, 6000);
    expect(r.serviceKurus, 4250);
    expect(r.totalKurus, 46750);
    expect(r.isConsistent, isTrue);
  });

  test('fiş geneli indirim (kalemin hemen altında değilse)', () {
    final r = parser.parseText('''
KAFE
FİLTRE KAHVE      60,00
CHEESECAKE        95,00
ARA TOPLAM       155,00
KAMPANYA İNDİRİMİ -15,50
TOPLAM           139,50
''');
    // Kampanya satırı CHEESECAKE'in hemen altında değil (arada ARA TOPLAM var)
    expect(r.items.map((i) => i.lineTotalKurus), [6000, 9500]);
    expect(r.discountKurus, 1550);
    expect(r.isConsistent, isTrue);
  });

  group('OCR hataları', () {
    test('tutarda harf karışıklığı ve boşluk (*34,5O, 12, 50)', () {
      final r = parser.parseText('''
BAKKAL
SÜT     *34,5O
SU      12, 50
T0PLAM  *47,OO
''');
      expect(r.items.map((i) => i.lineTotalKurus), [3450, 1250]);
      expect(r.items.first.confidence, lessThan(1)); // düzeltme yapıldığı belirtilir
      expect(r.totalKurus, 4700);
      expect(r.isConsistent, isTrue);
    });

    test('TOPLAM yazısı ile tutar ayrı satırlarda', () {
      final r = parser.parseText('BAKKAL\nSU   10,00\nTOPLAM\n*10,00\n');
      expect(r.totalKurus, 1000);
    });

    test('okunamayan kalem farkı uyarı olarak bildirilir', () {
      final r = parser.parseText('BAKKAL\nSU   10,00\n#?!   \nTOPLAM  25,00\n');
      expect(r.mismatchKurus, 1500);
      expect(r.isConsistent, isFalse);
      expect(r.warnings.single, contains('15,00 TL eksik'));
    });

    test('toplam yoksa uyarı', () {
      final r = parser.parseText('BAKKAL\nSU   10,00\n');
      expect(r.totalKurus, isNull);
      expect(r.warnings, contains('Fiş toplamı okunamadı'));
    });

    // Aşağıdakiler gerçek Türkçe fişlerin ML Kit çıktılarında görülen hatalardır
    // (SCU-CENG veri setinin geliştirme kümesi).
    test('ürün adına karışan KDV oranı silinir, harf arasındaki 0 O olur', () {
      final r = parser.parseText('''
BAKKAL
0T0PARK S18     *8,00
KAHVE 508       *30,00
ICIM SUT X8     *5,80
KREMA 20        *24,50
SU 1 LT         *4,00
TOPLAM          *72,30
''');
      expect(r.items.map((i) => i.name), ['OTOPARK', 'KAHVE', 'ICIM SUT', 'KREMA 20', 'SU 1 LT']);
    });

    test('KDV ve TOPLAM yazısının okuma hataları', () {
      final r = parser.parseText('BAKKAL\nYEMEK   *140,00\nKDY *10,37\nTOPL AM\n*140,00\n');
      expect(r.items.single.name, 'YEMEK');
      expect(r.totalKurus, 14000);
      for (final t in ['TOPLM', 'TOPAM', 'TOP']) {
        expect(parser.parseText('M\nSU 5,00\nARA TOP 5,00\n$t *5,00\n').totalKurus, 500);
      }
    });

    test('yıldızın ve kuruş ayırıcısının okuma hataları', () {
      final r = parser.parseText('''
AKARYAKIT
22,826 LT X 39,430
MOTORIN %20 #900, 00
KDV *150,00
TOPLAM *900-00
NAK İT *900,00
''');
      expect(r.items.single.name, 'MOTORIN');
      expect(r.items.single.lineTotalKurus, 90000);
      expect(r.items.single.qty, 22.826);
      expect(r.items.single.unitPriceKurus, 3943);
      expect(r.totalKurus, 90000);
    });

    test('tutarı alt satıra düşen ürün ve küçük harfli tartı satırı', () {
      final r = parser.parseText('''
OTOYOL A.S.
FİŞ NO 0313
OTOYOL GEÇİŞ ÜCRETİ
\$18 *37,00
0,350 kg x 56,95
ICIM KASAR      *19,93
TOPKDV
TOPLAM *6,17
*57,93
''');
      expect(r.items.map((i) => (i.name, i.lineTotalKurus)), [
        ('OTOYOL GEÇİŞ ÜCRETİ', 3700),
        ('ICIM KASAR', 1993),
      ]);
      expect(r.items.last.qty, 0.35);
      expect(r.totalKurus, 5793); // TOPLAM'ın yanındaki tutar kaymış KDV'dir
    });

    test('miktar × fiyat tutmazsa güven düşer', () {
      final r = parser.parseText('M\n3 AD X 10,00\nKALEM   25,00\nTOPLAM 25,00\n');
      expect(r.items.single.confidence, 0.6);
    });
  });

  group('konuma göre satır gruplama (ML Kit blokları)', () {
    /// ML Kit, adları ve fiyatları çoğu zaman AYRI bloklar olarak döndürür:
    /// önce soldaki sütunun tüm satırları, sonra sağdakiler; y değerleri de
    /// fotoğraf eğikliği yüzünden birkaç piksel kayar.
    List<OcrLine> simulateMlKit(String receipt, {int seed = 1}) {
      final rng = Random(seed);
      final left = <OcrLine>[];
      final right = <OcrLine>[];
      final rows = receipt.trim().split('\n');
      for (final (i, row) in rows.indexed) {
        final y = 40.0 + i * 32 + rng.nextInt(9) - 4; // ±4 px kayma
        final m = RegExp(r'^(.*?)\s{2,}(\S+)$').firstMatch(row);
        if (m == null) {
          left.add(OcrLine(text: row.trim(), left: 10, top: y, right: 300, bottom: y + 22));
        } else {
          left.add(OcrLine(text: m[1]!, left: 10, top: y, right: 250, bottom: y + 22));
          final dy = rng.nextInt(7) - 3;
          right.add(OcrLine(text: m[2]!, left: 320, top: y + dy, right: 400, bottom: y + dy + 22));
        }
      }
      return [...left, ...right]; // bloklar sırayla
    }

    /// Fotoğraf θ kadar döndürülmüş gibi kutuları kaydırır (sağdaki fiyatlar aşağı iner).
    List<OcrLine> rotate(List<OcrLine> lines, double tan) => [
          for (final l in lines)
            OcrLine(
              text: l.text,
              left: l.left - tan * l.top,
              right: l.right - tan * l.top,
              top: l.top + tan * (l.left + l.right) / 2,
              bottom: l.bottom + tan * (l.left + l.right) / 2,
            ),
        ];

    for (final tan in [-0.06, -0.035, 0.035, 0.06]) {
      test('eğik fotoğraf (eğim $tan) aynı sonucu verir', () {
        final fromText = parser.parseText(marketReceipt);
        final rotated = rotate(simulateMlKit(marketReceipt), tan);
        expect(parser.parseOcr(rotated).toJson(), fromText.toJson());
      });
    }

    /// Fotoğraf 90°'nin katı kadar dönük çekilmiş gibi: kutular döner, yazı yönü kaydedilir.
    /// [quarter] 1: fişin üstü sağda (yazı yukarıdan aşağı), 3: üstü solda, 2: ters.
    List<OcrLine> turn(List<OcrLine> lines, int quarter) => [
          for (final l in lines)
            switch (quarter) {
              1 => OcrLine(
                  text: l.text,
                  left: 2000 - l.bottom,
                  right: 2000 - l.top,
                  top: l.left,
                  bottom: l.right,
                  angle: 88),
              2 => OcrLine(
                  text: l.text,
                  left: 2000 - l.right,
                  right: 2000 - l.left,
                  top: 2000 - l.bottom,
                  bottom: 2000 - l.top,
                  angle: -178),
              _ => OcrLine(
                  text: l.text,
                  left: l.top,
                  right: l.bottom,
                  top: 2000 - l.right,
                  bottom: 2000 - l.left,
                  angle: -91),
            },
        ];

    for (final quarter in [1, 2, 3]) {
      test('yan ya da ters çekilmiş fiş düzeltilir (${quarter * 90}°)', () {
        final fromText = parser.parseText(marketReceipt);
        final turned = turn(simulateMlKit(marketReceipt), quarter);
        expect(parser.parseOcr(turned).toJson(), fromText.toJson());
      });
    }

    test('yazı yönü yoksa ya da dağınıksa kutulara dokunulmaz', () {
      final lines = simulateMlKit(marketReceipt);
      expect(identical(uprightLines(lines), lines), isTrue);
      final mixed = [
        for (final (i, l) in lines.indexed)
          OcrLine(
              text: l.text,
              left: l.left,
              top: l.top,
              right: l.right,
              bottom: l.bottom,
              angle: i.isEven ? 0 : 90),
      ];
      expect(identical(uprightLines(mixed), mixed), isTrue);
      expect(OcrLine.fromJson(lines.first.toJson()).angle, isNull);
      expect(OcrLine.fromJson({...lines.first.toJson(), 'angle': 90}).angle, 90);
    });

    test('eğiklik tahmini', () {
      final rotated = rotate(simulateMlKit(marketReceipt), 0.04);
      expect(estimateSkew(rotated, 22), closeTo(0.04, 0.01));
      expect(estimateSkew(simulateMlKit(marketReceipt), 22), closeTo(0, 0.01));
    });

    test('ayrı bloklar doğru satırlarda birleştirilir', () {
      final rows = groupIntoRows(simulateMlKit('SU      10,00\nEKMEK   15,00\nTOPLAM  25,00'));
      expect(rows, ['SU 10,00', 'EKMEK 15,00', 'TOPLAM 25,00']);
    });

    for (final seed in [1, 2, 3, 4, 5]) {
      test('market fişi blok olarak gelse de aynı sonuç (tohum $seed)', () {
        final fromText = parser.parseText(marketReceipt);
        final fromOcr = parser.parseOcr(simulateMlKit(marketReceipt, seed: seed));
        expect(fromOcr.toJson(), fromText.toJson());
      });
    }
  });

  test('anahtar kelime katlama', () {
    expect(foldKeyword('İndirim'), 'INDIRIM');
    expect(foldKeyword('T0PLAM'), 'TOPLAM');
    expect(foldKeyword('Kredi Kartı'), 'KREDI KARTI');
  });
}
