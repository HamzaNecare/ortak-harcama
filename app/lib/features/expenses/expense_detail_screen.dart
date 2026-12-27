import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/money.dart';
import '../auth/auth_controller.dart';
import '../balances/balances.dart';
import '../groups/group_models.dart';
import '../groups/groups_repository.dart';
import 'expense_models.dart';
import 'expenses_repository.dart';

class ExpenseDetailScreen extends ConsumerWidget {
  const ExpenseDetailScreen({super.key, required this.groupId, required this.expenseId});

  final String groupId;
  final String expenseId;

  /// Düzenle ve sil düğmeleri yalnızca izinliyse gösterilir (sunucu yine de kendisi denetler).
  bool _canChange(ExpenseDetail e, String? meId, GroupDetail? group) {
    if (meId == null) return false;
    if (e.createdBy.userId == meId) return true;
    return group?.members.any((m) => m.userId == meId && m.role == MemberRole.owner) ??
        false;
  }

  Future<void> _edit(BuildContext context, WidgetRef ref) async {
    final saved = await context.push<bool>('/groups/$groupId/expenses/$expenseId/edit');
    if (saved != true || !context.mounted) return;
    ref.invalidate(expenseDetailProvider((groupId: groupId, expenseId: expenseId)));
    refreshGroupMoney(ref, groupId); // alttaki grup ekranı da yenilensin
  }

  Future<void> _delete(BuildContext context, WidgetRef ref, ExpenseDetail e) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Harcama silinsin mi?'),
        content: Text('"${e.title}" (${formatTl(e.totalKurus)}) kalıcı olarak silinecek.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Sil')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(expensesRepositoryProvider).delete(groupId, expenseId);
      if (context.mounted) context.pop(true);
    } on ApiException catch (err) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(err.message)));
      }
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(expenseDetailProvider((groupId: groupId, expenseId: expenseId)));
    final meId = ref.watch(authControllerProvider).value?.id;
    final group = ref.watch(groupDetailProvider(groupId)).value;
    final expense = detail.value;

    return Scaffold(
      appBar: AppBar(
        title: Text(expense?.title ?? 'Harcama'),
        actions: [
          if (expense != null && _canChange(expense, meId, group)) ...[
            IconButton(
              tooltip: 'Harcamayı düzenle',
              icon: const Icon(Icons.edit_outlined),
              onPressed: () => _edit(context, ref),
            ),
            IconButton(
              tooltip: 'Harcamayı sil',
              icon: const Icon(Icons.delete_outline),
              onPressed: () => _delete(context, ref, expense),
            ),
          ],
        ],
      ),
      body: switch (detail) {
        AsyncData(:final value) => _Body(expense: value, meId: meId),
        AsyncError(:final error) => Center(child: Text(error.toString())),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _Body extends StatelessWidget {
  const _Body({required this.expense, required this.meId});

  final ExpenseDetail expense;
  final String? meId;

  String _who(PersonRef p) => p.userId == meId ? '${p.name} (sen)' : p.name;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final e = expense;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          margin: EdgeInsets.zero,
          color: theme.colorScheme.primaryContainer,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(formatTl(e.totalKurus), style: theme.textTheme.headlineMedium),
                const SizedBox(height: 4),
                Text('${_who(e.payer)} ödedi · ${e.splitType.label} bölüşüm'),
                Text(
                  '${formatDate(e.spentOn)} · ${e.category.label} · ekleyen: ${_who(e.createdBy)}',
                  style: theme.textTheme.bodySmall,
                ),
                if (e.recurring)
                  Text(
                    'Düzenli harcama: kendiliğinden eklendi',
                    style: theme.textTheme.bodySmall,
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 24),
        Text('Paylar', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (final s in e.shares)
                ListTile(
                  title: Text(_who(s.person)),
                  trailing: Text(formatTl(s.amountKurus), style: theme.textTheme.bodyLarge),
                ),
            ],
          ),
        ),
        if (e.items.isNotEmpty) ...[
          const SizedBox(height: 24),
          Text('Kalemler', style: theme.textTheme.titleMedium),
          const SizedBox(height: 8),
          Card(
            margin: EdgeInsets.zero,
            child: Column(
              children: [
                for (final i in e.items)
                  ListTile(
                    title: Text(i.qty == 1 ? i.name : '${i.name} × ${formatQty(i.qty)}'),
                    subtitle: Text(i.assignees.map(_who).join(', ')),
                    trailing: Text(formatTl(i.lineTotalKurus), style: theme.textTheme.bodyLarge),
                  ),
                if (e.discountKurus > 0)
                  ListTile(
                    title: const Text('İndirim'),
                    trailing: Text('−${formatTl(e.discountKurus)}', style: theme.textTheme.bodyLarge),
                  ),
                if (e.serviceKurus > 0)
                  ListTile(
                    title: const Text('Servis / bahşiş'),
                    trailing: Text(formatTl(e.serviceKurus), style: theme.textTheme.bodyLarge),
                  ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
