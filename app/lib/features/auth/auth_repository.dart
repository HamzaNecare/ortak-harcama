import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import 'auth_models.dart';

class AuthRepository {
  AuthRepository(this._dio);

  final Dio _dio;

  Future<AuthResult> login(String email, String password) => apiCall(() async {
        final r = await _dio.post<Map<String, dynamic>>(
          '/auth/login',
          data: {'email': email, 'password': password},
        );
        return AuthResult.fromJson(r.data!);
      });

  Future<AuthResult> register(String name, String email, String password) =>
      apiCall(() async {
        final r = await _dio.post<Map<String, dynamic>>(
          '/auth/register',
          data: {'name': name, 'email': email, 'password': password},
        );
        return AuthResult.fromJson(r.data!);
      });

  Future<AppUser> me() => apiCall(() async {
        final r = await _dio.get<Map<String, dynamic>>('/me');
        return AppUser.fromJson(r.data!);
      });
}

final authRepositoryProvider = Provider<AuthRepository>(
  (ref) => AuthRepository(ref.watch(dioProvider)),
);
