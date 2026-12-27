import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ortak_harcama/app.dart';
import 'package:ortak_harcama/core/api_client.dart';
import 'package:ortak_harcama/core/token_storage.dart';
import 'package:ortak_harcama/features/auth/auth_models.dart';
import 'package:ortak_harcama/features/auth/auth_repository.dart';
import 'package:ortak_harcama/features/balances/balances.dart';
import 'package:ortak_harcama/features/expenses/category.dart';
import 'package:ortak_harcama/features/expenses/expense_models.dart';
import 'package:ortak_harcama/features/expenses/expenses_repository.dart';
import 'package:ortak_harcama/features/expenses/split.dart';
import 'package:ortak_harcama/features/groups/group_models.dart';
import 'package:ortak_harcama/features/groups/groups_repository.dart';
import 'package:ortak_harcama/features/groups/invite.dart';
import 'package:ortak_harcama/features/payments/payments_repository.dart';
import 'package:ortak_harcama/features/receipts/receipt_ai.dart';
import 'package:ortak_harcama/features/receipts/receipt_ocr.dart';
import 'package:ortak_harcama/features/recurring/recurring.dart';
import 'package:ortak_harcama/features/summary/summary.dart';
import 'package:receipt_parser/receipt_parser.dart';
import 'package:ortak_harcama/features/system/health.dart';

const testUser = AppUser(id: 'u1', name: 'Ayşe', email: 'ayse@ornek.com');
const correctPassword = 'dogru-sifre';

class MemoryTokenStorage extends TokenStorage {
  MemoryTokenStorage([this.token]);

  String? token;

  @override
  Future<String?> read() async => token;
  @override
  Future<void> write(String token) async => this.token = token;
  @override
  Future<void> clear() async => token = null;
}

class FakeAuthRepository implements AuthRepository {
  @override
  Future<AuthResult> login(String email, String password) async {
    if (password != correctPassword) {
      throw ApiException('E-posta veya şifre hatalı', statusCode: 401);
    }
    return const AuthResult(token: 'tok', user: testUser);
  }

  @override
  Future<AuthResult> register(String name, String email, String password) async =>
      AuthResult(token: 'tok', user: AppUser(id: 'u1', name: name, email: email));

  @override
  Future<AppUser> me() async => testUser;
}

class FakeGroupsRepository implements GroupsRepository {
  final groups = <GroupDetail>[];

  /// Başka bir kullanıcının kurduğu, davet koduyla katılınabilecek grup.
  static const otherGroup = GroupDetail(
    id: 'g-ev',
    name: 'Ev',
    inviteCode: 'K7M2QX9P',
    members: [GroupMember(userId: 'u2', name: 'Can', role: MemberRole.owner)],
  );

  GroupDetail _withMe(GroupDetail g, MemberRole role) => GroupDetail(
        id: g.id,
        name: g.name,
        inviteCode: g.inviteCode,
        members: [
          ...g.members,
          GroupMember(userId: testUser.id, name: testUser.name, role: role),
        ],
      );

  @override
  Future<List<GroupSummary>> list() async => [
        for (final g in groups)
          GroupSummary(
            id: g.id,
            name: g.name,
            memberCount: g.members.length,
            myRole: g.members.firstWhere((m) => m.userId == testUser.id).role,
          ),
      ];

  @override
  Future<GroupDetail> get(String id) async => groups.firstWhere((g) => g.id == id);

  @override
  Future<GroupDetail> create(String name) async {
    final g = _withMe(
      GroupDetail(id: 'g${groups.length + 1}', name: name, inviteCode: 'ABCD2345', members: const []),
      MemberRole.owner,
    );
    groups.add(g);
    return g;
  }

  @override
  Future<GroupDetail> join(String inviteCode) async {
    if (inviteCode.toUpperCase() != otherGroup.inviteCode) {
      throw ApiException('Davet kodu geçersiz', statusCode: 404);
    }
    final g = _withMe(otherGroup, MemberRole.member);
    groups.add(g);
    return g;
  }
}

/// Sunucuya gidecek isteği kaydeder; payları gerçek sunucu gibi hesaplar.
class FakeExpensesRepository implements ExpensesRepository {
  final created = <NewExpense>[];
  final updated = <NewExpense>[];
  final _details = <ExpenseDetail>[];

  @override
  Future<ExpenseDetail> create(String groupId, NewExpense e) async {
    created.add(e);
    final d = _toDetail('e${_details.length + 1}', groupId, e, DateTime(2026, 11, 16));
    _details.add(d);
    return d;
  }

  @override
  Future<ExpenseDetail> update(String groupId, String expenseId, NewExpense e) async {
    updated.add(e);
    final i = _details.indexWhere((d) => d.id == expenseId);
    return _details[i] = _toDetail(expenseId, groupId, e, _details[i].spentOn);
  }

  static PersonRef _person(String id) =>
      PersonRef(userId: id, name: id == testUser.id ? testUser.name : 'Can');

  ExpenseDetail _toDetail(String id, String groupId, NewExpense e, DateTime defaultDay) {
    final Map<String, int> shares = switch (e.splitType) {
      SplitType.equal => splitEqual(e.amountKurus!, e.participants.keys.toList()),
      SplitType.ratio => splitRatio(e.amountKurus!, e.participants),
      SplitType.itemized => splitItemized(
          [for (final i in e.items) SplitItem(i.lineTotalKurus, {for (final p in i.people) p: 1})],
          discount: e.discountKurus,
          service: e.serviceKurus,
        ),
    };
    return ExpenseDetail(
      id: id,
      groupId: groupId,
      title: e.title,
      splitType: e.splitType,
      totalKurus: shares.values.fold(0, (s, v) => s + v),
      discountKurus: e.discountKurus,
      serviceKurus: e.serviceKurus,
      payer: _person(e.payerId),
      createdBy: _person(testUser.id),
      spentOn: e.spentOn ?? defaultDay,
      category: e.category,
      shares: [
        for (final s in shares.entries)
          ShareLine(person: _person(s.key), amountKurus: s.value),
      ],
      items: [
        for (final i in e.items)
          ExpenseItemLine(
            name: i.name,
            qty: i.qty,
            lineTotalKurus: i.lineTotalKurus,
            assignees: i.people.map(_person).toList(),
          ),
      ],
    );
  }

  @override
  Future<List<ExpenseSummary>> list(String groupId) async => [
        for (final d in _details.reversed)
          ExpenseSummary(
            id: d.id,
            title: d.title,
            splitType: d.splitType,
            totalKurus: d.totalKurus,
            payer: d.payer,
            myShareKurus: d.shares
                .where((s) => s.person.userId == testUser.id)
                .fold(0, (sum, s) => sum + s.amountKurus),
            spentOn: d.spentOn,
            category: d.category,
          ),
      ];

  @override
  Future<ExpenseDetail> get(String groupId, String expenseId) async =>
      _details.firstWhere((d) => d.id == expenseId);

  @override
  Future<void> delete(String groupId, String expenseId) async =>
      _details.removeWhere((d) => d.id == expenseId);
}

class FakeBalancesRepository implements BalancesRepository {
  FakeBalancesRepository([this.balances = const GroupBalances(
    myNetKurus: 0,
    members: [],
    simplified: [],
    pairwise: [],
  )]);

  GroupBalances balances;
  int calls = 0;

  @override
  Future<GroupBalances> get(String groupId) async {
    calls++;
    return balances;
  }
}

/// Aya göre hazır özet döndürür; istenen ayları kaydeder.
class FakeSummaryRepository implements SummaryRepository {
  FakeSummaryRepository(this.byMonth, {this.current = '2026-12', this.week, this.months});

  final Map<String, Map<ExpenseCategory, Amounts>> byMonth;
  final String current;
  final requested = <String?>[];

  /// Boşsa geçmişi yetmeyen yeni bir grubun haftası döner.
  final WeekForecast? week;
  final MonthsForecast? months;

  static const _noLong = LongForecast(
    available: false,
    monthsUntilAvailable: 12,
    months: {},
    next12Kurus: null,
    following12Kurus: null,
    last12Kurus: 0,
    backtestErrorPercent: null,
  );

  @override
  Future<MonthsForecast> monthsForecast(String groupId) async =>
      months ??
      const MonthsForecast(
        historyMonths: 12,
        me: _noLong,
        group: _noLong,
        membersWithoutForecast: 3,
      );

  @override
  Future<WeekForecast> forecast(String groupId) async =>
      week ??
      WeekForecast(
        weekStart: DateTime(2026, 12, 14),
        weekEnd: DateTime(2026, 12, 20),
        historyWeeks: 8,
        available: false,
        weeksUntilAvailable: 8,
        predictedKurus: null,
        spentSoFarKurus: 0,
        recurringKurus: 0,
        usualKurus: null,
        groupPredictedKurus: 0,
        groupSpentSoFarKurus: 0,
        membersWithoutForecast: 3,
      );

  static Amounts _sum(Iterable<Amounts> all) => Amounts(
        totalKurus: all.fold(0, (s, a) => s + a.totalKurus),
        myShareKurus: all.fold(0, (s, a) => s + a.myShareKurus),
      );

  @override
  Future<GroupSpending> get(String groupId, {String? month}) async {
    requested.add(month);
    final m = month ?? current;
    final categories = byMonth[m] ?? const {};
    return GroupSpending(
      month: m,
      amounts: _sum(categories.values),
      expenseCount: categories.length,
      byCategory: categories,
      byMonth: {for (final e in byMonth.entries) e.key: _sum(e.value.values)},
    );
  }
}

/// Kuralları saklar; sıradaki tarihi sunucu gibi hesaplar.
class FakeRecurringRepository implements RecurringRepository {
  final created = <NewExpense>[];
  final rules = <RecurringExpense>[];

  @override
  Future<List<RecurringExpense>> list(String groupId) async => List.of(rules);

  @override
  Future<void> create(String groupId, NewExpense expense, {required int dayOfMonth}) async {
    created.add(expense);
    const me = PersonRef(userId: 'u1', name: 'Ayşe');
    rules.add(
      RecurringExpense(
        id: 'r${rules.length + 1}',
        title: expense.title,
        category: expense.category,
        amountKurus: expense.amountKurus!,
        myShareKurus: splitRatio(expense.amountKurus!, expense.participants)['u1'] ?? 0,
        payer: me,
        createdBy: me,
        dayOfMonth: dayOfMonth,
        nextOn: firstDue(dayOfMonth, DateTime(2026, 12, 14)),
      ),
    );
  }

  @override
  Future<void> stop(String groupId, String id) async => rules.removeWhere((r) => r.id == id);
}

/// Sunucunun ödeme kurallarını taklit eder: kullanıcıya özel idempotentlik anahtarı,
/// bekleyen ödeme varken yenisine 409, banka onayıyla borcun kapanması.
class FakePaymentsRepository implements PaymentsRepository {
  FakePaymentsRepository(this.balances);

  final FakeBalancesRepository balances;
  final payments = <Payment>[];
  final keysSent = <String>[];
  final _idByKey = <String, String>{};

  /// Bir sonraki ödeme isteği sunucuda İŞLENİR ama yanıt istemciye ulaşmaz.
  bool dropNextResponse = false;

  @override
  Future<Payment> start(String groupId,
      {required String toUserId, required int amountKurus, required String idempotencyKey}) async {
    keysSent.add(idempotencyKey);
    final existingId = _idByKey[idempotencyKey];
    if (existingId != null) return payments.firstWhere((p) => p.id == existingId);
    final pending = payments.where((p) => p.status == PaymentStatus.pending).firstOrNull;
    if (pending != null) {
      throw ApiException('Sonucu beklenen bir ödemen var; önce onu tamamla',
          statusCode: 409, detail: {'payment_id': pending.id});
    }
    final t = balances.balances.simplified
        .firstWhere((t) => t.debtor.userId == testUser.id && t.creditor.userId == toUserId);
    final p = Payment(
      id: 'p${payments.length + 1}',
      groupId: groupId,
      debtor: t.debtor,
      creditor: t.creditor,
      amountKurus: amountKurus,
      status: PaymentStatus.pending,
      providerRef: 'SIM-${payments.length + 1}',
      createdAt: DateTime(2026, 11, 20),
    );
    payments.insert(0, p);
    _idByKey[idempotencyKey] = p.id;
    if (dropNextResponse) {
      dropNextResponse = false;
      throw ApiException('Sunucuya ulaşılamıyor. Bağlantını kontrol et.');
    }
    return p;
  }

  @override
  Future<Payment> get(String groupId, String paymentId) async =>
      payments.firstWhere((p) => p.id == paymentId);

  @override
  Future<List<Payment>> list(String groupId) async => List.of(payments);

  @override
  Future<Payment> bankDecision(String groupId, String paymentId, {required bool approve}) async {
    final i = payments.indexWhere((p) => p.id == paymentId);
    final p = payments[i];
    if (p.status != PaymentStatus.pending) return p;
    final done = payments[i] = Payment(
      id: p.id,
      groupId: p.groupId,
      debtor: p.debtor,
      creditor: p.creditor,
      amountKurus: p.amountKurus,
      status: approve ? PaymentStatus.succeeded : PaymentStatus.failed,
      failureReason: approve ? null : 'Banka ödemeyi reddetti',
      providerRef: p.providerRef,
      createdAt: p.createdAt,
    );
    if (approve) {
      // Sunucu gibi: başarılı ödeme sadeleştirilmiş plandaki borcu azaltır
      final b = balances.balances;
      final paid = p.amountKurus;
      balances.balances = GroupBalances(
        myNetKurus: b.myNetKurus + paid,
        members: b.members,
        simplified: [
          for (final t in b.simplified)
            if (t.debtor.userId != p.debtor.userId || t.creditor.userId != p.creditor.userId)
              t
            else if (t.amountKurus > paid)
              Transfer(debtor: t.debtor, creditor: t.creditor, amountKurus: t.amountKurus - paid),
        ],
        pairwise: b.pairwise,
      );
    }
    return done;
  }
}

/// Fiş metnini, her satırı ayrı bir OCR satırı olacak şekilde "okur".
class FakeReceiptOcr implements ReceiptOcr {
  FakeReceiptOcr(this.text, {this.fail = false, this.angle});

  final String text;
  final bool fail;
  final double? angle;
  final recognized = <String>[];

  @override
  Future<OcrResult> recognize(String imagePath, {bool deleteAfter = true}) async {
    recognized.add(imagePath);
    if (fail) throw Exception('kamera görüntüsü bozuk');
    final rows = text.trim().split('\n');
    return OcrResult(
      elapsedMs: 120,
      lines: [
        for (final (i, row) in rows.indexed)
          OcrLine(
            text: row,
            left: 0,
            top: i * 30.0,
            right: 300,
            bottom: i * 30.0 + 20,
            angle: angle,
          ),
      ],
    );
  }

  @override
  Future<void> dispose() async {}
}

/// Sunucudaki yapay zekâ okuyucusu; varsayılan olarak kapalı (anahtar tanımlı değil).
class FakeAiReceipts implements AiReceiptRepository {
  FakeAiReceipts({
    this.by = AiProvider.google,
    this.result,
    this.error,
    this.statusFails = false,
  });

  final AiProvider by;
  final ParsedReceipt? result;
  final ApiException? error;
  final bool statusFails;
  final sent = <Uint8List>[];
  final regions = <TextRegion?>[];

  @override
  Future<AiProvider> provider() async =>
      statusFails ? throw ApiException('Sunucuya ulaşılamıyor.') : by;

  @override
  Future<ParsedReceipt> read(Uint8List image, {TextRegion? region}) async {
    sent.add(image);
    regions.add(region);
    if (error != null) throw error!;
    return result!;
  }
}

final fakePhoto = Uint8List.fromList([1, 2, 3]);

/// Sahte depolarla uygulamanın tamamını kurar.
Widget testApp({
  String? token,
  FakeGroupsRepository? groups,
  FakeExpensesRepository? expenses,
  FakeBalancesRepository? balances,
  FakePaymentsRepository? payments,
  MemoryTokenStorage? storage,
  ReceiptOcr? ocr,
  FakeAiReceipts? ai,
  FakeSummaryRepository? summary,
  FakeRecurringRepository? recurring,
  String? webAppUrl,
  InviteScanner? scanner,
  String? pickedImage = '/tmp/fis.jpg',
}) {
  return ProviderScope(
    overrides: [
      tokenStorageProvider.overrideWithValue(storage ?? MemoryTokenStorage(token)),
      authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
      groupsRepositoryProvider.overrideWithValue(groups ?? FakeGroupsRepository()),
      expensesRepositoryProvider.overrideWithValue(expenses ?? FakeExpensesRepository()),
      balancesRepositoryProvider.overrideWithValue(balances ?? FakeBalancesRepository()),
      paymentsRepositoryProvider.overrideWithValue(
        payments ?? FakePaymentsRepository(balances ?? FakeBalancesRepository()),
      ),
      summaryRepositoryProvider.overrideWithValue(summary ?? FakeSummaryRepository({})),
      recurringRepositoryProvider.overrideWithValue(recurring ?? FakeRecurringRepository()),
      webAppUrlProvider.overrideWithValue(webAppUrl),
      inviteScannerProvider.overrideWithValue(scanner),
      // Testlerde bekleyen ödeme için arka planda zamanlayıcı çalışmasın
      paymentPollIntervalProvider.overrideWithValue(null),
      // Testlerde gerçek ML Kit yok; varsayılan olarak OCR kapalı (web gibi)
      receiptOcrProvider.overrideWithValue(ocr),
      pickReceiptImageProvider.overrideWithValue((_) async {
        if (pickedImage == brokenImage) throw Exception('no_valid_image_uri');
        return pickedImage;
      }),
      aiReceiptRepositoryProvider.overrideWithValue(ai ?? FakeAiReceipts(by: AiProvider.none)),
      readReceiptImageProvider.overrideWithValue((_) async => fakePhoto),
      backendHealthProvider.overrideWith(
        (ref) async => const BackendHealth(apiOk: true, databaseOk: true),
      ),
    ],
    child: const OrtakHarcamaApp(),
  );
}

/// `pickedImage` olarak verilirse fotoğraf seçimi hata verir (ör. silinmiş fotoğraf).
const brokenImage = '!bozuk';
