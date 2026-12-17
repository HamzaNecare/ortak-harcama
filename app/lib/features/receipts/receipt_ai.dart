import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:receipt_parser/receipt_parser.dart' show ParsedReceipt;

import '../../core/api_client.dart';

/// Sunucudaki yapay zekâ ile fiş okuma (backend/app/api/receipts.py).
class AiReceiptRepository {
  AiReceiptRepository(this._dio);

  final Dio _dio;

  Future<bool> isEnabled() => apiCall(() async {
    final r = await _dio.get<Map<String, dynamic>>('/receipts/ai');
    return r.data!['enabled'] as bool;
  });

  Future<ParsedReceipt> read(Uint8List image) => apiCall(() async {
    final r = await _dio.post<Map<String, dynamic>>(
      '/receipts/ai',
      data: image,
      options: Options(
        // Sunucu biçimi dosyanın içeriğinden anlar
        contentType: 'application/octet-stream',
        // Yavaş mobil bağlantıda yükleme ve modelin yanıtı diğer isteklerden uzun sürer
        sendTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 90),
      ),
    );
    return ParsedReceipt.fromApi(r.data!);
  });
}

final aiReceiptRepositoryProvider = Provider<AiReceiptRepository>(
  (ref) => AiReceiptRepository(ref.watch(dioProvider)),
);

/// Sunucuda yapay zekâ açık mı? Öğrenilemezse kapalı sayılır; fiş ekleme bundan etkilenmez.
final aiReceiptEnabledProvider = FutureProvider<bool>((ref) async {
  try {
    return await ref.watch(aiReceiptRepositoryProvider).isEnabled();
  } on ApiException {
    return false;
  }
});
