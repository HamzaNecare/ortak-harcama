import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ortak_harcama/features/expenses/expense_models.dart';

import 'fakes.dart';

/// Davet koduyla "Ev" grubuna (Can + Ayşe) katılır ve harcama ekleme ekranını açar.
Future<void> _openAddExpense(WidgetTester tester, FakeExpensesRepository repo) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);

  await tester.pumpWidget(testApp(token: 'tok', expenses: repo));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Gruba katıl'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'K7M2QX9P');
  await tester.tap(find.text('Katıl'));
  await tester.pumpAndSettle();

  await tester.tap(find.text('Harcama ekle'));
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextField, label);

void main() {
  testWidgets('eşit bölüşme: paylar anında görünür, kaydedilince listede çıkar',
      (tester) async {
    final repo = FakeExpensesRepository();
    await _openAddExpense(tester, repo);

    // Tutar girilmeden kayıt yapılamaz
    expect(find.text('Tutarı gir'), findsOneWidget);
    expect(
      tester.widget<FilledButton>(find.widgetWithText(FilledButton, 'Kaydet')).onPressed,
      isNull,
    );

    await tester.enterText(_field('Açıklama'), 'Ekmek');
    await tester.enterText(_field('Tutar'), '10');
    await tester.pump();

    // 10 TL iki kişiye: 5,00 + 5,00 (önizleme kartında ve kişi satırlarında)
    expect(find.text('5,00 ₺'), findsNWidgets(4));
    expect(find.text('Kaydet · 10,00 ₺'), findsOneWidget);

    await tester.tap(find.text('Kaydet · 10,00 ₺'));
    await tester.pumpAndSettle();

    final sent = repo.created.single;
    expect(sent.splitType, SplitType.equal);
    expect(sent.amountKurus, 1000);
    expect(sent.participants.keys, containsAll(['u1', 'u2']));
    // Geri dönüldü ve harcama grup ekranında listelendi
    expect(find.text('Ekmek'), findsOneWidget);
    expect(find.textContaining('senin payın 5,00 ₺'), findsOneWidget);
  });

  testWidgets('eşit bölüşmede kişi çıkarılınca pay yeniden hesaplanır', (tester) async {
    await _openAddExpense(tester, FakeExpensesRepository());
    await tester.enterText(_field('Tutar'), '10');
    await tester.pump();

    // İlk eşleşme kişi satırıdır (ikincisi önizleme kartı)
    await tester.tap(find.widgetWithText(ListTile, 'Can').first);
    await tester.pump();
    // Yalnızca Ayşe kaldı: tüm tutar onun
    expect(find.text('10,00 ₺'), findsWidgets);
    expect(find.text('5,00 ₺'), findsNothing);
  });

  testWidgets('ürün bazında: indirim ve servis dağıtılır, eksik seçim uyarı verir',
      (tester) async {
    final repo = FakeExpensesRepository();
    await _openAddExpense(tester, repo);

    await tester.enterText(_field('Açıklama'), 'Akşam yemeği');
    await tester.tap(find.text('Ürün bazında'));
    await tester.pumpAndSettle();

    await tester.enterText(_field('Kalem 1'), 'Kebap');
    await tester.enterText(find.widgetWithText(TextField, 'Tutar').first, '280');
    await tester.pump();
    expect(find.text('"Kebap" kalemini kimlerin paylaştığını seç'), findsOneWidget);

    // Kebap → Can
    await tester.tap(find.widgetWithText(FilterChip, 'Can').first);
    await tester.pump();

    await tester.tap(find.text('Kalem ekle'));
    await tester.pumpAndSettle();
    await tester.enterText(_field('Kalem 2'), 'Salata');
    await tester.enterText(find.widgetWithText(TextField, 'Tutar').last, '90');
    await tester.tap(find.widgetWithText(FilterChip, 'Can').last);
    await tester.tap(find.widgetWithText(FilterChip, 'Ayşe').last);
    await tester.pump();

    await tester.enterText(_field('İndirim'), '37');
    await tester.enterText(_field('Servis / bahşiş'), '18,50');
    await tester.pump();

    // Ara toplam: Can 325, Ayşe 45 (370). İndirim 37 → Can 32,50, Ayşe 4,50
    // Servis 18,50 → Can 16,25, Ayşe 2,25.  Can: 308,75  Ayşe: 42,75  Toplam: 351,50
    expect(find.text('308,75 ₺'), findsOneWidget);
    expect(find.text('42,75 ₺'), findsOneWidget);
    expect(find.text('Kaydet · 351,50 ₺'), findsOneWidget);

    await tester.tap(find.text('Kaydet · 351,50 ₺'));
    await tester.pumpAndSettle();

    final sent = repo.created.single;
    expect(sent.splitType, SplitType.itemized);
    expect(sent.items.map((i) => (i.name, i.lineTotalKurus)), [('Kebap', 28000), ('Salata', 9000)]);
    expect(sent.discountKurus, 3700);
    expect(sent.serviceKurus, 1850);
    expect(sent.toJson()['items'][1]['assignees'], hasLength(2));
  });

  testWidgets('oransal bölüşme: 0 oranlı kişi katılmaz', (tester) async {
    final repo = FakeExpensesRepository();
    await _openAddExpense(tester, repo);
    await tester.enterText(_field('Açıklama'), 'Kira');
    await tester.tap(find.text('Oransal'));
    await tester.pumpAndSettle();
    await tester.enterText(_field('Tutar'), '300');
    await tester.tap(find.byTooltip('Ayşe oranını artır')); // Ayşe 2, Can 1
    await tester.pump();
    expect(find.text('200,00 ₺'), findsWidgets);
    expect(find.text('100,00 ₺'), findsWidgets);

    await tester.tap(find.byTooltip('Can oranını azalt')); // Can 0 → katılmıyor
    await tester.pump();
    await tester.tap(find.text('Kaydet · 300,00 ₺'));
    await tester.pumpAndSettle();

    expect(repo.created.single.participants, {'u1': 2});
  });
}
