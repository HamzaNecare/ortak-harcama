import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/config.dart';
import 'scan_invite_screen.dart';

/// Davet kodu alfabesi sunucudakiyle aynı (backend/app/api/groups.py): 0/O ve 1/I/L yok.
final _code = RegExp(r'^[A-HJKMNP-Z2-9]{8}$');
final _link = RegExp(r'^https?://[^\s]+#/join/([A-Za-z0-9]{8})$');

/// Karekoda yazılan metin. Web adresi biliniyorsa katılma bağlantısıdır: telefonun kendi
/// kamerası da açabilir. Bilinmiyorsa kodun kendisidir; yalnızca uygulama içinden okunur.
String inviteQrData(String code, {String? webAppUrl}) =>
    webAppUrl == null ? code : '$webAppUrl#/join/$code';

/// Okunan karekoddan davet kodu çıkarır; davet değilse `null`.
///
/// Bağlantının hangi siteye ait olduğuna bakılmaz ve bağlantı AÇILMAZ: yalnızca içindeki
/// kod alınır ve uygulamanın kendi sunucusuna sorulur.
String? parseInvite(String text) {
  final t = text.trim();
  final code = (_link.firstMatch(t)?.group(1) ?? t).toUpperCase();
  return _code.hasMatch(code) ? code : null;
}

final webAppUrlProvider = Provider<String?>((ref) => AppConfig.webAppUrl);

typedef InviteScanner = Future<String?> Function(BuildContext context);

/// Uygulama içi karekod okuyucu. Web'de yoktur: orada telefonun kendi kamerası bağlantıyı açar.
final inviteScannerProvider = Provider<InviteScanner?>((ref) => kIsWeb
    ? null
    : (context) => Navigator.of(context).push<String>(
          MaterialPageRoute(builder: (_) => const ScanInviteScreen()),
        ));
