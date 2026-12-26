import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:receipt_parser/receipt_parser.dart' show ParsedReceipt, TextRegion;

import '../../core/api_client.dart';

/// Fotoğrafı kim okur? Onay penceresi kullanıcıya bunu söyler.
enum AiProvider {
  /// Kapalı ya da şu an çalışmıyor.
  none,

  /// Kendi sunucumuzdaki model; fotoğraf üçüncü tarafa gitmez.
  server,

  /// Google Gemini.
  google,
}

/// Sunucudaki yapay zekâ ile fiş okuma (backend/app/api/receipts.py).
class AiReceiptRepository {
  AiReceiptRepository(this._dio);

  final Dio _dio;

  Future<AiProvider> provider() => apiCall(() async {
    final r = await _dio.get<Map<String, dynamic>>('/receipts/ai');
    if (r.data!['enabled'] != true) return AiProvider.none;
    // Bilinmeyen değerde "üçüncü tarafa gitmez" denmez
    return r.data!['provider'] == 'server' ? AiProvider.server : AiProvider.google;
  });

  /// [region]: cihazdaki OCR'ın bulduğu yazı alanı; sunucu yan çekilmiş fişi buna göre düzeltir.
  Future<ParsedReceipt> read(Uint8List image, {TextRegion? region}) => apiCall(() async {
    final r = await _dio.post<Map<String, dynamic>>(
      '/receipts/ai',
      data: image,
      queryParameters: region?.toJson(),
      options: Options(
        // Sunucu biçimi dosyanın içeriğinden anlar
        contentType: 'application/octet-stream',
        // Yavaş mobil bağlantıda yükleme ve modelin yanıtı diğer isteklerden uzun sürer
        sendTimeout: const Duration(seconds: 60),
        receiveTimeout: const Duration(seconds: 100),
      ),
    );
    return ParsedReceipt.fromApi(r.data!);
  });
}

final aiReceiptRepositoryProvider = Provider<AiReceiptRepository>(
  (ref) => AiReceiptRepository(ref.watch(dioProvider)),
);

/// Sunucuda yapay zekâ açık mı? Öğrenilemezse kapalı sayılır; fiş ekleme bundan etkilenmez.
final aiReceiptProvider = FutureProvider<AiProvider>((ref) async {
  try {
    return await ref.watch(aiReceiptRepositoryProvider).provider();
  } on ApiException {
    return AiProvider.none;
  }
});
