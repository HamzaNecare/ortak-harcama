import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/auth_controller.dart';
import 'config.dart';
import 'token_storage.dart';

/// Kullanıcıya gösterilebilir, Türkçe mesajlı API hatası.
class ApiException implements Exception {
  ApiException(this.message, {this.statusCode});

  final String message;
  final int? statusCode;

  factory ApiException.fromDio(DioException e) {
    final res = e.response;
    if (res == null) {
      return ApiException('Sunucuya ulaşılamıyor. Bağlantını kontrol et.');
    }
    final data = res.data;
    if (data is Map && data['detail'] is String) {
      return ApiException(data['detail'] as String, statusCode: res.statusCode);
    }
    if (res.statusCode == 422) {
      return ApiException('Girilen bilgiler geçersiz.', statusCode: 422);
    }
    return ApiException(
      'Beklenmeyen bir hata oluştu (${res.statusCode}).',
      statusCode: res.statusCode,
    );
  }

  @override
  String toString() => message;
}

/// Dio hatalarını [ApiException]'a çevirir; depolar tüm istekleri bununla sarar.
Future<T> apiCall<T>(Future<T> Function() request) async {
  try {
    return await request();
  } on DioException catch (e) {
    throw ApiException.fromDio(e);
  }
}

/// Tüm REST çağrıları bu istemciden geçer.
/// - Oturum anahtarını otomatik ekler.
/// - Oturum süresi dolmuşsa (401) anahtarı siler ve kullanıcıyı giriş ekranına döndürür.
final dioProvider = Provider<Dio>((ref) {
  final tokens = ref.watch(tokenStorageProvider);
  final dio = Dio(
    BaseOptions(
      baseUrl: AppConfig.apiBaseUrl,
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 15),
    ),
  );
  dio.interceptors.add(
    InterceptorsWrapper(
      onRequest: (options, handler) async {
        final token = await tokens.read();
        if (token != null) {
          options.headers['Authorization'] = 'Bearer $token';
        }
        handler.next(options);
      },
      onError: (error, handler) async {
        final path = error.requestOptions.path;
        final isAuthCall = path.startsWith('/auth/') || path == '/me';
        if (error.response?.statusCode == 401 && !isAuthCall) {
          await tokens.clear();
          ref.invalidate(authControllerProvider);
        }
        handler.next(error);
      },
    ),
  );
  return dio;
});
