import 'package:flutter/foundation.dart';

/// Sunucu adresi.
///
/// Varsayılanlar:
///   Web (Chrome)      → http://localhost:8000
///   Android emülatörü → http://10.0.2.2:8000  (emülatörden bilgisayarın localhost'u)
/// Gerçek telefon veya yayın sunucusu için:
///   `flutter run --dart-define=API_BASE_URL=http://<bilgisayar-ip>:8000`
class AppConfig {
  static const _override = String.fromEnvironment('API_BASE_URL');

  static String get apiBaseUrl {
    if (_override.isNotEmpty) return _override;
    if (kIsWeb) return 'http://localhost:8000';
    if (defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:8000';
    return 'http://localhost:8000'; // iOS simülatörü / masaüstü
  }
}
