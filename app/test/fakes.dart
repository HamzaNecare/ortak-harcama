import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ortak_harcama/app.dart';
import 'package:ortak_harcama/core/api_client.dart';
import 'package:ortak_harcama/core/token_storage.dart';
import 'package:ortak_harcama/features/auth/auth_models.dart';
import 'package:ortak_harcama/features/auth/auth_repository.dart';
import 'package:ortak_harcama/features/balances/balances.dart';
import 'package:ortak_harcama/features/expenses/expense_models.dart';
import 'package:ortak_harcama/features/expenses/expenses_repository.dart';
import 'package:ortak_harcama/features/expenses/split.dart';
import 'package:ortak_harcama/features/groups/group_models.dart';
import 'package:ortak_harcama/features/groups/groups_repository.dart';
import 'package:ortak_harcama/features/receipts/receipt_ocr.dart';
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
  final _details = <ExpenseDetail>[];

  @override
  Future<ExpenseDetail> create(String groupId, NewExpense e) async {
    created.add(e);
    final Map<String, int> shares = switch (e.splitType) {
      SplitType.equal => splitEqual(e.amountKurus!, e.participants.keys.toList()),
      SplitType.ratio => splitRatio(e.amountKurus!, e.participants),
      SplitType.itemized => splitItemized(
          [for (final i in e.items) SplitItem(i.lineTotalKurus, {for (final p in i.people) p: 1})],
          discount: e.discountKurus,
          service: e.serviceKurus,
        ),
    };
    final me = PersonRef(userId: testUser.id, name: testUser.name);
    final d = ExpenseDetail(
      id: 'e${_details.length + 1}',
      groupId: groupId,
      title: e.title,
      splitType: e.splitType,
      totalKurus: shares.values.fold(0, (s, v) => s + v),
      discountKurus: e.discountKurus,
      serviceKurus: e.serviceKurus,
      payer: me,
      createdBy: me,
      createdAt: DateTime(2026, 11, 16),
      shares: [
        for (final s in shares.entries)
          ShareLine(person: PersonRef(userId: s.key, name: s.key), amountKurus: s.value),
      ],
      items: const [],
    );
    _details.add(d);
    return d;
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
            createdAt: d.createdAt,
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

/// Fiş metnini, her satırı ayrı bir OCR satırı olacak şekilde "okur".
class FakeReceiptOcr implements ReceiptOcr {
  FakeReceiptOcr(this.text, {this.fail = false});

  final String text;
  final bool fail;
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
          OcrLine(text: row, left: 0, top: i * 30.0, right: 300, bottom: i * 30.0 + 20),
      ],
    );
  }

  @override
  Future<void> dispose() async {}
}

/// Sahte depolarla uygulamanın tamamını kurar.
Widget testApp({
  String? token,
  FakeGroupsRepository? groups,
  FakeExpensesRepository? expenses,
  FakeBalancesRepository? balances,
  MemoryTokenStorage? storage,
  ReceiptOcr? ocr,
  String? pickedImage = '/tmp/fis.jpg',
}) {
  return ProviderScope(
    overrides: [
      tokenStorageProvider.overrideWithValue(storage ?? MemoryTokenStorage(token)),
      authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
      groupsRepositoryProvider.overrideWithValue(groups ?? FakeGroupsRepository()),
      expensesRepositoryProvider.overrideWithValue(expenses ?? FakeExpensesRepository()),
      balancesRepositoryProvider.overrideWithValue(balances ?? FakeBalancesRepository()),
      // Testlerde gerçek ML Kit yok; varsayılan olarak OCR kapalı (web gibi)
      receiptOcrProvider.overrideWithValue(ocr),
      pickReceiptImageProvider.overrideWithValue((_) async => pickedImage),
      backendHealthProvider.overrideWith(
        (ref) async => const BackendHealth(apiOk: true, databaseOk: true),
      ),
    ],
    child: const OrtakHarcamaApp(),
  );
}
