import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../expenses/category.dart';

/// Bir tutarın iki görünümü: grubun toplamı ve bunun içinde benim payım.
class Amounts {
  const Amounts({required this.totalKurus, required this.myShareKurus});

  final int totalKurus;
  final int myShareKurus;

  int of({required bool mine}) => mine ? myShareKurus : totalKurus;

  factory Amounts.fromJson(Map<String, dynamic> j) =>
      Amounts(totalKurus: j['total_kurus'] as int, myShareKurus: j['my_share_kurus'] as int);
}

class GroupSpending {
  const GroupSpending({
    required this.month,
    required this.amounts,
    required this.expenseCount,
    required this.byCategory,
    required this.byMonth,
  });

  /// "2026-12"
  final String month;
  final Amounts amounts;
  final int expenseCount;
  final Map<ExpenseCategory, Amounts> byCategory;

  /// Eskiden yeniye; son eleman içinde bulunulan ay.
  final Map<String, Amounts> byMonth;

  factory GroupSpending.fromJson(Map<String, dynamic> j) => GroupSpending(
    month: j['month'] as String,
    amounts: Amounts.fromJson(j),
    expenseCount: j['expense_count'] as int,
    byCategory: {
      for (final c in (j['by_category'] as List).cast<Map<String, dynamic>>())
        ExpenseCategory.fromApi(c['category'] as String): Amounts.fromJson(c),
    },
    byMonth: {
      for (final m in (j['by_month'] as List).cast<Map<String, dynamic>>())
        m['month'] as String: Amounts.fromJson(m),
    },
  );
}

/// Bu haftanın tahmini (sunucu: app/api/forecast.py). Herkes yalnızca kendi payının ve
/// grubun toplamının tahminini görür.
class WeekForecast {
  const WeekForecast({
    required this.weekStart,
    required this.weekEnd,
    required this.historyWeeks,
    required this.available,
    required this.weeksUntilAvailable,
    required this.predictedKurus,
    required this.spentSoFarKurus,
    required this.recurringKurus,
    required this.usualKurus,
    required this.groupPredictedKurus,
    required this.groupSpentSoFarKurus,
    required this.membersWithoutForecast,
  });

  final DateTime weekStart;
  final DateTime weekEnd;
  final int historyWeeks;

  /// Benim payım. Geçmişim yetmiyorsa [available] false, tahminler null.
  final bool available;
  final int weeksUntilAvailable;
  final int? predictedKurus;
  final int spentSoFarKurus;

  /// Bu haftaki düzenli giderlerdeki payım; tahmine dahildir.
  final int recurringKurus;

  /// Son haftalardaki ortalama (düzenli giderler hariç), karşılaştırma için.
  final int? usualKurus;

  final int groupPredictedKurus;
  final int groupSpentSoFarKurus;
  final int membersWithoutForecast;

  factory WeekForecast.fromJson(Map<String, dynamic> j) {
    final me = j['me'] as Map<String, dynamic>;
    final group = j['group'] as Map<String, dynamic>;
    return WeekForecast(
      weekStart: DateTime.parse(j['week_start'] as String),
      weekEnd: DateTime.parse(j['week_end'] as String),
      historyWeeks: j['history_weeks'] as int,
      available: me['available'] as bool,
      weeksUntilAvailable: me['weeks_until_available'] as int,
      predictedKurus: me['predicted_kurus'] as int?,
      spentSoFarKurus: me['spent_so_far_kurus'] as int,
      recurringKurus: me['recurring_kurus'] as int,
      usualKurus: me['usual_kurus'] as int?,
      groupPredictedKurus: group['predicted_kurus'] as int,
      groupSpentSoFarKurus: group['spent_so_far_kurus'] as int,
      membersWithoutForecast: group['members_without_forecast'] as int,
    );
  }
}

class SummaryRepository {
  SummaryRepository(this._dio);

  final Dio _dio;

  /// [month] boşsa içinde bulunulan ay.
  Future<GroupSpending> get(String groupId, {String? month}) => apiCall(() async {
    final r = await _dio.get<Map<String, dynamic>>(
      '/groups/$groupId/summary',
      queryParameters: {'month': ?month},
    );
    return GroupSpending.fromJson(r.data!);
  });

  Future<WeekForecast> forecast(String groupId) => apiCall(() async {
    final r = await _dio.get<Map<String, dynamic>>('/groups/$groupId/forecast');
    return WeekForecast.fromJson(r.data!);
  });
}

final summaryRepositoryProvider = Provider<SummaryRepository>(
  (ref) => SummaryRepository(ref.watch(dioProvider)),
);

typedef SpendingKey = ({String groupId, String? month});

final groupSpendingProvider = FutureProvider.autoDispose.family<GroupSpending, SpendingKey>(
  (ref, key) => ref.watch(summaryRepositoryProvider).get(key.groupId, month: key.month),
);

final weekForecastProvider = FutureProvider.autoDispose.family<WeekForecast, String>(
  (ref, groupId) => ref.watch(summaryRepositoryProvider).forecast(groupId),
);
