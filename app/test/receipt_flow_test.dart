import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ortak_harcama/core/api_client.dart';
import 'package:ortak_harcama/features/expenses/expense_models.dart';
import 'package:ortak_harcama/features/receipts/receipt_ai.dart' show AiProvider;
import 'package:receipt_parser/receipt_parser.dart' show ParsedReceipt, ReceiptItem, ReceiptSource;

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

IconButton _saveButton(WidgetTester tester) => tester.widget<IconButton>(
  find.ancestor(
    of: find.byIcon(Icons.check),
    matching: find.byType(IconButton),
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

      await tester.tap(find.byTooltip('Kaydet'));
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

  testWidgets('açık formdaki fiş düğmesi aynı formu doldurur, yazılan ad kalır', (tester) async {
    final repo = FakeExpensesRepository();
    await _pasteReceipt(tester, repo, 'BAKKAL\nSU   10,00\nTOPLAM   10,00');
    await tester.enterText(find.widgetWithText(TextField, 'Açıklama'), 'Piknik');
    await tester.tap(find.byTooltip('Fişten doldur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Fiş metnini yapıştır'));
    await tester.pumpAndSettle();
    await tester.enterText(
      find.descendant(of: find.byType(AlertDialog), matching: find.byType(TextField)),
      'MARKET\nEKMEK   15,00\nTOPLAM   15,00',
    );
    await tester.tap(find.text('Ayrıştır'));
    await tester.pumpAndSettle();
    expect(find.text('SU'), findsNothing);
    expect(find.text('EKMEK'), findsOneWidget);
    await tester.tap(find.widgetWithText(FilterChip, 'Can'));
    await tester.pump();
    expect(find.text('Fiş toplamıyla uyumlu (15,00 ₺)'), findsOneWidget);
    await tester.tap(find.byTooltip('Kaydet'));
    await tester.pumpAndSettle();
    expect(repo.created.single.title, 'Piknik');
    expect(repo.created.single.items.single.name, 'EKMEK');
  });

  testWidgets('fişteki adet görünür ve harcamayla gönderilir', (tester) async {
    final repo = FakeExpensesRepository();
    await _pasteReceipt(
      tester,
      repo,
      'BAKKAL\n2 X 3,00\nKEK   6,00\nSU   4,00\nTOPLAM   10,00',
    );
    expect(find.text('Kalem 1 (× 2)'), findsOneWidget);
    expect(find.text('Kalem 2'), findsOneWidget);

    await tester.tap(find.text('Atanmamış kalemleri herkese böl'));
    await tester.pump();
    await tester.tap(find.byTooltip('Kaydet'));
    await tester.pumpAndSettle();
    final sent = repo.created.single;
    expect(sent.items.map((i) => (i.name, i.qty, i.lineTotalKurus)), [
      ('KEK', 2.0, 600),
      ('SU', 1.0, 400),
    ]);
    expect((sent.toJson()['items'] as List).map((i) => i['qty']), [2.0, 1.0]);
  });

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
  group('yapay zekâ ile okuma', aiTests);
}

Future<void> _openScanner(
  WidgetTester tester,
  FakeReceiptOcr? ocr, {
  FakeAiReceipts? ai,
  String? picked = '/tmp/fis.jpg',
}) async {
  tester.view.physicalSize = const Size(900, 1800);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(testApp(token: 'tok', ocr: ocr, ai: ai, pickedImage: picked));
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

  testWidgets('açılamayan fotoğraf (ör. silinmiş) sessiz kalmaz', (tester) async {
    final ocr = FakeReceiptOcr('');
    await _openScanner(tester, ocr, picked: brokenImage);
    await tester.tap(find.text('Galeriden seç'));
    await tester.pumpAndSettle();
    expect(find.text('Bu fotoğraf açılamadı. Başka bir fotoğraf seç.'), findsOneWidget);
    expect(ocr.recognized, isEmpty);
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

const _aiDraft = ParsedReceipt(
  merchant: 'AI MARKET',
  items: [
    ReceiptItem(name: 'SU', lineTotalKurus: 1000),
    ReceiptItem(name: 'PEYNİR', lineTotalKurus: 2000, confidence: 0.5),
  ],
  totalKurus: 3000,
  source: ReceiptSource.ai,
);

// Toplamı tutmayan fiş: 10 TL okunmuş, fiş 30 TL
const _partial = 'BAKKAL\nSU   10,00\nTOPLAM   30,00';

Future<void> _tap(WidgetTester tester, String text) async {
  await tester.tap(find.text(text));
  await tester.pumpAndSettle();
}

void aiTests() {
  testWidgets('cihaz doğru okuduysa yapay zekâ sorulmaz, fotoğraf gönderilmez', (tester) async {
    final ai = FakeAiReceipts(result: _aiDraft);
    await _openScanner(tester, FakeReceiptOcr('BAKKAL\nSU   10,00\nTOPLAM   10,00'), ai: ai);
    await _tap(tester, 'Kamerayla tara');
    expect(find.text('BAKKAL'), findsOneWidget);
    expect(find.textContaining('yapay zekâ'), findsNothing);
    expect(ai.sent, isEmpty);
  });

  testWidgets('toplam tutmuyorsa ONAYLA yapay zekâya gider ve taslak açılır', (tester) async {
    final ai = FakeAiReceipts(result: _aiDraft);
    await _openScanner(tester, FakeReceiptOcr(_partial), ai: ai);
    await _tap(tester, 'Kamerayla tara');

    // Onay verilmeden hiçbir şey gönderilmez
    expect(find.text('Fiş tam okunamadı'), findsOneWidget);
    expect(find.textContaining('Gemini'), findsOneWidget);
    expect(find.textContaining('kart numarası'), findsOneWidget);
    expect(ai.sent, isEmpty);

    await _tap(tester, 'Gönder ve oku');
    expect(ai.sent, [fakePhoto]);
    expect(find.text('AI MARKET'), findsOneWidget);
    expect(find.text('PEYNİR'), findsOneWidget);
    expect(find.textContaining('Kalemleri yapay zekâ okudu'), findsOneWidget);
    expect(find.text('Okuma belirsiz — kontrol et'), findsOneWidget);
  });

  testWidgets('sunucudaki modelde Google denmez, yazının yönü fotoğrafla gider', (tester) async {
    final ai = FakeAiReceipts(by: AiProvider.server, result: _aiDraft);
    await _openScanner(tester, FakeReceiptOcr(_partial, angle: 4), ai: ai);
    await _tap(tester, 'Kamerayla tara');
    expect(find.textContaining('kendi sunucusuna'), findsOneWidget);
    expect(find.textContaining('Google'), findsNothing);
    expect(find.textContaining('kart numarası'), findsOneWidget);
    expect(ai.sent, isEmpty);
    await _tap(tester, 'Gönder ve oku');
    expect(find.text('AI MARKET'), findsOneWidget);
    expect(ai.regions.single!.angle, 4);
    expect(ai.regions.single!.right, 300);
  });

  testWidgets('kullanıcı göndermeden cihazın taslağıyla devam edebilir', (tester) async {
    final ai = FakeAiReceipts(result: _aiDraft);
    await _openScanner(tester, FakeReceiptOcr(_partial), ai: ai);
    await _tap(tester, 'Kamerayla tara');
    await _tap(tester, 'Kendim düzelteyim');
    expect(find.text('BAKKAL'), findsOneWidget);
    expect(ai.sent, isEmpty);
  });

  testWidgets('vazgeçilirse gönderilmez, grup ekranında kalınır', (tester) async {
    final ai = FakeAiReceipts(result: _aiDraft);
    await _openScanner(tester, FakeReceiptOcr(_partial), ai: ai);
    await _tap(tester, 'Kamerayla tara');
    await _tap(tester, 'Vazgeç');
    expect(find.byType(FloatingActionButton), findsOneWidget);
    expect(ai.sent, isEmpty);
  });

  testWidgets('yapay zekâ hata verirse cihazın taslağı kaybolmaz', (tester) async {
    final ai = FakeAiReceipts(error: ApiException('Sınır doldu.', statusCode: 503));
    await _openScanner(tester, FakeReceiptOcr(_partial), ai: ai);
    await _tap(tester, 'Kamerayla tara');
    await _tap(tester, 'Gönder ve oku');
    expect(find.text('BAKKAL'), findsOneWidget);
    expect(find.text('Sınır doldu. Cihazda okunan kalemler açıldı.'), findsOneWidget);
    expect(find.text('Yapay zekâ fişi okuyor…'), findsNothing);
  });

  testWidgets('web: cihazda OCR yokken galeri yapay zekâ ile çalışır', (tester) async {
    final ai = FakeAiReceipts(result: _aiDraft);
    await _openScanner(tester, null, ai: ai);
    await _tap(tester, 'Galeriden seç');
    expect(find.text('Yapay zekâ ile okunsun mu?'), findsOneWidget);
    expect(find.text('Kendim düzelteyim'), findsNothing); // düzeltilecek taslak yok
    expect(ai.sent, isEmpty);
    await _tap(tester, 'Gönder ve oku');
    expect(find.text('AI MARKET'), findsOneWidget);
  });

  testWidgets('web: yapay zekâ okuyamazsa mesaj gösterilir', (tester) async {
    final ai = FakeAiReceipts(error: ApiException('Fiş bulunamadı.', statusCode: 422));
    await _openScanner(tester, null, ai: ai);
    await _tap(tester, 'Kamerayla tara');
    await _tap(tester, 'Gönder ve oku');
    expect(find.text('Fiş bulunamadı.'), findsOneWidget);
    expect(find.byType(FloatingActionButton), findsOneWidget);
  });

  testWidgets('yapay zekâ durumu öğrenilemezse cihazdaki okuma aynen çalışır', (tester) async {
    await _openScanner(tester, FakeReceiptOcr(_partial), ai: FakeAiReceipts(statusFails: true));
    await _tap(tester, 'Kamerayla tara');
    expect(find.text('BAKKAL'), findsOneWidget);
  });

  testWidgets('onay penceresi küçük telefonda (320×568) taşmaz', (tester) async {
    await _openScanner(tester, FakeReceiptOcr(_partial), ai: FakeAiReceipts(result: _aiDraft));
    tester.view.physicalSize = const Size(320, 568);
    await tester.pumpAndSettle();
    await _tap(tester, 'Kamerayla tara');
    expect(tester.takeException(), isNull);
    await _tap(tester, 'Gönder ve oku');
    expect(find.text('AI MARKET'), findsOneWidget);
  });
}
