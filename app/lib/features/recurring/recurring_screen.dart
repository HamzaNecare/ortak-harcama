import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/money.dart';
import '../auth/auth_controller.dart';
import '../groups/group_models.dart';
import '../groups/groups_repository.dart';
import 'recurring.dart';

/// Grubun düzenli harcamaları: ne, ne kadar, sıradaki tarih ve durdurma.
class RecurringScreen extends ConsumerWidget {
  const RecurringScreen({super.key, required this.groupId});

  final String groupId;

  Future<void> _stop(BuildContext context, WidgetRef ref, RecurringExpense r) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Düzenli harcama durdurulsun mu?'),
        content: Text('"${r.title}" artık her ay eklenmeyecek. Önceden eklenenler silinmez.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Vazgeç')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Durdur')),
        ],
      ),
    );
    if (ok != true || !context.mounted) return;
    try {
      await ref.read(recurringRepositoryProvider).stop(groupId, r.id);
    } on ApiException catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(e.message)));
      }
    }
    ref.invalidate(groupRecurringProvider(groupId));
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final rules = ref.watch(groupRecurringProvider(groupId));
    final meId = ref.watch(authControllerProvider).value?.id;
    final isOwner = ref.watch(groupDetailProvider(groupId)).value?.members.any(
              (m) => m.userId == meId && m.role == MemberRole.owner,
            ) ??
        false;

    return Scaffold(
      appBar: AppBar(title: const Text('Düzenli harcamalar')),
      body: switch (rules) {
        AsyncData(:final value) when value.isEmpty => const _Empty(),
        AsyncData(:final value) => RefreshIndicator(
            onRefresh: () => ref.refresh(groupRecurringProvider(groupId).future),
            child: ListView.separated(
              itemCount: value.length,
              separatorBuilder: (_, _) => const Divider(height: 1),
              itemBuilder: (context, i) {
                final r = value[i];
                return ListTile(
                  leading: Tooltip(message: r.category.label, child: Icon(r.category.icon)),
                  title: Text('${r.title} · ${formatTl(r.amountKurus)}'),
                  subtitle: Text(
                    'Her ayın ${r.dayOfMonth}. günü, ${r.payer.name} öder\n'
                    'Sıradaki: ${formatDate(r.nextOn)} · '
                    '${r.myShareKurus > 0 ? 'senin payın ${formatTl(r.myShareKurus)}' : 'sana düşen yok'}',
                  ),
                  isThreeLine: true,
                  // Sunucu da denetler: yalnızca ekleyen kişi ya da grup kurucusu
                  trailing: isOwner || r.createdBy.userId == meId
                      ? IconButton(
                          tooltip: '${r.title} harcamasını durdur',
                          icon: const Icon(Icons.stop_circle_outlined),
                          onPressed: () => _stop(context, ref, r),
                        )
                      : null,
                );
              },
            ),
          ),
        AsyncError(:final error) => Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(error.toString(), textAlign: TextAlign.center),
                const SizedBox(height: 12),
                OutlinedButton(
                  onPressed: () => ref.invalidate(groupRecurringProvider(groupId)),
                  child: const Text('Tekrar dene'),
                ),
              ],
            ),
          ),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }
}

class _Empty extends StatelessWidget {
  const _Empty();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.all(32),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.event_repeat, size: 64, color: theme.colorScheme.outline),
            const SizedBox(height: 12),
            Text('Düzenli harcama yok', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            const Text(
              'Kira ya da internet gibi bir gideri eklerken "Her ay tekrarla" seçeneğini aç; '
              'sonraki aylarda kendiliğinden eklenir.',
              textAlign: TextAlign.center,
            ),
          ],
        ),
      ),
    );
  }
}
