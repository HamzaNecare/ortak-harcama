import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../auth/auth_controller.dart';
import 'group_models.dart';

class GroupsRepository {
  GroupsRepository(this._dio);

  final Dio _dio;

  Future<List<GroupSummary>> list() => apiCall(() async {
        final r = await _dio.get<List<dynamic>>('/groups');
        return r.data!
            .map((g) => GroupSummary.fromJson(g as Map<String, dynamic>))
            .toList();
      });

  Future<GroupDetail> get(String id) => apiCall(() async {
        final r = await _dio.get<Map<String, dynamic>>('/groups/$id');
        return GroupDetail.fromJson(r.data!);
      });

  Future<GroupDetail> create(String name) => apiCall(() async {
        final r = await _dio.post<Map<String, dynamic>>('/groups', data: {'name': name});
        return GroupDetail.fromJson(r.data!);
      });

  Future<GroupDetail> join(String inviteCode) => apiCall(() async {
        final r = await _dio.post<Map<String, dynamic>>(
          '/groups/join',
          data: {'invite_code': inviteCode},
        );
        return GroupDetail.fromJson(r.data!);
      });
}

final groupsRepositoryProvider = Provider<GroupsRepository>(
  (ref) => GroupsRepository(ref.watch(dioProvider)),
);

/// Kullanıcının grupları. Oturum açan kişi değişince yeniden yüklenir.
final groupsProvider = FutureProvider<List<GroupSummary>>((ref) {
  ref.watch(authControllerProvider.select((s) => s.value?.id));
  return ref.watch(groupsRepositoryProvider).list();
});

/// Ekrandan çıkılınca önbellek atılır; grup her açılışta güncel üyelerle yüklenir.
final groupDetailProvider = FutureProvider.autoDispose.family<GroupDetail, String>(
  (ref, id) => ref.watch(groupsRepositoryProvider).get(id),
);
