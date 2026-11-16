import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../../core/token_storage.dart';
import 'auth_models.dart';
import 'auth_repository.dart';

/// Oturum durumu: `null` → giriş yapılmamış.
/// Yönlendirici bu sağlayıcıyı dinler; durum değişince doğru ekrana geçilir.
final authControllerProvider =
    AsyncNotifierProvider<AuthController, AppUser?>(AuthController.new);

class AuthController extends AsyncNotifier<AppUser?> {
  @override
  Future<AppUser?> build() async {
    final tokens = ref.read(tokenStorageProvider);
    if (await tokens.read() == null) return null;
    try {
      return await ref.read(authRepositoryProvider).me();
    } on ApiException catch (e) {
      if (e.statusCode == 401) await tokens.clear();
      return null;
    }
  }

  /// Hata durumunda [ApiException] fırlatır; ekran mesajı kendisi gösterir.
  Future<void> login(String email, String password) async {
    final result = await ref.read(authRepositoryProvider).login(email, password);
    await _signIn(result);
  }

  Future<void> register(String name, String email, String password) async {
    final result = await ref.read(authRepositoryProvider).register(name, email, password);
    await _signIn(result);
  }

  Future<void> logout() async {
    await ref.read(tokenStorageProvider).clear();
    state = const AsyncData(null);
  }

  Future<void> _signIn(AuthResult result) async {
    await ref.read(tokenStorageProvider).write(result.token);
    state = AsyncData(result.user);
  }
}
