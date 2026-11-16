import 'package:receipt_parser/receipt_parser.dart';
import 'package:test/test.dart';

void main() {
  group('parseTurkishAmount', () {
    final cases = <String, int?>{
      '12,50': 1250,
      '*12,50': 1250,
      ' * 12,50 ': 1250,
      '1.234,56': 123456,
      '12.345.678,90': 1234567890,
      '12,50 TL': 1250,
      '₺12,50': 1250,
      '-5,00': -500,
      '12.50': 1250,
      '15': 1500,
      '0,01': 1,
      '': null,
      'TOPLAM': null,
      '12,5': null, // tek basamaklı kuruş fişlerde olmaz → belirsiz
      '1.23,45': null, // hatalı binlik ayırıcı
    };
    cases.forEach((input, expected) {
      test('"$input" → $expected', () {
        expect(parseTurkishAmount(input), expected);
      });
    });
  });

  group('formatKurus', () {
    test('basamak grupları', () {
      expect(formatKurus(1), '0,01');
      expect(formatKurus(1250), '12,50');
      expect(formatKurus(123456), '1.234,56');
      expect(formatKurus(-500), '-5,00');
    });

    test('parse ∘ format = özdeşlik', () {
      for (final k in [0, 1, 99, 100, 1250, 123456, 99999999]) {
        expect(parseTurkishAmount(formatKurus(k)), k);
      }
    });
  });

  group('ParsedReceipt tutarlılık kontrolü', () {
    test('kalemler + servis − indirim = toplam', () {
      const r = ParsedReceipt(
        items: [
          ReceiptItem(name: 'AYRAN', lineTotalKurus: 2500),
          ReceiptItem(name: 'LAHMACUN', qty: 2, unitPriceKurus: 6000, lineTotalKurus: 12000),
        ],
        totalKurus: 13950,
        discountKurus: 1000,
        serviceKurus: 450,
      );
      expect(r.itemsSumKurus, 14500);
      expect(r.mismatchKurus, 0);
      expect(r.isConsistent, isTrue);
    });

    test('okuma hatası fark olarak işaretlenir', () {
      const r = ParsedReceipt(
        items: [ReceiptItem(name: 'SU', lineTotalKurus: 1000)],
        totalKurus: 1500,
      );
      expect(r.mismatchKurus, 500);
      expect(r.isConsistent, isFalse);
    });

    test('toplam okunamadıysa fark null', () {
      const r = ParsedReceipt(items: []);
      expect(r.mismatchKurus, isNull);
    });
  });
}
