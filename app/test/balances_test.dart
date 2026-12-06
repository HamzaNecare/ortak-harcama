import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ortak_harcama/features/balances/balance_widgets.dart';
import 'package:ortak_harcama/features/balances/balances.dart';
import 'package:ortak_harcama/features/expenses/expense_models.dart';

import 'fakes.dart';

const _me = PersonRef(userId: 'u1', name: 'Ayşe');
const _can = PersonRef(userId: 'u2', name: 'Can');
const _ece = PersonRef(userId: 'u3', name: 'Ece');

/// Ayşe (ben) 130 TL borçlu: sadeleştirilmiş planda Can'a öder;
/// asıl borçlarda ise hem Can'a hem Ece'ye borcu var.
const _balances = GroupBalances(
  myNetKurus: -13000,
  members: [
    MemberBalance(person: _can, paidKurus: 30000, shareKurus: 13000, netKurus: 17000),
    MemberBalance(
        person: _ece, paidKurus: 9000, shareKurus: 13000, netKurus: -4000, sentKurus: 1000),
    MemberBalance(person: _me, paidKurus: 0, shareKurus: 13000, netKurus: -13000),
  ],
  simplified: [
    Transfer(debtor: _me, creditor: _can, amountKurus: 13000),
    Transfer(debtor: _ece, creditor: _can, amountKurus: 4000),
  ],
  pairwise: [
    Transfer(debtor: _me, creditor: _can, amountKurus: 10000),
    Transfer(debtor: _me, creditor: _ece, amountKurus: 3000),
    Transfer(debtor: _ece, creditor: _can, amountKurus: 7000),
  ],
);

Future<void> _openGroup(WidgetTester tester, FakeBalancesRepository balances,
    {FakeExpensesRepository? expenses}) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(testApp(token: 'tok', balances: balances, expenses: expenses));
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Gruba katıl'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'K7M2QX9P');
  await tester.tap(find.text('Katıl'));
  await tester.pumpAndSettle();
}

void main() {
  test('net etiketleri', () {
    expect(netLabel(17000), '170,00 ₺ alacaklısın');
    expect(netLabel(-13000), '130,00 ₺ borçlusun');
    expect(netLabel(0), 'Hesabın kapalı');
  });

  testWidgets('grup ekranı benim borcumu ve kime ödeyeceğimi gösterir', (tester) async {
    await _openGroup(tester, FakeBalancesRepository(_balances));

    expect(find.text('130,00 ₺ borçlusun'), findsOneWidget);
    expect(find.text('Can kişisine öde'), findsOneWidget);
    // Ece'yle ilgili transfer beni ilgilendirmiyor → kartta yok
    expect(find.textContaining('Ece'), findsNothing);
  });

  testWidgets('tüm hesap ekranında sadeleştirilmiş ve asıl borçlar arasında geçiş',
      (tester) async {
    await _openGroup(tester, FakeBalancesRepository(_balances));
    await tester.tap(find.text('Grubun tüm hesabı'));
    await tester.pumpAndSettle();

    // Sadeleştirilmiş: 2 transfer
    expect(find.text('Sen → Can'), findsOneWidget);
    expect(find.text('Ece → Can'), findsOneWidget);
    expect(find.text('Sen → Ece'), findsNothing);

    await tester.tap(find.text('Asıl borçlar'));
    await tester.pumpAndSettle();
    expect(find.text('Sen → Can'), findsOneWidget);
    expect(find.text('Sen → Ece'), findsOneWidget);
    expect(find.text('Ece → Can'), findsOneWidget);
    expect(find.text('100,00 ₺'), findsOneWidget);

    // Kişi bazında bakiyeler
    expect(find.text('+170,00 ₺'), findsOneWidget);
    expect(find.text('−130,00 ₺'), findsOneWidget);
    expect(find.text('Ayşe (sen)'), findsOneWidget);
    // Ödeme yapan kişinin dökümünde ödemeler ayrı satırda
    expect(find.textContaining('Ödemeler: gönderdiği 10,00 ₺ · aldığı 0,00 ₺'), findsOneWidget);
    expect(find.textContaining('Harcamalar: ödediği 300,00 ₺'), findsOneWidget);
  });

  testWidgets('harcama eklenince bakiye yeniden yüklenir', (tester) async {
    final balances = FakeBalancesRepository();
    await _openGroup(tester, balances, expenses: FakeExpensesRepository());
    expect(find.text('Hesabın kapalı'), findsOneWidget);
    final before = balances.calls;

    balances.balances = const GroupBalances(
      myNetKurus: 500,
      members: [],
      simplified: [Transfer(debtor: _can, creditor: _me, amountKurus: 500)],
      pairwise: [],
    );
    await tester.tap(find.text('Harcama ekle'));
    await tester.pumpAndSettle();
    await tester.enterText(find.widgetWithText(TextField, 'Açıklama'), 'Ekmek');
    await tester.enterText(find.widgetWithText(TextField, 'Tutar'), '10');
    await tester.pump();
    await tester.tap(find.text('Kaydet · 10,00 ₺'));
    await tester.pumpAndSettle();

    expect(balances.calls, greaterThan(before));
    expect(find.text('5,00 ₺ alacaklısın'), findsOneWidget);
    expect(find.text('Can sana ödeyecek'), findsOneWidget);
  });
}
