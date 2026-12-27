import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ortak_harcama/features/expenses/category.dart';
import 'package:ortak_harcama/features/expenses/expense_models.dart';
import 'package:ortak_harcama/features/recurring/recurring.dart';

import 'fakes.dart';

Future<void> _openGroup(WidgetTester tester, Widget app) async {
  tester.view.physicalSize = const Size(390, 1600);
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
  // backend/tests/test_recurring.py::test_first_due ile aynı durumlar
  test('ilk tarih: bugün, bu ay, gelecek ay, kısa ay', () {
    expect(firstDue(14, DateTime(2026, 12, 14, 23, 50)), DateTime(2026, 12, 14));
    expect(firstDue(20, DateTime(2026, 12, 14)), DateTime(2026, 12, 20));
    expect(firstDue(1, DateTime(2026, 12, 14)), DateTime(2027, 1, 1));
    expect(firstDue(31, DateTime(2027, 2, 28)), DateTime(2027, 2, 28));
    expect(firstDue(31, DateTime(2027, 1, 31)), DateTime(2027, 1, 31));
  });

  testWidgets('"Her ay tekrarla" açıkken harcama değil düzenli kural kaydedilir; sonra durdurulur',
      (tester) async {
    final expenses = FakeExpensesRepository();
    final recurring = FakeRecurringRepository();
    await _openGroup(tester, testApp(token: 'tok', expenses: expenses, recurring: recurring));
    await tester.tap(find.text('Harcama ekle'));
    await tester.pumpAndSettle();

    await tester.enterText(find.widgetWithText(TextField, 'Açıklama'), 'Kira');
    await tester.enterText(find.widgetWithText(TextField, '0,00'), '9000');
    await tester.tap(find.text('Tekrarla'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Her ay tekrarla'));
    await tester.pumpAndSettle();
    expect(find.textContaining('İlki bugün eklenir.'), findsOneWidget);

    // Günü 31 yap: kısa ay bilgisi çıkar
    final today = '${DateTime.now().day}';
    await tester.tap(find.text(today));
    await tester.pumpAndSettle();
    // Menü seçili günün (bugünün) çevresinde açılır: sonuna kadar kaydırılınca 31 görünür
    await tester.drag(find.byType(Scrollable).last, const Offset(0, -2000));
    await tester.pumpAndSettle();
    await tester.tap(find.text('31').last);
    await tester.pumpAndSettle();
    expect(find.textContaining('Kısa aylarda ayın son günü'), findsOneWidget);

    await tester.tap(find.text('Tamam'));
    await tester.pumpAndSettle();
    expect(find.text('Her ayın 31. günü'), findsOneWidget);
    await tester.tap(find.byTooltip('Kaydet'));
    await tester.pumpAndSettle();
    expect(expenses.created, isEmpty);
    expect(recurring.created.single.amountKurus, 900000);
    expect(recurring.rules.single.dayOfMonth, 31);

    await tester.tap(find.text('Düzenli'));
    await tester.pumpAndSettle();
    expect(find.text('Kira · 9.000,00 ₺'), findsOneWidget);
    expect(find.textContaining('Sıradaki: 31.12.2026'), findsOneWidget);
    expect(find.textContaining('senin payın 4.500,00 ₺'), findsOneWidget);

    await tester.tap(find.byTooltip('Kira harcamasını durdur'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Durdur'));
    await tester.pumpAndSettle();
    expect(recurring.rules, isEmpty);
    expect(find.text('Düzenli harcama yok'), findsOneWidget);
  });

  testWidgets('ürün bazında bölüşmede tekrar seçeneği yoktur ve seçim geçersiz sayılır',
      (tester) async {
    final expenses = FakeExpensesRepository();
    final recurring = FakeRecurringRepository();
    await _openGroup(tester, testApp(token: 'tok', expenses: expenses, recurring: recurring));
    await tester.tap(find.text('Harcama ekle'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tekrarla'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Her ay tekrarla'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Tamam'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Nasıl bölünsün?'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Ürün bazında'));
    await tester.pumpAndSettle();
    expect(find.text('Tekrarla'), findsNothing);
    expect(find.text('Bugün'), findsOneWidget);

    await tester.enterText(find.widgetWithText(TextField, 'Açıklama'), 'Pazar');
    await tester.enterText(find.widgetWithText(TextField, 'Kalem 1'), 'Elma');
    await tester.enterText(find.widgetWithText(TextField, 'Tutar'), '50');
    await tester.tap(find.widgetWithText(FilterChip, 'Can'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Kaydet'));
    await tester.pumpAndSettle();
    expect(recurring.created, isEmpty);
    expect(expenses.created, hasLength(1));
  });

  testWidgets('başkasının eklediği kuralı kurucu olmayan üye durduramaz', (tester) async {
    final recurring = FakeRecurringRepository()
      ..rules.add(RecurringExpense(
        id: 'r1',
        title: 'İnternet',
        category: ExpenseCategory.bills,
        amountKurus: 50000,
        myShareKurus: 0,
        payer: const PersonRef(userId: 'u2', name: 'Can'),
        createdBy: const PersonRef(userId: 'u2', name: 'Can'),
        dayOfMonth: 5,
        nextOn: DateTime(2027, 1, 5),
      ));
    await _openGroup(tester, testApp(token: 'tok', recurring: recurring));
    await tester.tap(find.text('Düzenli'));
    await tester.pumpAndSettle();
    expect(find.text('İnternet · 500,00 ₺'), findsOneWidget);
    expect(find.textContaining('sana düşen yok'), findsOneWidget);
    expect(find.byTooltip('İnternet harcamasını durdur'), findsNothing);
  });
}
