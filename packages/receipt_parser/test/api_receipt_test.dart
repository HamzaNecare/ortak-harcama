import 'package:receipt_parser/receipt_parser.dart';
import 'package:test/test.dart';

void main() {
  Map<String, dynamic> body({int? total = 10618}) => {
        'merchant': 'ÖRNEK MARKET',
        'items': [
          {
            'name': 'SÜT 1 L',
            'qty': 2, // JSON'da tamsayı gelebilir
            'unit_price_kurus': 3450,
            'line_total_kurus': 6900,
            'confidence': 1,
          },
          {
            'name': 'DOMATES',
            'qty': 0.745,
            'unit_price_kurus': 4990,
            'line_total_kurus': 3718,
            'confidence': 0.5,
          },
        ],
        'total_kurus': total,
        'discount_kurus': 0,
        'service_kurus': 0,
        'model': 'gemini-test',
        'elapsed_ms': 900,
      };

  test('yapay zekâ yanıtı taslağa çevrilir ve kaynağı işaretlenir', () {
    final r = ParsedReceipt.fromApi(body());
    expect(r.source, ReceiptSource.ai);
    expect(r.merchant, 'ÖRNEK MARKET');
    expect(r.items.first.qty, 2.0);
    expect(r.items.last.confidence, 0.5);
    expect(r.isConsistent, isTrue);
  });

  test('toplam kontrolü yapay zekâ için de geçerli', () {
    expect(ParsedReceipt.fromApi(body(total: 12000)).mismatchKurus, 1382);
    expect(ParsedReceipt.fromApi(body(total: null)).isConsistent, isFalse);
  });
}
