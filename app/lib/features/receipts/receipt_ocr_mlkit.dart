import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:receipt_parser/receipt_parser.dart';

import 'receipt_ocr.dart';

/// Android ve iOS'ta ML Kit; masaüstünde (Windows vb.) desteklenmez.
ReceiptOcr? createReceiptOcr() {
  if (kIsWeb) return null;
  return switch (defaultTargetPlatform) {
    TargetPlatform.android || TargetPlatform.iOS => MlKitReceiptOcr(),
    _ => null,
  };
}

class MlKitReceiptOcr implements ReceiptOcr {
  final _recognizer = TextRecognizer(script: TextRecognitionScript.latin);

  @override
  Future<OcrResult> recognize(String imagePath, {bool deleteAfter = true}) async {
    final watch = Stopwatch()..start();
    try {
      final result = await _recognizer.processImage(InputImage.fromFilePath(imagePath));
      watch.stop();
      final lines = <OcrLine>[
        for (final block in result.blocks)
          for (final line in block.lines)
            OcrLine(
              text: line.text,
              left: line.boundingBox.left,
              top: line.boundingBox.top,
              right: line.boundingBox.right,
              bottom: line.boundingBox.bottom,
              angle: _direction(line.cornerPoints),
            ),
      ];
      return OcrResult(lines: lines, elapsedMs: watch.elapsedMilliseconds);
    } finally {
      if (deleteAfter) {
        try {
          await File(imagePath).delete();
        } on FileSystemException {
          // Zaten silinmiş ya da erişilemiyor; işlem sonucu etkilenmez.
        }
      }
    }
  }

  @override
  Future<void> dispose() => _recognizer.close();
}

/// Yazının yönü (derece): ML Kit köşeleri yazıya göre sol üstten saat yönünde verir,
/// ilk iki köşe satırın yönünü gösterir. Yan çekilmiş fişi düzeltmek için.
double? _direction(List<Point<int>> corners) {
  if (corners.length < 2) return null;
  final (a, b) = (corners[0], corners[1]);
  if (a == b) return null;
  return atan2((b.y - a.y).toDouble(), (b.x - a.x).toDouble()) * 180 / pi;
}
