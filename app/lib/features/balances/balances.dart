import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../expenses/expense_models.dart';
import '../expenses/expenses_repository.dart';
import '../groups/groups_repository.dart';
import '../payments/payments_repository.dart';

class MemberBalance {
  const MemberBalance({
    required this.person,
    required this.paidKurus,
    required this.shareKurus,
    required this.netKurus,
    this.sentKurus = 0,
    this.receivedKurus = 0,
  });

  final PersonRef person;
  final int paidKurus;
  final int shareKurus;

  /// Borç kapatmak için gönderdiği / kendisine gelen başarılı ödemeler.
  final int sentKurus;
  final int receivedKurus;

  /// Pozitif: alacaklı, negatif: borçlu.
  final int netKurus;

  factory MemberBalance.fromJson(Map<String, dynamic> j) => MemberBalance(
        person: PersonRef.fromJson(j),
        paidKurus: j['paid_kurus'] as int,
        shareKurus: j['share_kurus'] as int,
        netKurus: j['net_kurus'] as int,
        sentKurus: j['sent_kurus'] as int? ?? 0,
        receivedKurus: j['received_kurus'] as int? ?? 0,
      );
}

class Transfer {
  const Transfer({required this.debtor, required this.creditor, required this.amountKurus});

  final PersonRef debtor;
  final PersonRef creditor;
  final int amountKurus;

  factory Transfer.fromJson(Map<String, dynamic> j) => Transfer(
        debtor: PersonRef.fromJson(j['debtor'] as Map<String, dynamic>),
        creditor: PersonRef.fromJson(j['creditor'] as Map<String, dynamic>),
        amountKurus: j['amount_kurus'] as int,
      );
}

class GroupBalances {
  const GroupBalances({
    required this.myNetKurus,
    required this.members,
    required this.simplified,
    required this.pairwise,
  });

  final int myNetKurus;
  final List<MemberBalance> members;

  /// Önerilen ödeme planı (en az sayıda transfer).
  final List<Transfer> simplified;

  /// Asıl borç ilişkileri (kişi çiftleri arasında netleştirilmiş).
  final List<Transfer> pairwise;

  factory GroupBalances.fromJson(Map<String, dynamic> j) => GroupBalances(
        myNetKurus: j['my_net_kurus'] as int,
        members: [
          for (final m in j['members'] as List) MemberBalance.fromJson(m as Map<String, dynamic>),
        ],
        simplified: [
          for (final t in j['simplified'] as List) Transfer.fromJson(t as Map<String, dynamic>),
        ],
        pairwise: [
          for (final t in j['pairwise'] as List) Transfer.fromJson(t as Map<String, dynamic>),
        ],
      );
}

class BalancesRepository {
  BalancesRepository(this._dio);

  final Dio _dio;

  Future<GroupBalances> get(String groupId) => apiCall(() async {
        final r = await _dio.get<Map<String, dynamic>>('/groups/$groupId/balances');
        return GroupBalances.fromJson(r.data!);
      });
}

final balancesRepositoryProvider = Provider<BalancesRepository>(
  (ref) => BalancesRepository(ref.watch(dioProvider)),
);

final groupBalancesProvider = FutureProvider.autoDispose.family<GroupBalances, String>(
  (ref, groupId) => ref.watch(balancesRepositoryProvider).get(groupId),
);

/// Bir gruptaki harcamalar ya da ödemeler değişince para ile ilgili tüm görünümleri
/// tazeler: harcama listesi, ödemeler, bakiyeler ve ana ekrandaki "alacaklı/borçlu" özeti.
void refreshGroupMoney(WidgetRef ref, String groupId) {
  ref.invalidate(groupExpensesProvider(groupId));
  ref.invalidate(groupPaymentsProvider(groupId));
  ref.invalidate(groupBalancesProvider(groupId));
  ref.invalidate(groupsProvider);
}
