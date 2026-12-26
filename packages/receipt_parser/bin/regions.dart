// Kayıtlı ML Kit çıktılarından yazı alanlarını çıkarır (uygulamanın sunucuya gönderdiğinin aynısı).
//
//   cd packages/receipt_parser
//   dart run bin/regions.dart ../../eval/ocr/mlkit-scu-dev > ../../eval/ocr/regions-scu-dev.json
//
// eval/run_ai_eval.py --regions ile kullanılır.
import 'dart:convert';
import 'dart:io';

import 'package:receipt_parser/receipt_parser.dart';

void main(List<String> args) {
  final out = <String, dynamic>{};
  for (final f in Directory(args.single).listSync().whereType<File>()) {
    if (!f.path.endsWith('.json')) continue;
    final ocr = jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
    out[ocr['id'] as String] = textRegion([
      for (final l in ocr['lines'] as List) OcrLine.fromJson(l as Map<String, dynamic>),
    ])?.toJson();
  }
  stdout.write(const JsonEncoder.withIndent(' ').convert(out));
}
