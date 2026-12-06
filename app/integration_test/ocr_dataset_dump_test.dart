// Veri setindeki fiş görüntülerini CİHAZDA ML Kit ile okur ve OCR çıktısını
// bilgisayardaki değerlendirme sunucusuna gönderir. Doğrudan değil,
// eval/run_mlkit_eval.sh üzerinden çalıştırılır.
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:integration_test/integration_test.dart';
import 'package:ortak_harcama/features/receipts/receipt_ocr_mlkit.dart';

const _server = String.fromEnvironment('EVAL_SERVER', defaultValue: 'http://127.0.0.1:8765');

Future<List<int>> _get(HttpClient http, String path) async {
  final res = await (await http.getUrl(Uri.parse('$_server$path'))).close();
  if (res.statusCode != 200) throw HttpException('GET $path → ${res.statusCode}');
  return [for (final chunk in await res.toList()) ...chunk];
}

void main() {
  IntegrationTestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('veri setini ML Kit ile oku ve OCR çıktısını gönder', (tester) async {
    await tester.runAsync(() async {
      final http = HttpClient();
      final ocr = MlKitReceiptOcr();
      final tmp = await Directory.systemTemp.createTemp('fis');
      try {
        final names = (jsonDecode(utf8.decode(await _get(http, '/images'))) as List).cast<String>();
        expect(names, isNotEmpty, reason: 'sunucuda görüntü yok');

        for (final name in names) {
          final id = name.substring(0, name.lastIndexOf('.'));
          final file = File('${tmp.path}/$name');
          await file.writeAsBytes(await _get(http, '/images/$name'));

          final result = await ocr.recognize(file.path); // okuduktan sonra siler
          final body = utf8.encode(jsonEncode({
            'id': id,
            'engine': 'MLKIT',
            'elapsed_ms': result.elapsedMs,
            'lines': [for (final l in result.lines) l.toJson()],
          }));
          final req = await http.postUrl(Uri.parse('$_server/ocr/$id'));
          req.headers.contentType = ContentType.json;
          req.contentLength = body.length; // chunked değil: sunucu Content-Length okur
          req.add(body);
          final res = await req.close();
          await res.drain<void>();
          expect(res.statusCode, 200, reason: '$id gönderilemedi');
          // ignore: avoid_print
          print('$id: ${result.lines.length} satır, ${result.elapsedMs} ms');
        }
      } finally {
        await ocr.dispose();
        http.close();
        await tmp.delete(recursive: true);
      }
    });
  });
}
