import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ortak_harcama/features/expenses/expense_models.dart';

import 'fakes.dart';

Future<void> _pasteReceipt(
  WidgetTester tester,
  FakeExpensesRepository repo,
  String text,
) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(testApp(token: 'tok', expenses: repo));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Gruba katıl'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'K7M2QX9P');
  await tester.tap(find.text('Katıl'));
  await tester.pumpAndSettle();

  await tester.tap(find.byTooltip('Fişten ekle'));
  await tester.pumpAndSettle();
  await tester.tap(find.text('Fiş metnini yapıştır'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), text);
  await tester.tap(find.text('Ayrıştır'));
  await tester.pumpAndSettle();
}

FilledButton _saveButton(WidgetTester tester) => tester.widget<FilledButton>(
  find.ancestor(
    of: find.textContaining('Kaydet'),
    matching: find.byType(FilledButton),
  ),
);

void main() {
  testWidgets(
    'fişten gelen taslak: kalemler dolu, fark onaylanmadan kaydedilemez',
    (tester) async {
      final repo = FakeExpensesRepository();
      await _pasteReceipt(
        tester,
        repo,
        'BAKKAL\nSU   10,00\nEKMEK   15,00\nTOPLAM   30,00',
      );

      // Ürün bazında, işletme adı başlıkta, kalemler dolu
      expect(find.text('BAKKAL'), findsOneWidget);
      expect(find.text('SU'), findsOneWidget);
      expect(find.text('15,00'), findsOneWidget);
      expect(
        find.text('"SU" kalemini kimlerin paylaştığını seç'),
        findsOneWidget,
      );

      await tester.tap(find.text('Atanmamış kalemleri herkese böl'));
      await tester.pump();

      // Kalemler 25 TL, fiş 30 TL → 5 TL eksik; kayıt kilitli
      expect(
        find.text('Fiş toplamı 30,00 ₺, kalemler 5,00 ₺ eksik'),
        findsOneWidget,
      );
      expect(_saveButton(tester).onPressed, isNull);

      await tester.tap(find.text('Kontrol ettim, farka rağmen kaydet'));
      await tester.pump();
      expect(_saveButton(tester).onPressed, isNotNull);

      await tester.tap(find.text('Kaydet · 25,00 ₺'));
      await tester.pumpAndSettle();
      final sent = repo.created.single;
      expect(sent.splitType, SplitType.itemized);
      expect(sent.title, 'BAKKAL');
      expect(sent.items.map((i) => (i.name, i.lineTotalKurus)), [
        ('SU', 1000),
        ('EKMEK', 1500),
      ]);
    },
  );

  testWidgets('eksik kalem eklenince fiş toplamıyla uyumlu olur', (
    tester,
  ) async {
    final repo = FakeExpensesRepository();
    await _pasteReceipt(tester, repo, 'BAKKAL\nSU   10,00\nTOPLAM   15,00');
    await tester.tap(find.widgetWithText(FilterChip, 'Can'));
    await tester.pump();
    expect(find.textContaining('5,00 ₺ eksik'), findsOneWidget);

    // Okunamayan kalemi kullanıcı elle ekler
    await tester.tap(find.text('Kalem ekle'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Kalem 2'), 'SAKIZ');
    await tester.enterText(find.widgetWithText(TextField, 'Tutar').last, '5');
    await tester.tap(find.widgetWithText(FilterChip, 'Ayşe').last);
    await tester.pump();

    expect(find.text('Fiş toplamıyla uyumlu (15,00 ₺)'), findsOneWidget);
    expect(_saveButton(tester).onPressed, isNotNull);
  });

  testWidgets('belirsiz okunan kalem işaretlenir, düzenlenince işaret kalkar', (
    tester,
  ) async {
    await _pasteReceipt(
      tester,
      FakeExpensesRepository(),
      'BAKKAL\nSÜT   *34,5O\nTOPLAM  34,50',
    );
    expect(find.text('Okuma belirsiz — kontrol et'), findsOneWidget);

    await tester.enterText(
      find.widgetWithText(TextField, 'Kalem 1'),
      'SÜT 1 L',
    );
    await tester.pump();
    expect(find.text('Okuma belirsiz — kontrol et'), findsNothing);
  });

  testWidgets('kalem bulunamayan metin diyalogda hata verir', (tester) async {
    await _pasteReceipt(tester, FakeExpensesRepository(), 'bu bir fiş değil');
    expect(find.textContaining('Fişte kalem bulunamadı'), findsOneWidget);
    expect(
      find.text('Harcama ekle'),
      findsOneWidget,
    ); // hâlâ grup ekranındayız (FAB)
  });

  testWidgets('fiş metni alanı 16 puntodan küçük değil (iPhone Safari yakınlaştırmasın)', (
    tester,
  ) async {
    // Hatalı metinle diyalog açık kalır
    await _pasteReceipt(tester, FakeExpensesRepository(), 'bu bir fiş değil');
    final fields = tester.widgetList<EditableText>(find.byType(EditableText));
    expect(fields, isNotEmpty);
    for (final field in fields) {
      expect(field.style.fontSize, greaterThanOrEqualTo(16));
    }
  });

  group('kamera / galeri', scanTests);
}

Future<void> _openScanner(
  WidgetTester tester,
  FakeReceiptOcr ocr, {
  String? picked = '/tmp/fis.jpg',
}) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(testApp(token: 'tok', ocr: ocr, pickedImage: picked));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Gruba katıl'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'K7M2QX9P');
  await tester.tap(find.text('Katıl'));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Fişten ekle'));
  await tester.pumpAndSettle();
}

void scanTests() {
  testWidgets('kamerayla tarama: OCR satırları ayrıştırılıp taslak açılır', (
    tester,
  ) async {
    final ocr = FakeReceiptOcr(
      'BAKKAL\nSU   10,00\nEKMEK   15,00\nTOPLAM   25,00',
    );
    await _openScanner(tester, ocr);
    await tester.tap(find.text('Kamerayla tara'));
    await tester.pumpAndSettle();

    expect(ocr.recognized, ['/tmp/fis.jpg']);
    expect(find.text('Harcama ekle'), findsOneWidget); // taslak ekranı başlığı
    expect(find.text('BAKKAL'), findsOneWidget);
    expect(find.text('EKMEK'), findsOneWidget);
    await tester.tap(find.text('Atanmamış kalemleri herkese böl'));
    await tester.pump();
    expect(find.text('Fiş toplamıyla uyumlu (25,00 ₺)'), findsOneWidget);
  });

  testWidgets('fotoğraf seçilmezse hiçbir şey olmaz', (tester) async {
    final ocr = FakeReceiptOcr('');
    await _openScanner(tester, ocr, picked: null);
    await tester.tap(find.text('Galeriden seç'));
    await tester.pumpAndSettle();
    expect(ocr.recognized, isEmpty);
    expect(find.byType(FloatingActionButton), findsOneWidget); // grup ekranı
  });

  testWidgets('kalem bulunamazsa yönlendirme yapılır', (tester) async {
    await _openScanner(tester, FakeReceiptOcr('BULANIK\n???'));
    await tester.tap(find.text('Kamerayla tara'));
    await tester.pumpAndSettle();
    expect(find.text('Fişte kalem bulunamadı'), findsOneWidget);
  });

  testWidgets('OCR hata verirse kullanıcıya bildirilir', (tester) async {
    await _openScanner(tester, FakeReceiptOcr('x', fail: true));
    await tester.tap(find.text('Kamerayla tara'));
    await tester.pumpAndSettle();
    expect(find.text('Fiş okunamadı. Lütfen tekrar dene.'), findsOneWidget);
    expect(
      find.text('Fiş okunuyor…'),
      findsNothing,
    ); // bekleme diyaloğu kapandı
  });

  testWidgets('OCR yoksa (web) kamera seçenekleri kapalı', (tester) async {
    tester.view.physicalSize = const Size(900, 1800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(testApp(token: 'tok'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Gruba katıl'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byType(TextField), 'K7M2QX9P');
    await tester.tap(find.text('Katıl'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Fişten ekle'));
    await tester.pumpAndSettle();
    expect(
      tester
          .widget<ListTile>(find.widgetWithText(ListTile, 'Kamerayla tara'))
          .enabled,
      isFalse,
    );
    expect(find.text('Yalnızca Android/iOS uygulamasında'), findsOneWidget);
  });
}
