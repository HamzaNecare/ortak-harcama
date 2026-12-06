import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import '../auth/auth_controller.dart';
import 'payments_repository.dart';

/// Her ödeme ekranının üstünde: gerçek para transferi yapılmadığını açıkça söyler
/// (6493 sayılı Kanun kapsamında lisanssız ödeme hizmeti sunulmaz).
class SimulationBanner extends StatelessWidget {
  const SimulationBanner({super.key});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      container: true,
      label: 'Simülasyon. Gerçek para transferi yapılmaz.',
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        color: scheme.tertiaryContainer,
        child: Row(
          children: [
            Icon(Icons.science_outlined, color: scheme.onTertiaryContainer),
            const SizedBox(width: 12),
            Expanded(
              child: ExcludeSemantics(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: 'SİMÜLASYON  ',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          letterSpacing: 1,
                          color: scheme.onTertiaryContainer,
                        ),
                      ),
                      TextSpan(
                        text: 'Gerçek para transferi yapılmaz.',
                        style: TextStyle(color: scheme.onTertiaryContainer),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class PaymentStatusChip extends StatelessWidget {
  const PaymentStatusChip({super.key, required this.status});

  final PaymentStatus status;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, bg, fg) = switch (status) {
      PaymentStatus.pending => (
        Icons.schedule,
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
      ),
      PaymentStatus.succeeded => (
        Icons.check_circle,
        scheme.primaryContainer,
        scheme.onPrimaryContainer,
      ),
      PaymentStatus.failed => (
        Icons.cancel,
        scheme.errorContainer,
        scheme.onErrorContainer,
      ),
    };
    return Chip(
      avatar: Icon(icon, size: 18, color: fg),
      label: Text(status.label, style: TextStyle(color: fg)),
      backgroundColor: bg,
      side: BorderSide.none,
      visualDensity: VisualDensity.compact,
    );
  }
}

/// Gruptaki ödemelerin geçmişi (en yenisi üstte).
class PaymentsSection extends ConsumerWidget {
  const PaymentsSection({super.key, required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final payments = ref.watch(groupPaymentsProvider(groupId));
    final meId = ref.watch(authControllerProvider).value?.id;
    String who(String userId, String name) => userId == meId ? 'Sen' : name;

    return Card(
      margin: EdgeInsets.zero,
      child: switch (payments) {
        AsyncData(:final value) when value.isEmpty => const ListTile(
          leading: Icon(Icons.payments_outlined),
          title: Text('Henüz ödeme yok'),
        ),
        AsyncData(:final value) => Column(
          children: [
            for (final p in value)
              ListTile(
                title: Text(
                  '${who(p.debtor.userId, p.debtor.name)} → '
                  '${who(p.creditor.userId, p.creditor.name)}',
                ),
                subtitle: Text(
                  '${formatTl(p.amountKurus)} · ${formatDate(p.createdAt)}',
                ),
                trailing: PaymentStatusChip(status: p.status),
                onTap: () => context.push('/groups/$groupId/payments/${p.id}'),
              ),
          ],
        ),
        AsyncError(:final error) => ListTile(
          leading: const Icon(Icons.error_outline),
          title: Text(error.toString()),
          trailing: IconButton(
            tooltip: 'Tekrar dene',
            icon: const Icon(Icons.refresh),
            onPressed: () => ref.invalidate(groupPaymentsProvider(groupId)),
          ),
        ),
        _ => const Padding(
          padding: EdgeInsets.all(16),
          child: Center(child: CircularProgressIndicator()),
        ),
      },
    );
  }
}
