import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:receipt_parser/receipt_parser.dart';

import 'receipt_ocr_stub.dart' if (dart.library.io) 'receipt_ocr_mlkit.dart' as impl;

class OcrResult {
  const OcrResult({required this.lines, required this.elapsedMs});

  /// OCR'ın bulduğu satırlar ve görüntüdeki konumları (ayrıştırıcı bunları birleştirir).
  final List<OcrLine> lines;

  /// Yalnızca tanıma süresi (öneri formu: okuma süreleri ayrı raporlanacak).
  final int elapsedMs;
}

/// Cihaz üzerinde metin tanıma. Android/iOS'ta Google ML Kit; web'de yok (`null`).
abstract class ReceiptOcr {
  /// Görüntüyü okur. [deleteAfter] true ise (varsayılan) görüntü işlendikten
  /// sonra cihazdan silinir — KVKK: amacın gerektirdiğinden uzun saklanmaz.
  Future<OcrResult> recognize(String imagePath, {bool deleteAfter = true});

  Future<void> dispose();
}

final receiptOcrProvider = Provider<ReceiptOcr?>((ref) {
  final ocr = impl.createReceiptOcr();
  ref.onDispose(() => ocr?.dispose());
  return ocr;
});

/// Fiş fotoğrafı seçer/çeker; vazgeçilirse `null`. Testlerde sahtesiyle değiştirilir.
typedef PickReceiptImage = Future<String?> Function(ImageSource source);

final pickReceiptImageProvider = Provider<PickReceiptImage>((ref) {
  return (source) async {
    final file = await ImagePicker().pickImage(
      source: source,
      // ML Kit için yeterli çözünürlük; büyük fotoğraflar okumayı yavaşlatır
      maxWidth: 2400,
      maxHeight: 2400,
      imageQuality: 92,
      requestFullMetadata: false,
    );
    return file?.path;
  };
});

/// Seçilen fotoğrafın baytları. Web'de yol bir `blob:` adresidir; ikisini de [XFile] okur.
typedef ReadReceiptImage = Future<Uint8List> Function(String path);

final readReceiptImageProvider = Provider<ReadReceiptImage>(
  (ref) => (path) => XFile(path).readAsBytes(),
);
