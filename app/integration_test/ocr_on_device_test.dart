// Gerçek cihazda/emülatörde ML Kit ile uçtan uca fiş okuma.
//
//   cd app && flutter test integration_test/ocr_on_device_test.dart -d <cihaz>
//
// Fiş görüntüsü test içinde çizilir (varlık dosyası gerekmez). Bu, OCR + ayrıştırıcı
// zincirinin cihazda çalıştığını gösterir; gerçek fiş fotoğraflarıyla doğruluk
// ölçümü veri setiyle ayrıca yapılır (eval/).
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/painting.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ortak_harcama/features/receipts/receipt_ocr_mlkit.dart';
import 'package:receipt_parser/receipt_parser.dart';

const _receipt = '''
ORNEK MARKET A.S.
TARIH: 16.11.2026   SAAT: 18:42
SUT 1 L          %1     *34,50
2 AD X 12,50
EKMEK            %1     *25,00
0,745 KG X 49,90
DOMATES          %1     *37,18
DETERJAN 3 KG    %20   *189,90
INDIRIM                *-20,00
TOPKDV                  *33,10
TOPLAM                 *266,58
KREDI KARTI            *266,58
''';

/// Metni beyaz zemin üzerine siyah, eş aralıklı yazıyla PNG olarak çizer.
Future<String> _renderReceipt(String text) async {
  final lines = text.trim().split('\n');
  const width = 1100;
  final height = 80 + lines.length * 56;
  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder)
    ..drawRect(
      Rect.fromLTWH(0, 0, width.toDouble(), height.toDouble()),
      Paint()..color = const Color(0xFFFFFFFF),
    );
  final painter = TextPainter(
    text: TextSpan(
      text: text.trim(),
      style: const TextStyle(
        color: Color(0xFF000000),
        fontSize: 36,
        fontFamily: 'monospace',
        height: 1.5,
      ),
    ),
    textDirection: TextDirection.ltr,
  )..layout(maxWidth: width - 80);
  painter.paint(canvas, const Offset(40, 40));

  final image = await recorder.endRecording().toImage(width, height);
  final png = await image.toByteData(format: ui.ImageByteFormat.png);
  final file = File('${Directory.systemTemp.path}/fis_${DateTime.now().microsecondsSinceEpoch}.png');
  await file.writeAsBytes(png!.buffer.asUint8List());
  return file.path;
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('ML Kit fişi okur, ayrıştırıcı kalemleri ve toplamı çıkarır', (tester) async {
    final path = await tester.runAsync(() => _renderReceipt(_receipt));
    final ocr = MlKitReceiptOcr();
    addTearDown(ocr.dispose);

    final result = (await tester.runAsync(() => ocr.recognize(path!)))!;
    final receipt = const ReceiptParser().parseOcr(result.lines);

    // ignore: avoid_print
    print('OCR ${result.elapsedMs} ms, ${result.lines.length} satır\n'
        '${groupIntoRows(result.lines).join('\n')}\n'
        'Sonuç: ${receipt.toJson()}');

    expect(File(path!).existsSync(), isFalse, reason: 'görüntü okunduktan sonra silinmeli');
    expect(receipt.totalKurus, 26658);
    expect(receipt.items.map((i) => i.lineTotalKurus), [3450, 2500, 3718, 16990]);
    expect(receipt.isConsistent, isTrue);
  });
}
