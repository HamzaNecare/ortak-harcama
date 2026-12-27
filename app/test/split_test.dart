import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:ortak_harcama/features/expenses/split.dart';

Map<String, int> _ints(Object? json) =>
    (json as Map<String, dynamic>).map((k, v) => MapEntry(k, v as int));

void main() {
  test('10 TL üç kişiye 3,34 + 3,33 + 3,33', () {
    final shares = splitEqual(1000, ['a', 'b', 'c']).values.toList()..sort();
    expect(shares, [333, 333, 334]);
  });

  test('hatalı girdiler', () {
    expect(() => allocate(100, {}), throwsA(isA<SplitException>()));
    expect(() => allocate(-1, {'a': 1}), throwsA(isA<SplitException>()));
    expect(() => splitEqual(100, ['a', 'a']), throwsA(isA<SplitException>()));
    expect(
      () => splitItemized([const SplitItem(100, {'a': 1})], discount: 101),
      throwsA(isA<SplitException>()),
    );
  });

  test('Python sunucusuyla aynı sonuç (testdata/split_vectors.json)', () {
    final file = File('../testdata/split_vectors.json');
    final cases = (jsonDecode(file.readAsStringSync()) as Map)['cases'] as List;
    expect(cases.length, greaterThanOrEqualTo(100));

    for (final (i, c as Map<String, dynamic>) in cases.indexed) {
      final Map<String, int> actual = switch (c['type']) {
        'EQUAL' => splitEqual(
            c['amount'] as int,
            (c['people'] as List).cast<String>(),
          ),
        'RATIO' => splitRatio(c['amount'] as int, _ints(c['weights'])),
        'ITEMIZED' => splitItemized(
            [
              for (final it in c['items'] as List)
                SplitItem(it['line_total'] as int, _ints(it['weights'])),
            ],
            discount: c['discount'] as int,
            service: c['service'] as int,
          ),
        _ => throw StateError('bilinmeyen tür'),
      };
      expect(actual, _ints(c['expected']), reason: 'vektör #$i (${c['type']})');
    }
  });

  test('kayıtlı paylardan oranlar geri bulunur', () {
    // Formda seçilebilen oranlar: en sade hâli bulunur ve aynı payları verir
    for (final amount in [99, 1000, 33333, 1500000]) {
      for (var a = 1; a <= 20; a++) {
        for (var b = 1; b <= 20; b++) {
          final shares = splitRatio(amount, {'a': a, 'b': b, 'c': 3});
          final found = ratioFromShares(shares);
          expect(found, isNotNull, reason: '$amount → $a:$b:3');
          expect(splitRatio(amount, found!), shares);
          if (amount == 1500000) {
            final g = a.gcd(b).gcd(3);
            expect(found, {'a': a ~/ g, 'b': b ~/ g, 'c': 3 ~/ g});
          }
        }
      }
    }
    expect(ratioFromShares({'a': 1, 'b': 0}), isNull); // 1 kuruş bölünemez
    expect(ratioFromShares({'a': 99900, 'b': 100}), isNull); // 999:1 formda seçilemez
    expect(ratioFromShares({}), isNull);
  });
}
