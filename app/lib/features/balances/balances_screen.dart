import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../auth/auth_controller.dart';
import '../payments/payment_widgets.dart';
import '../payments/payments_repository.dart';
import 'balance_widgets.dart';
import 'balances.dart';

enum _View { simplified, pairwise }

/// Grubun tüm hesabı: kim kime ne kadar ödeyecek + kişilerin bakiyeleri.
class BalancesScreen extends ConsumerStatefulWidget {
  const BalancesScreen({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<BalancesScreen> createState() => _BalancesScreenState();
}

class _BalancesScreenState extends ConsumerState<BalancesScreen> {
  _View _view = _View.simplified;

  @override
  Widget build(BuildContext context) {
    final balances = ref.watch(groupBalancesProvider(widget.groupId));
    final meId = ref.watch(authControllerProvider).value?.id;

    return Scaffold(
      appBar: AppBar(title: const Text('Grubun hesabı')),
      body: switch (balances) {
        AsyncData(:final value) => RefreshIndicator(
            onRefresh: () {
              ref.invalidate(groupPaymentsProvider(widget.groupId));
              return ref.refresh(groupBalancesProvider(widget.groupId).future);
            },
            child: _content(context, value, meId),
          ),
        AsyncError(:final error) => Center(child: Text(error.toString())),
        _ => const Center(child: CircularProgressIndicator()),
      },
    );
  }

  Widget _content(BuildContext context, GroupBalances b, String? meId) {
    final theme = Theme.of(context);
    String who(String userId, String name) => userId == meId ? 'Sen' : name;
    final transfers = _view == _View.simplified ? b.simplified : b.pairwise;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Text('Kim kime ne kadar ödeyecek?', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        SegmentedButton<_View>(
          segments: const [
            ButtonSegment(value: _View.simplified, label: Text('Sadeleştirilmiş')),
            ButtonSegment(value: _View.pairwise, label: Text('Asıl borçlar')),
          ],
          selected: {_view},
          onSelectionChanged: (s) => setState(() => _view = s.first),
        ),
        const SizedBox(height: 8),
        Text(
          _view == _View.simplified
              ? 'Borçları en az sayıda ödemeyle kapatan plan. Bu planda bazen '
                  'harcamayı paylaşmadığın birine ödeme yapman önerilebilir; '
                  'toplamda herkes aynı tutarı öder.'
              : 'Harcamalardan doğan borçlar, kişi çiftleri arasında karşılıklı '
                  'netleştirilmiş hâliyle.',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          child: transfers.isEmpty
              ? const ListTile(
                  leading: Icon(Icons.check_circle_outline),
                  title: Text('Herkesin hesabı kapalı'),
                )
              : Column(
                  children: [
                    for (final t in transfers)
                      ListTile(
                        leading: const Icon(Icons.east),
                        title: Text(
                          '${who(t.debtor.userId, t.debtor.name)} → '
                          '${who(t.creditor.userId, t.creditor.name)}',
                          style: t.debtor.userId == meId || t.creditor.userId == meId
                              ? const TextStyle(fontWeight: FontWeight.w600)
                              : null,
                        ),
                        subtitle: Text(formatTl(t.amountKurus)),
                        trailing: _view == _View.simplified && t.debtor.userId == meId
                            ? FilledButton.tonal(
                                onPressed: () => context.push(
                                  '/groups/${widget.groupId}/pay/${t.creditor.userId}',
                                ),
                                child: const Text('Öde'),
                              )
                            : null,
                      ),
                  ],
                ),
        ),
        const SizedBox(height: 24),
        Text('Kişi bazında', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (final m in b.members)
                ListTile(
                  title: Text(m.person.userId == meId ? '${m.person.name} (sen)' : m.person.name),
                  subtitle: Text([
                    'Harcamalar: ödediği ${formatTl(m.paidKurus)} · payı ${formatTl(m.shareKurus)}',
                    if (m.sentKurus > 0 || m.receivedKurus > 0)
                      'Ödemeler: gönderdiği ${formatTl(m.sentKurus)} · aldığı ${formatTl(m.receivedKurus)}',
                  ].join('\n')),
                  trailing: Text(
                    m.netKurus == 0
                        ? '0,00 ₺'
                        : '${m.netKurus > 0 ? '+' : '−'}${formatTl(m.netKurus.abs())}',
                    style: theme.textTheme.bodyLarge?.copyWith(
                      color: netColor(context, m.netKurus),
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(child: Text('Ödemeler', style: theme.textTheme.titleMedium)),
            Text('simülasyon', style: theme.textTheme.labelSmall),
          ],
        ),
        const SizedBox(height: 8),
        PaymentsSection(groupId: widget.groupId),
      ],
    );
  }
}
