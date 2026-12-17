import 'package:flutter/foundation.dart';

/// Sunucu adresi.
///
/// Varsayılanlar:
///   Web (Chrome)      → http://localhost:8000
///   Android emülatörü → http://10.0.2.2:8000  (emülatörden bilgisayarın localhost'u)
/// Gerçek telefon veya yayın sunucusu için:
///   `flutter run --dart-define=API_BASE_URL=http://<bilgisayar-ip>:8000`
/// Web'i telefondan tünel / yerel ağ ile açmak için (scripts/dev_proxy.py):
///   `flutter build web --dart-define=API_BASE_URL=same-origin` → `<sayfa-kökeni>/api`
class AppConfig {
  static const _override = String.fromEnvironment('API_BASE_URL');

  static const _webApp = String.fromEnvironment('WEB_APP_URL');

  static String get apiBaseUrl => resolve(_override, Uri.base);

  /// Test edilebilsin diye ayrı: [override] derleme ayarı, [page] sayfanın adresi.
  static String resolve(String override, Uri page) {
    if (override == 'same-origin') return '${page.origin}/api';
    if (override.isNotEmpty) return override;
    if (kIsWeb) return 'http://localhost:8000';
    if (defaultTargetPlatform == TargetPlatform.android) return 'http://10.0.2.2:8000';
    return 'http://localhost:8000'; // iOS simülatörü / masaüstü
  }

  /// Davet karekodundaki bağlantının başı: uygulamanın web adresi.
  /// Web'de sayfanın kendi adresidir. Telefon uygulamasında web sürümü yayınlandıysa
  /// `--dart-define=WEB_APP_URL=https://…` ile verilir; verilmezse `null`.
  static String? get webAppUrl => resolveWebApp(_webApp, kIsWeb ? Uri.base : null);

  static String? resolveWebApp(String override, Uri? page) {
    if (override.isNotEmpty) return override.endsWith('/') ? override : '$override/';
    return page == null ? null : '${page.origin}${page.path}';
  }
}
