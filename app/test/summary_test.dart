import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ortak_harcama/core/money.dart';
import 'package:ortak_harcama/features/expenses/category.dart';
import 'package:ortak_harcama/features/summary/summary.dart';

import 'fakes.dart';

Amounts _a(int total, int mine) => Amounts(totalKurus: total, myShareKurus: mine);

Future<void> _openGroup(WidgetTester tester, Widget app) async {
  tester.view.physicalSize = const Size(390, 1400);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(app);
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Gruba katıl'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'K7M2QX9P');
  await tester.tap(find.text('Katıl'));
  await tester.pumpAndSettle();
}

void main() {
  test('ay adı', () {
    expect(monthName('2026-12'), 'Aralık 2026');
    expect(monthName('2027-01'), 'Ocak 2027');
  });

  test('hafta aralığı ve tam lira', () {
    expect(weekRange(DateTime(2026, 12, 14), DateTime(2026, 12, 20)), '14–20 Aralık');
    expect(weekRange(DateTime(2026, 12, 28), DateTime(2027, 1, 3)), '28 Aralık – 3 Ocak');
    expect(formatTlWhole(85049), '850 ₺');
    expect(formatTlWhole(123456789), '1.234.568 ₺');
  });

  test('tahmin yanıtı okunur', () {
    final f = WeekForecast.fromJson({
      'week_start': '2026-12-14',
      'week_end': '2026-12-20',
      'history_weeks': 8,
      'me': {
        'available': true,
        'weeks_until_available': 0,
        'predicted_kurus': 85000,
        'spent_so_far_kurus': 30000,
        'recurring_kurus': 0,
        'usual_kurus': 90000,
      },
      'group': {
        'predicted_kurus': 240000,
        'spent_so_far_kurus': 70000,
        'members_without_forecast': 1
      },
    });
    expect(f.weekStart, DateTime(2026, 12, 14));
    expect(f.available, isTrue);
    expect(f.predictedKurus, 85000);
    expect(f.groupPredictedKurus, 240000);
    expect(f.membersWithoutForecast, 1);
  });

  test('sunucu yanıtı okunur; tanınmayan kategori "Diğer" sayılır', () {
    final s = GroupSpending.fromJson({
      'month': '2026-12',
      'total_kurus': 500,
      'my_share_kurus': 200,
      'expense_count': 2,
      'by_category': [
        {'category': 'YENI_KATEGORI', 'total_kurus': 500, 'my_share_kurus': 200},
      ],
      'by_month': [
        {'month': '2026-11', 'total_kurus': 0, 'my_share_kurus': 0},
        {'month': '2026-12', 'total_kurus': 500, 'my_share_kurus': 200},
      ],
    });
    expect(s.byCategory.keys.single, ExpenseCategory.other);
    expect(s.byMonth.keys, ['2026-11', '2026-12']);
    expect(s.amounts.of(mine: true), 200);
  });

  testWidgets('kategori seçilir, kaydedilir ve listede simgesi görünür', (tester) async {
    final repo = FakeExpensesRepository();
    await _openGroup(tester, testApp(token: 'tok', expenses: repo));
    await tester.tap(find.text('Harcama ekle'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Açıklama'), 'Elektrik');
    await tester.enterText(find.widgetWithText(TextField, 'Tutar'), '400');
    await tester.tap(find.text('Diğer')); // varsayılan kategori
    await tester.pumpAndSettle();
    await tester.tap(find.text('Faturalar').last);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Kaydet · 400,00 ₺'));
    await tester.pumpAndSettle();

    expect(repo.created.single.toJson()['category'], 'BILLS');
    expect(find.byTooltip('Faturalar'), findsOneWidget);
  });

  testWidgets('özet: toplam, kategoriler, kendi payım ve ay seçimi', (tester) async {
    final repo = FakeSummaryRepository({
      '2026-10': const {},
      '2026-11': {ExpenseCategory.bills: _a(40000, 20000)},
      '2026-12': {
        ExpenseCategory.groceries: _a(30000, 25000),
        ExpenseCategory.housing: _a(900000, 450000),
        ExpenseCategory.leisure: _a(5000, 0),
      },
    });
    await _openGroup(tester, testApp(token: 'tok', summary: repo));
    await tester.tap(find.text('Özet'));
    await tester.pumpAndSettle();

    expect(find.text('Aralık 2026'), findsOneWidget);
    expect(find.text('9.350,00 ₺'), findsOneWidget);
    // Çoktan aza sıralı
    final housing = tester.getTopLeft(find.text('Kira ve ev')).dy;
    final groceries = tester.getTopLeft(find.text('Market')).dy;
    expect(housing, lessThan(groceries));
    expect(find.text('Eğlence'), findsOneWidget);

    await tester.tap(find.text('Benim payım'));
    await tester.pumpAndSettle();
    expect(find.text('4.750,00 ₺'), findsOneWidget);
    expect(find.text('Eğlence'), findsNothing); // payım yok

    await tester.tap(find.byKey(const ValueKey('ay-2026-11')));
    await tester.pumpAndSettle();
    expect(repo.requested, [null, '2026-11']);
    expect(find.text('Kasım 2026'), findsOneWidget);
    expect(find.text('Faturalar'), findsOneWidget);
    expect(find.text('200,00 ₺'), findsNWidgets(2)); // toplam ve tek kategori

    await tester.tap(find.byKey(const ValueKey('ay-2026-10')));
    await tester.pumpAndSettle();
    expect(find.text('Bu ay harcama yok'), findsOneWidget);
    expect(find.text('Kategoriler'), findsNothing);
  });

  testWidgets('özet: bu haftanın tahmini, yalnızca kendi payım ve grubun toplamı', (tester) async {
    final repo = FakeSummaryRepository(
      {'2026-12': const {}},
      week: WeekForecast(
        weekStart: DateTime(2026, 12, 14),
        weekEnd: DateTime(2026, 12, 20),
        historyWeeks: 8,
        available: true,
        weeksUntilAvailable: 0,
        predictedKurus: 85000,
        spentSoFarKurus: 30000,
        recurringKurus: 20000,
        usualKurus: 90000,
        groupPredictedKurus: 240000,
        groupSpentSoFarKurus: 70000,
        membersWithoutForecast: 1,
      ),
    );
    await _openGroup(tester, testApp(token: 'tok', summary: repo));
    await tester.tap(find.text('Özet'));
    await tester.pumpAndSettle();

    expect(find.text('Bu hafta · 14–20 Aralık'), findsOneWidget);
    expect(find.text('yaklaşık 850 ₺'), findsOneWidget);
    expect(find.text('Şu ana kadar 300,00 ₺ · genelde haftada 900 ₺'), findsOneWidget);
    expect(find.text('Düzenli giderlerdeki 200,00 ₺ payın dahil'), findsOneWidget);
    expect(find.text('Grubun tahmini toplamı: yaklaşık 2.400 ₺'), findsOneWidget);
    expect(find.textContaining('1 kişinin geçmişi henüz yetmiyor'), findsOneWidget);
    expect(find.textContaining('Elastic Net'), findsOneWidget);
  });

  testWidgets('özet: geçmiş yetmiyorsa kaç hafta kaldığı yazar', (tester) async {
    await _openGroup(tester, testApp(token: 'tok'));
    await tester.tap(find.text('Özet'));
    await tester.pumpAndSettle();

    expect(
      find.text('Tahmin için 8 haftalık harcama geçmişi gerekiyor; 8 hafta sonra hazır olur.'),
      findsOneWidget,
    );
    expect(find.textContaining('yaklaşık'), findsNothing);
  });
}
