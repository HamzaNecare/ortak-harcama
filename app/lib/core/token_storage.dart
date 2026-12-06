import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Oturum anahtarını Android Keystore / iOS Keychain'de tutar (OWASP M9).
/// Anahtar asla SharedPreferences'a veya düz dosyaya yazılmaz.
///
/// Web'de güvenli depo tarayıcının Web Crypto API'sine dayanır; bu API yalnızca HTTPS'te
/// (ya da localhost'ta) vardır. Telefondan yerel ağ üzerinden düz HTTP ile açıldığında depo
/// hata verir: o zaman anahtar yalnızca bellekte tutulur, sayfa yenilenince yeniden giriş
/// gerekir. Anahtar yine düz depoya (localStorage vb.) yazılmaz.
class TokenStorage {
  TokenStorage([FlutterSecureStorage? storage])
      : _storage = storage ?? const FlutterSecureStorage();

  final FlutterSecureStorage _storage;
  static const _key = 'access_token';

  bool _secureUnavailable = false;
  String? _memory;

  Future<String?> read() async {
    if (_secureUnavailable) return _memory;
    try {
      return await _storage.read(key: _key);
    } catch (_) {
      _secureUnavailable = true;
      return _memory;
    }
  }

  Future<void> write(String token) async {
    _memory = token;
    if (_secureUnavailable) return;
    try {
      await _storage.write(key: _key, value: token);
    } catch (_) {
      _secureUnavailable = true;
    }
  }

  Future<void> clear() async {
    _memory = null;
    if (_secureUnavailable) return;
    try {
      await _storage.delete(key: _key);
    } catch (_) {
      _secureUnavailable = true;
    }
  }
}

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());
