import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../expenses/category.dart';
import '../expenses/expense_models.dart';

/// Bugün ya da bugünden sonraki ilk [day]. gün; kısa aylarda ayın son günü.
/// Sunucudaki `first_due` ile aynı kural (yalnızca formdaki bilgi metni için).
DateTime firstDue(int day, DateTime today) {
  DateTime onDay(int year, int month) {
    final last = DateTime(year, month + 1, 0).day;
    return DateTime(year, month, day < last ? day : last);
  }

  final thisMonth = onDay(today.year, today.month);
  final start = DateTime(today.year, today.month, today.day);
  return thisMonth.isBefore(start) ? onDay(today.year, today.month + 1) : thisMonth;
}

/// Her ay kendiliğinden eklenen harcama.
class RecurringExpense {
  const RecurringExpense({
    required this.id,
    required this.title,
    required this.category,
    required this.amountKurus,
    required this.myShareKurus,
    required this.payer,
    required this.createdBy,
    required this.dayOfMonth,
    required this.nextOn,
  });

  final String id;
  final String title;
  final ExpenseCategory category;
  final int amountKurus;
  final int myShareKurus;
  final PersonRef payer;
  final PersonRef createdBy;
  final int dayOfMonth;
  final DateTime nextOn;

  factory RecurringExpense.fromJson(Map<String, dynamic> j) => RecurringExpense(
        id: j['id'] as String,
        title: j['title'] as String,
        category: ExpenseCategory.fromApi(j['category'] as String?),
        amountKurus: j['amount_kurus'] as int,
        myShareKurus: j['my_share_kurus'] as int,
        payer: PersonRef.fromJson(j['payer'] as Map<String, dynamic>),
        createdBy: PersonRef.fromJson(j['created_by'] as Map<String, dynamic>),
        dayOfMonth: j['day_of_month'] as int,
        nextOn: DateTime.parse(j['next_on'] as String),
      );
}

class RecurringRepository {
  RecurringRepository(this._dio);

  final Dio _dio;

  Future<List<RecurringExpense>> list(String groupId) => apiCall(() async {
        final r = await _dio.get<List<dynamic>>('/groups/$groupId/recurring');
        return [
          for (final e in r.data!) RecurringExpense.fromJson(e as Map<String, dynamic>),
        ];
      });

  /// [expense] eşit ya da oransal bölüşümlü olmalı; ürün bazında bölüşme düzenli olamaz.
  Future<void> create(String groupId, NewExpense expense, {required int dayOfMonth}) =>
      apiCall(() async {
        await _dio.post<void>(
          '/groups/$groupId/recurring',
          data: {...expense.toJson(), 'day_of_month': dayOfMonth},
        );
      });

  Future<void> stop(String groupId, String id) => apiCall(() async {
        await _dio.delete<void>('/groups/$groupId/recurring/$id');
      });
}

final recurringRepositoryProvider = Provider<RecurringRepository>(
  (ref) => RecurringRepository(ref.watch(dioProvider)),
);

final groupRecurringProvider = FutureProvider.autoDispose.family<List<RecurringExpense>, String>(
  (ref, groupId) => ref.watch(recurringRepositoryProvider).list(groupId),
);
