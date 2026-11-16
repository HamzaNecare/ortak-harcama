/// Derleme zamanında verilen ayarlar.
///
/// Emülatör (varsayılan): `flutter run`
/// Gerçek telefon:        `flutter run --dart-define=API_BASE_URL=http://<bilgisayar-ip>:8000`
/// Yayın sunucusu:        `flutter build apk --dart-define=API_BASE_URL=https://...`
class AppConfig {
  /// Android emülatöründe 10.0.2.2, bilgisayarın localhost'una karşılık gelir.
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8000',
  );
}
