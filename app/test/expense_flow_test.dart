import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ortak_harcama/core/money.dart';
import 'package:ortak_harcama/features/expenses/category.dart';
import 'package:ortak_harcama/features/expenses/expense_models.dart';

import 'fakes.dart';

/// Davet koduyla "Ev" grubuna (Can + Ayşe) katılır; grup ekranı açık kalır.
Future<void> _openGroup(WidgetTester tester, FakeExpensesRepository repo) async {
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
}

Future<void> _openAddExpense(WidgetTester tester, FakeExpensesRepository repo) async {
  await _openGroup(tester, repo);
  await tester.tap(find.text('Harcama ekle'));
  await tester.pumpAndSettle();
}

Finder _field(String label) => find.widgetWithText(TextField, label);

/// Sade görünümdeki tutar alanı (ipucu metni "0,00").
final _amount = _field('0,00');

Future<void> _openSplit(WidgetTester tester, {String? type}) async {
  await tester.tap(find.byTooltip('Nasıl bölünsün?'));
  await tester.pumpAndSettle();
  if (type == null) return;
  await tester.tap(find.text(type));
  await tester.pumpAndSettle();
}

Future<void> _done(WidgetTester tester) async {
  await tester.tap(find.text('Tamam'));
  await tester.pumpAndSettle();
}

IconButton _saveButton(WidgetTester tester) => tester.widget<IconButton>(
      find.ancestor(of: find.byIcon(Icons.check), matching: find.byType(IconButton)),
    );

void main() {
  testWidgets('eşit bölüşme: paylar anında görünür, kaydedilince listede çıkar',
      (tester) async {
    final repo = FakeExpensesRepository();
    await _openAddExpense(tester, repo);

    // İlk bakışta yalnızca iki alan ve bir cümle var
    expect(find.byType(TextField), findsNWidgets(2));
    expect(find.text('Sen'), findsOneWidget);
    expect(find.text('eşit'), findsOneWidget);
    expect(find.text('Oransal'), findsNothing);
    // Tutar girilmeden kayıt yapılamaz
    expect(_saveButton(tester).onPressed, isNull);

    await tester.enterText(_amount, '10');
    await tester.pump();
    expect(find.text('Kaydetmek için açıklama yaz'), findsOneWidget);
    expect(_saveButton(tester).onPressed, isNull);

    await tester.enterText(_field('Açıklama'), 'Ekmek');
    await tester.pump();
    expect(find.text('Senin payın 5,00 ₺'), findsOneWidget);

    await tester.tap(find.byTooltip('Kaydet'));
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
    await tester.enterText(_amount, '10');
    await tester.pump();

    await _openSplit(tester);
    expect(find.text('5,00 ₺'), findsNWidgets(2));
    await tester.tap(find.widgetWithText(ListTile, 'Can'));
    await tester.pump();
    // Yalnızca Ayşe kaldı: tüm tutar onun (açık pencere de yenilenir)
    expect(find.text('10,00 ₺'), findsOneWidget);
    expect(find.text('5,00 ₺'), findsNothing);
    await _done(tester);
    expect(find.text('1 kişiye eşit'), findsOneWidget);
  });

  testWidgets('ödeyen değiştirilebilir', (tester) async {
    final repo = FakeExpensesRepository();
    await _openAddExpense(tester, repo);
    await tester.enterText(_field('Açıklama'), 'Su');
    await tester.enterText(_amount, '10');
    await tester.tap(find.byTooltip('Kim ödedi?'));
    await tester.pumpAndSettle();
    await tester.tap(find.widgetWithText(ListTile, 'Can'));
    await tester.pumpAndSettle();
    expect(find.text('ödedi,'), findsOneWidget);
    await tester.tap(find.byTooltip('Kaydet'));
    await tester.pumpAndSettle();
    expect(repo.created.single.payerId, 'u2');
  });

  testWidgets('küçük telefonda (320×568) klavye açıkken taşmaz', (tester) async {
    await _openAddExpense(tester, FakeExpensesRepository());
    tester.view.physicalSize = const Size(320, 568);
    tester.view.viewInsets = const FakeViewPadding(bottom: 260);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    // Alt çubuk klavyenin üstünde
    expect(tester.getBottomLeft(find.text('Bugün')).dy, lessThanOrEqualTo(568 - 260));
  });

  testWidgets('ürün bazında: indirim ve servis dağıtılır, eksik seçim uyarı verir',
      (tester) async {
    final repo = FakeExpensesRepository();
    await _openAddExpense(tester, repo);

    await tester.enterText(_field('Açıklama'), 'Akşam yemeği');
    await _openSplit(tester, type: 'Ürün bazında');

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
    expect(find.text('351,50 ₺'), findsOneWidget);

    await tester.tap(find.byTooltip('Kaydet'));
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
    await tester.enterText(_amount, '300');
    await _openSplit(tester, type: 'Oransal');
    await tester.tap(find.byTooltip('Ayşe oranını artır')); // Ayşe 2, Can 1
    await tester.pump();
    expect(find.text('200,00 ₺'), findsWidgets);
    expect(find.text('100,00 ₺'), findsWidgets);

    await tester.tap(find.byTooltip('Can oranını azalt')); // Can 0 → katılmıyor
    await tester.pump();
    await _done(tester);
    expect(find.text('orana göre'), findsOneWidget);
    await tester.tap(find.byTooltip('Kaydet'));
    await tester.pumpAndSettle();

    expect(repo.created.single.participants, {'u1': 2});
  });

  testWidgets('tarih: seçilmezse gönderilmez, takvimden geçmiş bir gün seçilebilir',
      (tester) async {
    final repo = FakeExpensesRepository();
    await _openAddExpense(tester, repo);
    await tester.enterText(_field('Açıklama'), 'Ekmek');
    await tester.enterText(_amount, '10');
    expect(find.text('Bugün'), findsOneWidget);

    // Vazgeçilirse bugün kalır; takvim Türkçedir
    await tester.tap(find.text('Bugün'));
    await tester.pumpAndSettle();
    expect(find.text('Harcama tarihi'), findsOneWidget);
    await tester.tap(find.text('İptal'));
    await tester.pumpAndSettle();
    expect(find.text('Bugün'), findsOneWidget);

    // Geçen ayın 15'i
    await tester.tap(find.text('Bugün'));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.chevron_left));
    await tester.pumpAndSettle();
    await tester.tap(find.text('15'));
    await tester.tap(find.text('Tamam'));
    await tester.pumpAndSettle();
    final now = DateTime.now();
    final expected = DateTime(now.year, now.month - 1, 15);
    expect(find.text(formatDate(expected)), findsOneWidget);

    await tester.tap(find.byTooltip('Kaydet'));
    await tester.pumpAndSettle();
    expect(repo.created.single.spentOn, expected);
    expect(repo.created.single.toJson()['spent_on'], isoDate(expected));

    // Tarihe dokunulmayan harcamada günü sunucu belirler
    await tester.tap(find.text('Harcama ekle'));
    await tester.pumpAndSettle();
    await tester.enterText(_field('Açıklama'), 'Su');
    await tester.enterText(_amount, '5');
    await tester.pump();
    await tester.tap(find.byTooltip('Kaydet'));
    await tester.pumpAndSettle();
    expect(repo.created.last.toJson().containsKey('spent_on'), isFalse);
  });

  testWidgets('düzenleme: ürün bazında harcama dolu açılır, değişiklik her yerde görünür',
      (tester) async {
    final repo = FakeExpensesRepository();
    await repo.create(
      'g-ev',
      const NewExpense.itemized(
        title: 'Yemek',
        payerId: 'u2',
        items: [
          (name: 'Kebap', qty: 2, lineTotalKurus: 125000, people: {'u2'}),
          (name: 'Salata', qty: 1, lineTotalKurus: 9000, people: {'u1', 'u2'}),
        ],
        discountKurus: 1000,
        category: ExpenseCategory.dining,
      ),
    );
    await _openGroup(tester, repo);
    await tester.tap(find.text('Yemek'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Harcamayı düzenle'));
    await tester.pumpAndSettle();

    expect(find.text('Harcamayı düzenle'), findsOneWidget);
    expect(find.text('16.11.2026'), findsOneWidget);
    expect(find.text('Tekrarla'), findsNothing);
    expect(find.byTooltip('Fişten doldur'), findsNothing);

    // Hiçbir şey değişmeden kaydedilirse aynı harcama gönderilir
    await tester.tap(find.byTooltip('Kaydet'));
    await tester.pumpAndSettle();
    expect(repo.updated.single.toJson(), {
      ...repo.created.single.toJson(),
      'spent_on': '2026-11-16',
    });

    // Şimdi ad ve tutar değişsin
    await tester.tap(find.byTooltip('Harcamayı düzenle'));
    await tester.pumpAndSettle();
    await tester.enterText(_field('Açıklama'), 'Akşam yemeği');
    await tester.enterText(find.widgetWithText(TextField, 'Tutar').first, '100');
    await tester.pump();
    await tester.tap(find.byTooltip('Kaydet'));
    await tester.pumpAndSettle();
    expect(find.text('Akşam yemeği'), findsOneWidget); // ayrıntı ekranı yenilendi
    expect(find.text('180,00 ₺'), findsOneWidget);

    await tester.tap(find.byTooltip('Geri'));
    await tester.pumpAndSettle();
    expect(find.text('Akşam yemeği'), findsOneWidget); // grup listesi de yenilendi
    expect(repo.created, hasLength(1));
  });

  testWidgets('düzenleme: oransal harcamanın oranları paylarından geri gelir', (tester) async {
    final repo = FakeExpensesRepository();
    await repo.create(
      'g-ev',
      const NewExpense.simple(
        title: 'Kira',
        payerId: 'u1',
        splitType: SplitType.ratio,
        amountKurus: 100000,
        participants: {'u1': 2, 'u2': 1},
      ),
    );
    await _openGroup(tester, repo);
    await tester.tap(find.text('Kira'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Harcamayı düzenle'));
    await tester.pumpAndSettle();
    await tester.enterText(_amount, '300');
    await tester.pump();
    expect(find.text('Senin payın 200,00 ₺'), findsOneWidget);
    await tester.tap(find.byTooltip('Kaydet'));
    await tester.pumpAndSettle();
    expect(repo.updated.single.participants, {'u1': 2, 'u2': 1});
  });
}
