import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../auth/auth_controller.dart';
import 'balances.dart';

/// "130,00 ₺ borçlusun" / "170,00 ₺ alacaklısın" / "Hesabın kapalı"
String netLabel(int netKurus) => switch (netKurus) {
      > 0 => '${formatTl(netKurus)} alacaklısın',
      < 0 => '${formatTl(-netKurus)} borçlusun',
      _ => 'Hesabın kapalı',
    };

Color netColor(BuildContext context, int netKurus) {
  final scheme = Theme.of(context).colorScheme;
  return netKurus > 0
      ? scheme.primary
      : netKurus < 0
          ? scheme.error
          : scheme.onSurfaceVariant;
}

/// Grup ekranının üstündeki özet: benim durumum ve beni ilgilendiren ödemeler.
class MyBalanceCard extends ConsumerWidget {
  const MyBalanceCard({super.key, required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final balances = ref.watch(groupBalancesProvider(groupId));
    final meId = ref.watch(authControllerProvider).value?.id;
    final theme = Theme.of(context);

    return Card(
      margin: EdgeInsets.zero,
      child: switch (balances) {
        AsyncData(:final value) => Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 8, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  netLabel(value.myNetKurus),
                  style: theme.textTheme.titleLarge?.copyWith(
                    color: netColor(context, value.myNetKurus),
                  ),
                ),
                const SizedBox(height: 4),
                for (final t in value.simplified)
                  if (t.debtor.userId == meId)
                    _line(context, Icons.arrow_upward, '${t.creditor.name} kişisine öde',
                        t.amountKurus,
                        action: FilledButton.tonal(
                          onPressed: () =>
                              context.push('/groups/$groupId/pay/${t.creditor.userId}'),
                          child: const Text('Öde'),
                        ))
                  else if (t.creditor.userId == meId)
                    _line(context, Icons.arrow_downward, '${t.debtor.name} sana ödeyecek',
                        t.amountKurus),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton(
                    onPressed: () => context.push('/groups/$groupId/balances'),
                    child: const Text('Grubun tüm hesabı'),
                  ),
                ),
              ],
            ),
          ),
        AsyncError(:final error) => ListTile(
            leading: const Icon(Icons.error_outline),
            title: Text(error.toString()),
            trailing: IconButton(
              tooltip: 'Tekrar dene',
              icon: const Icon(Icons.refresh),
              onPressed: () => ref.invalidate(groupBalancesProvider(groupId)),
            ),
          ),
        _ => const Padding(
            padding: EdgeInsets.all(24),
            child: Center(child: CircularProgressIndicator()),
          ),
      },
    );
  }

  Widget _line(BuildContext context, IconData icon, String text, int amount,
          {Widget? action}) =>
      Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Icon(icon, size: 18),
            const SizedBox(width: 8),
            Expanded(child: Text(text)),
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: Text(formatTl(amount), style: Theme.of(context).textTheme.bodyLarge),
            ),
            ?action,
          ],
        ),
      );
}
