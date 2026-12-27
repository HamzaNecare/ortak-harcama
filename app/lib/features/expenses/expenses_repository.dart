import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import 'expense_models.dart';

class ExpensesRepository {
  ExpensesRepository(this._dio);

  final Dio _dio;

  Future<List<ExpenseSummary>> list(String groupId) => apiCall(() async {
        final r = await _dio.get<List<dynamic>>('/groups/$groupId/expenses');
        return [
          for (final e in r.data!) ExpenseSummary.fromJson(e as Map<String, dynamic>),
        ];
      });

  Future<ExpenseDetail> get(String groupId, String expenseId) => apiCall(() async {
        final r = await _dio.get<Map<String, dynamic>>(
          '/groups/$groupId/expenses/$expenseId',
        );
        return ExpenseDetail.fromJson(r.data!);
      });

  Future<ExpenseDetail> create(String groupId, NewExpense expense) => apiCall(() async {
        final r = await _dio.post<Map<String, dynamic>>(
          '/groups/$groupId/expenses',
          data: expense.toJson(),
        );
        return ExpenseDetail.fromJson(r.data!);
      });

  Future<ExpenseDetail> update(String groupId, String expenseId, NewExpense expense) =>
      apiCall(() async {
        final r = await _dio.put<Map<String, dynamic>>(
          '/groups/$groupId/expenses/$expenseId',
          data: expense.toJson(),
        );
        return ExpenseDetail.fromJson(r.data!);
      });

  Future<void> delete(String groupId, String expenseId) => apiCall(() async {
        await _dio.delete<void>('/groups/$groupId/expenses/$expenseId');
      });
}

final expensesRepositoryProvider = Provider<ExpensesRepository>(
  (ref) => ExpensesRepository(ref.watch(dioProvider)),
);

final groupExpensesProvider =
    FutureProvider.autoDispose.family<List<ExpenseSummary>, String>(
  (ref, groupId) => ref.watch(expensesRepositoryProvider).list(groupId),
);

typedef ExpenseKey = ({String groupId, String expenseId});

final expenseDetailProvider = FutureProvider.autoDispose.family<ExpenseDetail, ExpenseKey>(
  (ref, key) => ref.watch(expensesRepositoryProvider).get(key.groupId, key.expenseId),
);
