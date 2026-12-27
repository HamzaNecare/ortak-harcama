import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ortak_harcama/features/balances/balances.dart';
import 'package:ortak_harcama/features/expenses/expense_models.dart';
import 'package:ortak_harcama/features/payments/payments_repository.dart';

import 'fakes.dart';

const _me = PersonRef(userId: 'u1', name: 'Ayşe');
const _can = PersonRef(userId: 'u2', name: 'Can');

/// Ayşe (ben) Can'a 130 TL borçlu.
GroupBalances _owes(int kurus) => GroupBalances(
  myNetKurus: -kurus,
  members: const [],
  simplified: [Transfer(debtor: _me, creditor: _can, amountKurus: kurus)],
  pairwise: const [],
);

typedef _World = ({
  FakeBalancesRepository balances,
  FakePaymentsRepository payments,
});

Future<_World> _openPay(WidgetTester tester) async {
  tester.view.physicalSize = const Size(900, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  final balances = FakeBalancesRepository(_owes(13000));
  final payments = FakePaymentsRepository(balances);
  await tester.pumpWidget(
    testApp(token: 'tok', balances: balances, payments: payments),
  );
  await tester.pumpAndSettle();
  await tester.tap(find.byTooltip('Gruba katıl'));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField), 'K7M2QX9P');
  await tester.tap(find.text('Katıl'));
  await tester.pumpAndSettle();
  await tester.tap(find.widgetWithText(FilledButton, 'Öde'));
  await tester.pumpAndSettle();
  return (balances: balances, payments: payments);
}

Future<void> _tapPay(
  WidgetTester tester, [
  String label = 'Banka ile öde',
]) async {
  await tester.tap(find.text(label));
  await tester.pumpAndSettle();
}

void main() {
  test(
    'idempotentlik anahtarı 32 onaltılık karakter ve her seferinde farklı',
    () {
      final a = newIdempotencyKey(), b = newIdempotencyKey();
      expect(a, matches(RegExp(r'^[0-9a-f]{32}$')));
      expect(a, isNot(b));
      expect(newIdempotencyKey(Random(1)), newIdempotencyKey(Random(1)));
    },
  );

  testWidgets('borcu öde → simüle bankada onayla → borç kapanır', (
    tester,
  ) async {
    final w = await _openPay(tester);

    // Ödeme ekranı simülasyon olduğunu açıkça söylüyor; tutar borçla dolu geliyor
    expect(find.textContaining('SİMÜLASYON'), findsOneWidget);
    expect(find.text('Toplam borcun 130,00 ₺'), findsOneWidget);
    expect(find.widgetWithText(TextField, '130,00'), findsOneWidget);

    await _tapPay(tester);
    expect(w.payments.payments.single.amountKurus, 13000);
    expect(find.text('Simüle Banka'), findsOneWidget);
    expect(find.text('Bekliyor'), findsOneWidget);
    expect(find.textContaining('SİMÜLASYON'), findsOneWidget);

    await tester.tap(find.text('Onayla'));
    await tester.pumpAndSettle();
    expect(find.text('Ödeme tamamlandı'), findsOneWidget);
    expect(find.text('Başarılı'), findsOneWidget);

    // Grup ekranına dönünce bakiye tazelenmiş
    await tester.tap(find.byTooltip('Geri'));
    await tester.pumpAndSettle();
    expect(find.text('Hesabın kapalı'), findsOneWidget);
    expect(find.text('Can kişisine öde'), findsNothing);
  });

  testWidgets('kısmi ödeme: borcun bir kısmı kapanır, fazlası reddedilir', (
    tester,
  ) async {
    final w = await _openPay(tester);

    await tester.enterText(find.byType(TextField), '200');
    await _tapPay(tester);
    expect(
      find.text('En fazla borcun kadar ödeyebilirsin (130,00 ₺)'),
      findsOneWidget,
    );
    expect(w.payments.payments, isEmpty);

    await tester.enterText(find.byType(TextField), '50');
    await _tapPay(tester);
    await tester.tap(find.text('Onayla'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Geri'));
    await tester.pumpAndSettle();
    expect(find.text('80,00 ₺ borçlusun'), findsOneWidget);
  });

  testWidgets(
    'yanıt kaybolursa "Tekrar dene" AYNI anahtarı gönderir: tek ödeme açılır',
    (tester) async {
      final w = await _openPay(tester);
      w.payments.dropNextResponse = true;

      await _tapPay(tester);
      expect(find.textContaining('ikinci bir ödeme açılmaz'), findsOneWidget);
      expect(
        w.payments.payments,
        hasLength(1),
      ); // sunucu işledi, istemci bilmiyor

      await _tapPay(tester, 'Tekrar dene');
      expect(w.payments.keysSent, hasLength(2));
      expect(w.payments.keysSent.toSet(), hasLength(1));
      expect(w.payments.payments, hasLength(1));
      expect(find.text('Simüle Banka'), findsOneWidget);
    },
  );

  testWidgets('tutar değişirse yeni girişim sayılır ve yeni anahtar üretilir', (
    tester,
  ) async {
    final w = await _openPay(tester);
    w.payments.dropNextResponse = true;
    await _tapPay(tester);

    // Kullanıcı vazgeçip farklı tutar girdi: farklı istek → farklı anahtar
    await tester.enterText(find.byType(TextField), '20');
    await tester.pump();
    await _tapPay(tester);
    expect(w.payments.keysSent.toSet(), hasLength(2));
    // İlk istek sunucuda bekliyordu → ikincisi 409 ile o ödemeye yönlendirilir
    expect(w.payments.payments, hasLength(1));
    expect(find.text('Simüle Banka'), findsOneWidget);
    expect(find.text('130,00 ₺'), findsWidgets);
  });

  testWidgets(
    'banka reddederse borç açık kalır, yeniden ödeme yeni anahtarla açılır',
    (tester) async {
      final w = await _openPay(tester);
      await _tapPay(tester);
      await tester.tap(find.text('Reddet'));
      await tester.pumpAndSettle();

      expect(find.text('Ödeme gerçekleşmedi'), findsOneWidget);
      expect(
        find.textContaining('Borç açık kalmaya devam ediyor'),
        findsOneWidget,
      );

      await tester.tap(find.text('Yeniden öde'));
      await tester.pumpAndSettle();
      await _tapPay(tester);
      expect(w.payments.payments, hasLength(2));
      expect(w.payments.keysSent.toSet(), hasLength(2));
      await tester.tap(find.text('Onayla'));
      await tester.pumpAndSettle();
      expect(find.text('Ödeme tamamlandı'), findsOneWidget);
    },
  );

  testWidgets('tüm hesap ekranında ödeme geçmişi durumlarıyla listelenir', (
    tester,
  ) async {
    final w = await _openPay(tester);
    await _tapPay(tester);
    await tester.tap(find.text('Reddet'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Geri'));
    await tester.pumpAndSettle();

    await tester.tap(find.text('Grubun tüm hesabı'));
    await tester.pumpAndSettle();
    await tester.scrollUntilVisible(find.text('Başarısız'), 200);
    expect(find.text('Sen → Can'), findsWidgets);
    expect(w.payments.payments.single.status, PaymentStatus.failed);

    await tester.tap(find.text('Başarısız'));
    await tester.pumpAndSettle();
    expect(find.text('Ödeme gerçekleşmedi'), findsOneWidget);
  });
}
