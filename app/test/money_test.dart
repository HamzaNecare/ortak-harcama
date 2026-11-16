import 'package:flutter_test/flutter_test.dart';
import 'package:ortak_harcama/core/money.dart';

void main() {
  test('kullanıcı tutar girişi', () {
    const cases = <String, int?>{
      '125': 12500,
      '125,5': 12550,
      '125,50': 12550,
      '1.250,50': 125050,
      '1.250': 125000, // Türkçe: nokta binlik ayırıcı
      '12.5': 1250, // tek noktalı, 1–2 haneli kesir → ondalık
      '12.50': 1250,
      ' ₺ 40 ': 4000,
      '40 TL': 4000,
      '0,01': 1,
      '': null,
      'abc': null,
      '12,345': null,
      '1,2,3': null,
      '-5': null,
      '100000000,01': null, // üst sınır (100 milyon TL) aşıldı
    };
    cases.forEach((input, expected) {
      expect(parseUserAmount(input), expected, reason: '"$input"');
    });
  });

  test('biçimlendirme', () {
    expect(formatTl(123456), '1.234,56 ₺');
    expect(formatDate(DateTime(2026, 1, 5)), '05.01.2026');
  });
}
