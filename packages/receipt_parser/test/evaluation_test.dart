import 'package:receipt_parser/receipt_parser.dart';
import 'package:test/test.dart';

LabeledReceipt _label(List<(String, double?, int)> items, int total) => LabeledReceipt(
      id: 'r001',
      items: [for (final (n, q, t) in items) LabeledItem(name: n, qty: q, lineTotalKurus: t)],
      totalKurus: total,
    );

ParsedReceipt _pred(List<(String, double, int)> items, int? total) => ParsedReceipt(
      items: [
        for (final (n, q, t) in items) ReceiptItem(name: n, qty: q, lineTotalKurus: t),
      ],
      totalKurus: total,
    );

void main() {
  group('ad benzerliği', () {
    test('Türkçe karakter ve büyük/küçük harf farkı yok sayılır', () {
      expect(nameSimilarity('SÜT 1 L', 'Sut 1 l'), 1.0);
      expect(nameSimilarity('DETERJAN 3 KG', 'DETERJAN 3 KG'), 1.0);
    });

    test('tek harf hatası eşiği geçer, farklı ürün geçmez', () {
      expect(nameSimilarity('DOMATES', 'D0MATES'), greaterThanOrEqualTo(nameThreshold));
      expect(nameSimilarity('EKMEK', 'SU'), lessThan(0.5));
    });
  });

  test('kusursuz okuma', () {
    final label = _label([('SÜT', 1, 3450), ('EKMEK', 2, 2500)], 5950);
    final s = scoreReceipt(_pred([('SUT', 1, 3450), ('EKMEK', 2, 2500)], 5950), label);
    expect((s.totalCorrect, s.correctLines, s.labeledLines), (true, 2, 2));
  });

  test('sıra farkı önemli değil, yanlış adet satırı bozar', () {
    final label = _label([('SÜT', 1, 3450), ('EKMEK', 2, 2500)], 5950);
    final s = scoreReceipt(_pred([('EKMEK', 1, 2500), ('SÜT', 1, 3450)], 5950), label);
    expect(s.correctLines, 1);
    expect(s.qtyCorrect, 1);
    expect(s.priceCorrect, 2);
  });

  test('eksik ve fazla kalemler', () {
    final label = _label([('SÜT', 1, 3450), ('EKMEK', 1, 2500), ('SU', 1, 1000)], 6950);
    final s = scoreReceipt(
      _pred([('SÜT', 1, 3450), ('KDV', 1, 512), ('SU', 1, 1000)], 4962),
      label,
    );
    expect((s.matchedLines, s.correctLines, s.predictedLines), (2, 2, 3));
    expect(s.totalCorrect, isFalse);
  });

  test('adedi etiketlenmemiş satırda yalnızca ad ve fiyat aranır', () {
    final label = _label([('KAHVE', null, 30000), ('SU', 1, 1000)], 31000);
    final s = scoreReceipt(_pred([('KAHVE', 2, 30000), ('SU', 2, 1000)], 31000), label);
    expect(s.correctLines, 1); // KAHVE doğru, SU'nun adedi yanlış
    expect((s.qtyCorrect, s.toJson()['qty_labeled_lines']), (0, 1));
    expect(EvaluationReport([s]).qtyAccuracy, 0);
    expect(
      LabeledItem.fromJson({'name': 'KAHVE', 'line_total_kurus': 30000}).qty,
      isNull,
    );
  });

  test('aynı tutarlı iki kalem ada göre doğru eşleşir', () {
    final label = _label([('AYRAN', 1, 2500), ('EKMEK', 1, 2500)], 5000);
    final s = scoreReceipt(_pred([('EKMEK', 1, 2500), ('AYRAN', 1, 2500)], 5000), label);
    expect(s.correctLines, 2);
  });

  test('rapor: hedefler ve oranlar', () {
    final good = scoreReceipt(
      _pred([('A', 1, 100), ('B', 1, 200)], 300),
      _label([('A', 1, 100), ('B', 1, 200)], 300),
      ocrMs: 400,
    );
    final bad = scoreReceipt(
      _pred([('A', 1, 100)], 999),
      _label([('A', 1, 100), ('B', 1, 200)], 300),
      ocrMs: 900,
    );
    final r = EvaluationReport([good, bad]);
    expect(r.totalAccuracy, 0.5);
    expect(r.lineAccuracy, 0.75); // 3 / 4
    expect(r.precision, 1.0); // tahmin edilen 3 satırın 3'ü doğru
    expect(r.meetsTargets, isFalse); // toplam doğruluğu %50 < %90
    expect(r.medianOcrMs, 900);
    expect(r.toTable(), contains('Satır doğruluğu   (≥75 %): 75.0 %  ✓'));
  });
}
