/// OCR + ayrıştırma doğruluğunun etiketli veri setine göre ölçülmesi.
///
/// Öneri formu, madde 6 — başarı ölçütleri:
///   (1a) fiş TOPLAMI en az %90 doğru
///   (1b) ürün SATIRLARI (ad, adet, fiyat) en az %75 doğru
///
/// Satır eşleştirme: her etiketli kalem için, henüz eşleşmemiş tahminler arasından
/// en iyi aday seçilir (aynı tutar + ad benzerliği). Bir satır "doğru" sayılır ancak
///   - ad benzerliği ≥ [nameThreshold] (Türkçe karakterler ve büyük/küçük harf yok sayılır)
///   - adet aynı (±0,001)
///   - satır tutarı kuruşu kuruşuna aynı
/// ise. Alan bazında doğruluk ayrıca raporlanır (hangi alanın zayıf olduğunu görmek için).
library;

import 'dart:math';

import 'models.dart';
import 'parser.dart' show foldKeyword;

const nameThreshold = 0.8;

class LabeledItem {
  const LabeledItem({required this.name, required this.qty, required this.lineTotalKurus});

  final String name;

  /// Etiketlenmemişse null: satırın adedi denetlenmez (ör. adet yazmayan açık veri setleri).
  final double? qty;
  final int lineTotalKurus;

  factory LabeledItem.fromJson(Map<String, dynamic> j) => LabeledItem(
        name: j['name'] as String,
        qty: (j['qty'] as num?)?.toDouble(),
        lineTotalKurus: j['line_total_kurus'] as int,
      );
}

/// dataset/labels/rXXX.json (şema: dataset/README.md)
class LabeledReceipt {
  const LabeledReceipt({
    required this.id,
    required this.items,
    required this.totalKurus,
    this.storeType,
    this.conditions = const [],
  });

  final String id;
  final List<LabeledItem> items;
  final int totalKurus;
  final String? storeType;
  final List<String> conditions;

  factory LabeledReceipt.fromJson(Map<String, dynamic> j) => LabeledReceipt(
        id: j['id'] as String,
        items: [
          for (final i in j['items'] as List) LabeledItem.fromJson(i as Map<String, dynamic>),
        ],
        totalKurus: j['total_kurus'] as int,
        storeType: j['store_type'] as String?,
        conditions: [for (final c in (j['condition'] as List? ?? const [])) c as String],
      );
}

String _normalizeName(String s) =>
    foldKeyword(s).replaceAll(RegExp(r'[^A-Z0-9]+'), ' ').trim();

int _levenshtein(String a, String b) {
  if (a == b) return 0;
  if (a.isEmpty) return b.length;
  if (b.isEmpty) return a.length;
  var prev = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final cur = List<int>.filled(b.length + 1, 0)..[0] = i;
    for (var j = 1; j <= b.length; j++) {
      final cost = a.codeUnitAt(i - 1) == b.codeUnitAt(j - 1) ? 0 : 1;
      cur[j] = min(min(cur[j - 1] + 1, prev[j] + 1), prev[j - 1] + cost);
    }
    prev = cur;
  }
  return prev[b.length];
}

/// 0–1 arası; 1 = aynı ad (Türkçe karakter/büyük-küçük harf farkı yok sayılır).
double nameSimilarity(String a, String b) {
  final x = _normalizeName(a);
  final y = _normalizeName(b);
  if (x.isEmpty && y.isEmpty) return 1;
  return 1 - _levenshtein(x, y) / max(x.length, y.length);
}

class ReceiptScore {
  ReceiptScore({
    required this.id,
    required this.totalCorrect,
    required this.labeledLines,
    required this.predictedLines,
    required this.matchedLines,
    required this.correctLines,
    required this.nameCorrect,
    required this.qtyCorrect,
    required this.priceCorrect,
    required this.consistent,
    this.qtyLabeled,
    this.ocrMs,
  });

  final String id;
  final bool totalCorrect;
  final int labeledLines;
  final int predictedLines;
  final int matchedLines;
  final int correctLines;
  final int nameCorrect;
  final int qtyCorrect;
  final int priceCorrect;

  /// Adedi etiketli satır sayısı; boşsa hepsi etiketli sayılır.
  final int? qtyLabeled;

  /// Ayrıştırıcının kendi tutarlılık denetimi (kalemler = fiş toplamı) geçti mi?
  final bool consistent;
  final int? ocrMs;

  Map<String, dynamic> toJson() => {
        'id': id,
        'total_correct': totalCorrect,
        'labeled_lines': labeledLines,
        'predicted_lines': predictedLines,
        'matched_lines': matchedLines,
        'correct_lines': correctLines,
        'name_correct': nameCorrect,
        'qty_correct': qtyCorrect,
        'qty_labeled_lines': qtyLabeled ?? labeledLines,
        'price_correct': priceCorrect,
        'consistent': consistent,
        'ocr_ms': ocrMs,
      };
}

ReceiptScore scoreReceipt(ParsedReceipt prediction, LabeledReceipt label, {int? ocrMs}) {
  final unmatched = [...prediction.items];
  var matched = 0, correct = 0, nameOk = 0, qtyOk = 0, priceOk = 0;

  for (final want in label.items) {
    ReceiptItem? best;
    var bestScore = -1.0;
    for (final got in unmatched) {
      final sim = nameSimilarity(want.name, got.name);
      final samePrice = got.lineTotalKurus == want.lineTotalKurus;
      if (!samePrice && sim < 0.5) continue; // ilgisiz aday
      final score = (samePrice ? 2 : 0) + sim;
      if (score > bestScore) {
        bestScore = score;
        best = got;
      }
    }
    if (best == null) continue;
    unmatched.remove(best);
    matched++;

    final nameMatch = nameSimilarity(want.name, best.name) >= nameThreshold;
    final wantQty = want.qty;
    final qtyMatch = wantQty == null || (wantQty - best.qty).abs() < 0.001;
    final priceMatch = want.lineTotalKurus == best.lineTotalKurus;
    if (nameMatch) nameOk++;
    if (wantQty != null && qtyMatch) qtyOk++;
    if (priceMatch) priceOk++;
    if (nameMatch && qtyMatch && priceMatch) correct++;
  }

  return ReceiptScore(
    id: label.id,
    totalCorrect: prediction.totalKurus == label.totalKurus,
    labeledLines: label.items.length,
    predictedLines: prediction.items.length,
    matchedLines: matched,
    correctLines: correct,
    nameCorrect: nameOk,
    qtyCorrect: qtyOk,
    qtyLabeled: label.items.where((i) => i.qty != null).length,
    priceCorrect: priceOk,
    consistent: prediction.isConsistent,
    ocrMs: ocrMs,
  );
}

/// Tüm veri setinin özeti.
class EvaluationReport {
  EvaluationReport(this.scores);

  final List<ReceiptScore> scores;

  int _sum(int Function(ReceiptScore) f) => scores.fold(0, (s, r) => s + f(r));
  double _ratio(int a, int b) => b == 0 ? 0 : a / b;

  int get receipts => scores.length;

  /// (1a) Toplamı doğru okunan fiş oranı — hedef ≥ 0,90
  double get totalAccuracy => _ratio(scores.where((s) => s.totalCorrect).length, receipts);

  /// (1b) Ad, adet ve fiyatı birlikte doğru olan satır oranı — hedef ≥ 0,75.
  /// Adedi etiketlenmemiş satırda yalnızca ad ve fiyat aranır.
  double get lineAccuracy => _ratio(_sum((s) => s.correctLines), _sum((s) => s.labeledLines));

  double get nameAccuracy => _ratio(_sum((s) => s.nameCorrect), _sum((s) => s.labeledLines));
  double get qtyAccuracy =>
      _ratio(_sum((s) => s.qtyCorrect), _sum((s) => s.qtyLabeled ?? s.labeledLines));
  double get priceAccuracy => _ratio(_sum((s) => s.priceCorrect), _sum((s) => s.labeledLines));

  /// Satır düzeyinde kesinlik / duyarlılık / F1 (tam doğru satırlar üzerinden)
  double get precision => _ratio(_sum((s) => s.correctLines), _sum((s) => s.predictedLines));
  double get recall => lineAccuracy;
  double get f1 => precision + recall == 0 ? 0 : 2 * precision * recall / (precision + recall);

  /// Ayrıştırıcının "kalemler = toplam" denetiminin geçtiği fiş oranı
  double get consistentRate => _ratio(scores.where((s) => s.consistent).length, receipts);

  List<int> get _times => [for (final s in scores) if (s.ocrMs != null) s.ocrMs!]..sort();
  int? get medianOcrMs => _times.isEmpty ? null : _times[_times.length ~/ 2];
  int? get p90OcrMs =>
      _times.isEmpty ? null : _times[min(_times.length - 1, (_times.length * 0.9).floor())];

  bool get meetsTargets => totalAccuracy >= 0.90 && lineAccuracy >= 0.75;

  Map<String, dynamic> toJson() => {
        'receipts': receipts,
        'total_accuracy': totalAccuracy,
        'line_accuracy': lineAccuracy,
        'name_accuracy': nameAccuracy,
        'qty_accuracy': qtyAccuracy,
        'price_accuracy': priceAccuracy,
        'precision': precision,
        'recall': recall,
        'f1': f1,
        'consistent_rate': consistentRate,
        'median_ocr_ms': medianOcrMs,
        'p90_ocr_ms': p90OcrMs,
        'meets_targets': meetsTargets,
        'per_receipt': [for (final s in scores) s.toJson()],
      };

  String toTable() {
    String pct(double v) => '${(v * 100).toStringAsFixed(1)} %';
    final b = StringBuffer()
      ..writeln('Fiş sayısı               : $receipts')
      ..writeln('Toplam doğruluğu  (≥90 %): ${pct(totalAccuracy)}'
          '${totalAccuracy >= 0.9 ? '  ✓' : '  ✗'}')
      ..writeln('Satır doğruluğu   (≥75 %): ${pct(lineAccuracy)}'
          '${lineAccuracy >= 0.75 ? '  ✓' : '  ✗'}')
      ..writeln('  ad / adet / fiyat      : ${pct(nameAccuracy)} / ${pct(qtyAccuracy)} / '
          '${pct(priceAccuracy)}')
      ..writeln('Kesinlik / Duyarlılık/F1 : ${pct(precision)} / ${pct(recall)} / ${pct(f1)}')
      ..writeln('Tutarlı fiş oranı        : ${pct(consistentRate)}');
    if (medianOcrMs != null) {
      b.writeln('OCR süresi ortanca / p90 : $medianOcrMs ms / $p90OcrMs ms');
    }
    return b.toString();
  }
}
