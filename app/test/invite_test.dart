import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ortak_harcama/core/config.dart';
import 'package:ortak_harcama/features/groups/invite.dart';
import 'package:qr_flutter/qr_flutter.dart';

import 'fakes.dart';

/// Bağlantıyla açılışı taklit eder: uygulama açıkken adres değişir.
void _openLink(WidgetTester tester, String location) =>
    GoRouter.of(tester.element(find.byType(Scaffold).first)).go(location);

Future<void> _login(WidgetTester tester) async {
  await tester.enterText(find.byType(TextFormField).at(0), 'ayse@ornek.com');
  await tester.enterText(find.byType(TextFormField).at(1), correctPassword);
  await tester.tap(find.text('Giriş yap'));
  await tester.pumpAndSettle();
}

void main() {
  test('web adresi: sayfanın kendisi, derleme ayarı ya da yok', () {
    final page = Uri.parse('https://ornek.trycloudflare.com/#/groups/1');
    expect(AppConfig.resolveWebApp('', page), 'https://ornek.trycloudflare.com/');
    expect(AppConfig.resolveWebApp('', Uri.parse('https://ornek.com/app/?x=1#/')),
        'https://ornek.com/app/');
    expect(AppConfig.resolveWebApp('https://ornek.com', null), 'https://ornek.com/');
    expect(AppConfig.resolveWebApp('', null), isNull);
  });

  test('karekod metni ve geri okunması', () {
    final link = inviteQrData('K7M2QX9P', webAppUrl: 'https://ornek.com/');
    expect(link, 'https://ornek.com/#/join/K7M2QX9P');
    expect(parseInvite(link), 'K7M2QX9P');
    expect(parseInvite(inviteQrData('K7M2QX9P')), 'K7M2QX9P');
    expect(parseInvite(' k7m2qx9p\n'), 'K7M2QX9P');
  });

  test('davet olmayan karekodlar kabul edilmez', () {
    for (final t in [
      '',
      'https://ornek.com/',
      'https://ornek.com/#/groups/K7M2QX9P',
      'https://ornek.com/#/join/K7M2QX9P/silme',
      'https://ornek.com/#/join/K7M2QX9', // eksik
      'K7M2QX90', // alfabede 0 yok
      'javascript:alert(1)#/join/K7M2QX9P',
      'WIFI:S:ev;T:WPA;P:12345678;;',
    ]) {
      expect(parseInvite(t), isNull, reason: t);
    }
  });

  testWidgets('grup ekranında karekod, katılma bağlantısını içerir', (tester) async {
    await tester.pumpWidget(testApp(token: 'tok', webAppUrl: 'https://ornek.com/'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Grup oluştur'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'Ev');
    await tester.tap(find.text('Oluştur'));
    await tester.pumpAndSettle();

    await tester.tap(find.byTooltip('Karekodu göster'));
    await tester.pumpAndSettle();
    expect(find.byType(QrImageView), findsOneWidget);
    expect(find.bySemanticsLabel(RegExp('Davet karekodu, kod ABCD2345')), findsOneWidget);
    expect(find.textContaining('telefonunun kamerasıyla okutsun'), findsOneWidget);
  });

  testWidgets('uygulama içi okuyucu: okunan kodla hemen katılınır', (tester) async {
    await tester.pumpWidget(testApp(token: 'tok', scanner: (_) async => 'K7M2QX9P'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Gruba katıl'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Karekodu okut'));
    await tester.pumpAndSettle();
    expect(find.text('Üyeler (2)'), findsOneWidget);
  });

  testWidgets('okuyucudan vazgeçilince kod elle yazılabilir', (tester) async {
    await tester.pumpWidget(testApp(token: 'tok', scanner: (_) async => null));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Gruba katıl'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Karekodu okut'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'K7M2QX9P');
    await tester.tap(find.text('Katıl'));
    await tester.pumpAndSettle();
    expect(find.text('Üyeler (2)'), findsOneWidget);
  });

  testWidgets('bağlantı, onay istemeden gruba eklemez; onaylayınca katılınır', (tester) async {
    final groups = FakeGroupsRepository();
    await tester.pumpWidget(testApp(token: 'tok', groups: groups));
    await tester.pumpAndSettle();
    _openLink(tester, '/join/K7M2QX9P');
    await tester.pumpAndSettle();
    expect(find.text('K7M2QX9P'), findsOneWidget);
    expect(groups.groups, isEmpty);

    await tester.tap(find.widgetWithText(FilledButton, 'Gruba katıl'));
    await tester.pumpAndSettle();
    expect(find.text('Üyeler (2)'), findsOneWidget);

    await tester.tap(find.byTooltip('Geri')); // geri → grup listesi, davet ekranı değil
    await tester.pumpAndSettle();
    expect(find.text('Gruplarım'), findsOneWidget);
    expect(find.text('Ev'), findsOneWidget);
  });

  testWidgets('giriş yapmamış kişi girişten sonra davete döner, bir kez', (tester) async {
    await tester.pumpWidget(testApp());
    await tester.pumpAndSettle();
    _openLink(tester, '/join/K7M2QX9P');
    await tester.pumpAndSettle();
    expect(find.text('Giriş yap'), findsOneWidget);

    await _login(tester);
    expect(find.text('K7M2QX9P'), findsOneWidget);
    await tester.tap(find.byTooltip('Gruplarıma dön'));
    await tester.pumpAndSettle();

    // Çıkıp yeniden girince eski davet tekrar açılmaz
    await tester.tap(find.byTooltip('Hesap'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Çıkış yap'));
    await tester.pumpAndSettle();
    await _login(tester);
    expect(find.text('Gruplarım'), findsOneWidget);
    expect(find.text('K7M2QX9P'), findsNothing);
  });

  testWidgets('geçersiz bağlantı ve sunucunun tanımadığı kod açıklanır', (tester) async {
    await tester.pumpWidget(testApp(token: 'tok'));
    await tester.pumpAndSettle();
    _openLink(tester, '/join/bozuk');
    await tester.pumpAndSettle();
    expect(find.text('Bu davet bağlantısı geçersiz.'), findsOneWidget);

    _openLink(tester, '/join/ABCD2345');
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(FilledButton, 'Gruba katıl'));
    await tester.pumpAndSettle();
    expect(find.text('Davet kodu geçersiz'), findsOneWidget);
  });
}
