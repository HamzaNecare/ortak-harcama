// OCR değerlendirmesi: cihazdan alınan OCR çıktılarını etiketlerle karşılaştırır.
//
//   cd packages/receipt_parser
//   dart run bin/evaluate.dart --ocr ../../eval/ocr/mlkit-emulator \
//       --labels ../../dataset/labels --out ../../eval/results/mlkit-emulator.json
//
// --ocr klasöründeki her rXXX.json: {"id", "engine", "elapsed_ms", "lines": [OcrLine...]}
// (app/integration_test/ocr_dataset_dump_test.dart üretir)
// ya da yapay zekâ için: {"id", "engine", "elapsed_ms", "receipt": {...}}
// (eval/run_ai_eval.py üretir; ayrıştırıcı kullanılmaz, aynı ölçütlerle puanlanır)
import 'dart:convert';
import 'dart:io';

import 'package:receipt_parser/receipt_parser.dart';

void main(List<String> args) {
  String? arg(String name) {
    final i = args.indexOf(name);
    return i >= 0 && i + 1 < args.length ? args[i + 1] : null;
  }

  final ocrDir = arg('--ocr');
  final labelsDir = arg('--labels');
  final out = arg('--out');
  if (ocrDir == null || labelsDir == null) {
    stderr.writeln('Kullanım: dart run bin/evaluate.dart --ocr <klasör> --labels <klasör> '
        '[--out <rapor.json>]');
    exit(64);
  }

  const parser = ReceiptParser();
  final scores = <ReceiptScore>[];
  final missing = <String>[];

  final labelFiles = Directory(labelsDir)
      .listSync()
      .whereType<File>()
      .where((f) => f.path.endsWith('.json'))
      .toList()
    ..sort((a, b) => a.path.compareTo(b.path));

  for (final labelFile in labelFiles) {
    final label = LabeledReceipt.fromJson(
      jsonDecode(labelFile.readAsStringSync()) as Map<String, dynamic>,
    );
    final ocrFile = File('$ocrDir${Platform.pathSeparator}${label.id}.json');
    if (!ocrFile.existsSync()) {
      missing.add(label.id);
      continue;
    }
    final ocr = jsonDecode(ocrFile.readAsStringSync()) as Map<String, dynamic>;
    final ai = ocr['receipt'] as Map<String, dynamic>?;
    final prediction = ai != null
        ? ParsedReceipt.fromApi(ai)
        : parser.parseOcr([
            for (final l in ocr['lines'] as List) OcrLine.fromJson(l as Map<String, dynamic>),
          ]);
    scores.add(scoreReceipt(prediction, label, ocrMs: ocr['elapsed_ms'] as int?));
  }

  final report = EvaluationReport(scores);
  stdout.write(report.toTable());
  if (missing.isNotEmpty) {
    stdout.writeln('OCR çıktısı olmayan etiketler (${missing.length}): ${missing.join(', ')}');
  }
  final worst = [...scores]..sort((a, b) =>
      (a.correctLines / (a.labeledLines == 0 ? 1 : a.labeledLines))
          .compareTo(b.correctLines / (b.labeledLines == 0 ? 1 : b.labeledLines)));
  if (worst.isNotEmpty) {
    stdout.writeln('En zayıf fişler: ${worst.take(5).map((s) => '${s.id} '
        '(${s.correctLines}/${s.labeledLines}${s.totalCorrect ? '' : ', toplam ✗'})').join('; ')}');
  }
  if (out != null) {
    File(out)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(const JsonEncoder.withIndent(' ').convert(report.toJson()));
    stdout.writeln('Rapor: $out');
  }
}
