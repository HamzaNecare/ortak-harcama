import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ortak_harcama/app.dart';
import 'package:ortak_harcama/features/system/health.dart';

Widget _app(BackendHealth health) => ProviderScope(
      overrides: [backendHealthProvider.overrideWith((ref) async => health)],
      child: const OrtakHarcamaApp(),
    );

void main() {
  testWidgets('giriş formu doğrulama yapar', (tester) async {
    await tester.pumpWidget(_app(const BackendHealth(apiOk: true, databaseOk: true)));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Giriş yap'));
    await tester.pump();
    expect(find.text('Geçerli bir e-posta girin'), findsOneWidget);
    expect(find.text('En az 8 karakter'), findsOneWidget);
  });

  testWidgets('girişten sonra ana ekran bağlantı durumunu gösterir', (tester) async {
    await tester.pumpWidget(_app(const BackendHealth(apiOk: true, databaseOk: true)));
    await tester.pumpAndSettle();

    await tester.enterText(find.byType(TextFormField).at(0), 'test@ornek.com');
    await tester.enterText(find.byType(TextFormField).at(1), '12345678');
    await tester.tap(find.text('Giriş yap'));
    await tester.pumpAndSettle();

    expect(find.text('Gruplarım'), findsOneWidget);
    expect(find.text('Sunucu ve veritabanı bağlı'), findsOneWidget);
  });

  testWidgets('sunucu kapalıysa uyarı görünür', (tester) async {
    await tester.pumpWidget(_app(const BackendHealth(apiOk: false, databaseOk: false)));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextFormField).at(0), 'test@ornek.com');
    await tester.enterText(find.byType(TextFormField).at(1), '12345678');
    await tester.tap(find.text('Giriş yap'));
    await tester.pumpAndSettle();

    expect(find.text('Sunucuya ulaşılamıyor'), findsOneWidget);
  });
}
