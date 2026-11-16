import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:ortak_harcama/app.dart';
import 'package:ortak_harcama/core/api_client.dart';
import 'package:ortak_harcama/core/token_storage.dart';
import 'package:ortak_harcama/features/auth/auth_models.dart';
import 'package:ortak_harcama/features/auth/auth_repository.dart';
import 'package:ortak_harcama/features/groups/group_models.dart';
import 'package:ortak_harcama/features/groups/groups_repository.dart';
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

/// Sahte depolarla uygulamanın tamamını kurar.
Widget testApp({
  String? token,
  FakeGroupsRepository? groups,
  MemoryTokenStorage? storage,
}) {
  return ProviderScope(
    overrides: [
      tokenStorageProvider.overrideWithValue(storage ?? MemoryTokenStorage(token)),
      authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
      groupsRepositoryProvider.overrideWithValue(groups ?? FakeGroupsRepository()),
      backendHealthProvider.overrideWith(
        (ref) async => const BackendHealth(apiOk: true, databaseOk: true),
      ),
    ],
    child: const OrtakHarcamaApp(),
  );
}
