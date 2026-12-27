import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ortak_harcama/features/groups/group_models.dart';

import 'fakes.dart';

Future<void> _login(WidgetTester tester, {String password = correctPassword}) async {
  await tester.enterText(find.byType(TextFormField).at(0), 'ayse@ornek.com');
  await tester.enterText(find.byType(TextFormField).at(1), password);
  await tester.tap(find.text('Giriş yap'));
  await tester.pumpAndSettle();
}

void main() {
  group('Giriş', () {
    testWidgets('oturum yoksa giriş ekranı açılır, form doğrulama yapar', (tester) async {
      await tester.pumpWidget(testApp());
      await tester.pumpAndSettle();

      await tester.tap(find.text('Giriş yap'));
      await tester.pump();
      expect(find.text('Geçerli bir e-posta girin'), findsOneWidget);
      expect(find.text('Şifreni gir'), findsOneWidget);
    });

    testWidgets('yanlış şifrede sunucunun mesajı gösterilir', (tester) async {
      await tester.pumpWidget(testApp());
      await tester.pumpAndSettle();
      await _login(tester, password: 'yanlis-sifre');

      expect(find.text('E-posta veya şifre hatalı'), findsOneWidget);
      expect(find.text('Gruplarım'), findsNothing);
    });

    testWidgets('doğru şifreyle girilir ve anahtar saklanır', (tester) async {
      final storage = MemoryTokenStorage();
      await tester.pumpWidget(testApp(storage: storage));
      await tester.pumpAndSettle();
      await _login(tester);

      expect(find.text('Gruplarım'), findsOneWidget);
      expect(find.text('Henüz bir grubun yok'), findsOneWidget);
      expect(storage.token, 'tok');
    });

    testWidgets('kayıt ekranında şifreler eşleşmeli', (tester) async {
      await tester.pumpWidget(testApp());
      await tester.pumpAndSettle();
      await tester.tap(find.text('Hesabın yok mu? Kayıt ol'));
      await tester.pumpAndSettle();

      final fields = find.byType(TextFormField);
      await tester.enterText(fields.at(0), 'Ayşe');
      await tester.enterText(fields.at(1), 'ayse@ornek.com');
      await tester.enterText(fields.at(2), '12345678');
      await tester.enterText(fields.at(3), '87654321');
      await tester.tap(find.text('Kayıt ol'));
      await tester.pump();
      expect(find.text('Şifreler eşleşmiyor'), findsOneWidget);

      await tester.enterText(fields.at(3), '12345678');
      await tester.tap(find.text('Kayıt ol'));
      await tester.pumpAndSettle();
      expect(find.text('Gruplarım'), findsOneWidget);
    });
  });

  group('Gruplar', () {
    testWidgets('kayıtlı anahtar varsa doğrudan gruplar açılır; çıkış yapılabilir',
        (tester) async {
      final storage = MemoryTokenStorage('tok');
      await tester.pumpWidget(testApp(storage: storage));
      await tester.pumpAndSettle();
      expect(find.text('Gruplarım'), findsOneWidget);

      await tester.tap(find.byTooltip('Hesap'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Çıkış yap'));
      await tester.pumpAndSettle();

      expect(find.text('Giriş yap'), findsOneWidget);
      expect(storage.token, isNull);
    });

    testWidgets('grup oluşturunca detay ekranında davet kodu görünür', (tester) async {
      await tester.pumpWidget(testApp(token: 'tok'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Grup oluştur'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Kapadokya Gezisi');
      await tester.tap(find.text('Oluştur'));
      await tester.pumpAndSettle();

      expect(find.text('Kapadokya Gezisi'), findsOneWidget); // AppBar başlığı
      expect(find.text('ABCD2345'), findsOneWidget);
      expect(find.text('Üyeler (1)'), findsOneWidget);
      expect(find.text('Kurucu'), findsOneWidget);

      // Geri dönünce liste güncellenmiş olmalı
      await tester.tap(find.byTooltip('Geri'));
      await tester.pumpAndSettle();
      expect(find.text('Kapadokya Gezisi'), findsOneWidget);
      expect(find.text('1 üye'), findsOneWidget);
    });

    testWidgets('geçersiz davet kodu diyalogda hata gösterir, doğrusuyla katılınır',
        (tester) async {
      await tester.pumpWidget(testApp(token: 'tok'));
      await tester.pumpAndSettle();

      await tester.tap(find.byTooltip('Gruba katıl'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'YANLIS99');
      await tester.tap(find.text('Katıl'));
      await tester.pumpAndSettle();
      expect(find.text('Davet kodu geçersiz'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'k7m2qx9p');
      await tester.tap(find.text('Katıl'));
      await tester.pumpAndSettle();

      expect(find.text('Ev'), findsOneWidget);
      expect(find.text('Üyeler (2)'), findsOneWidget);
      expect(find.text('Can'), findsOneWidget);
    });

    testWidgets('grup yeniden açılınca yeni katılan üye görünür', (tester) async {
      final repo = FakeGroupsRepository();
      await tester.pumpWidget(testApp(token: 'tok', groups: repo));
      await tester.pumpAndSettle();

      await tester.tap(find.text('Grup oluştur'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'Ev');
      await tester.tap(find.text('Oluştur'));
      await tester.pumpAndSettle();
      expect(find.text('Üyeler (1)'), findsOneWidget);
      await tester.tap(find.byTooltip('Geri'));
      await tester.pumpAndSettle();

      // Bu sırada başka biri gruba katılıyor (sunucu tarafında)
      final g = repo.groups.single;
      repo.groups[0] = GroupDetail(
        id: g.id,
        name: g.name,
        inviteCode: g.inviteCode,
        members: [...g.members, const GroupMember(userId: 'u2', name: 'Can', role: MemberRole.member)],
      );

      await tester.tap(find.text('Ev'));
      await tester.pumpAndSettle();
      expect(find.text('Üyeler (2)'), findsOneWidget);
    });
  });
}
