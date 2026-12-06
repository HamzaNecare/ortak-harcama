import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import '../../core/money.dart';
import '../auth/auth_controller.dart';
import '../balances/balances.dart';
import 'payment_widgets.dart';
import 'payments_repository.dart';

/// Tek bir ödemenin durumu. Ödeme bekliyorsa ve ödeyen bensem simüle banka onay
/// adımını gösterir. Bekleyen ödemenin durumu düzenli aralıklarla ve uygulama ön plana
/// döndüğünde sunucudan yeniden sorgulanır (sonuç bildirimi başka yoldan gelmiş olabilir).
class PaymentScreen extends ConsumerStatefulWidget {
  const PaymentScreen({
    super.key,
    required this.groupId,
    required this.paymentId,
  });

  final String groupId;
  final String paymentId;

  @override
  ConsumerState<PaymentScreen> createState() => _PaymentScreenState();
}

class _PaymentScreenState extends ConsumerState<PaymentScreen> {
  Timer? _poll;
  AppLifecycleListener? _lifecycle;
  bool _deciding = false;

  PaymentKey get _key => (groupId: widget.groupId, paymentId: widget.paymentId);

  @override
  void initState() {
    super.initState();
    final interval = ref.read(paymentPollIntervalProvider);
    if (interval != null) {
      _poll = Timer.periodic(interval, (_) => _refreshIfPending());
    }
    _lifecycle = AppLifecycleListener(onResume: _refreshIfPending);
  }

  @override
  void dispose() {
    _poll?.cancel();
    _lifecycle?.dispose();
    super.dispose();
  }

  void _refreshIfPending() {
    final current = ref.read(paymentProvider(_key)).value;
    if (current == null || current.status == PaymentStatus.pending) {
      ref.invalidate(paymentProvider(_key));
    } else {
      _poll?.cancel();
    }
  }

  Future<void> _decide(bool approve) async {
    setState(() => _deciding = true);
    try {
      await ref
          .read(paymentsRepositoryProvider)
          .bankDecision(widget.groupId, widget.paymentId, approve: approve);
      ref.invalidate(paymentProvider(_key));
    } on ApiException catch (e) {
      // Karar sunucuya ulaşmış olabilir; durumu yeniden sorgulamak güvenlidir.
      ref.invalidate(paymentProvider(_key));
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
      }
    } finally {
      if (mounted) setState(() => _deciding = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    // Bekleyen ödeme sonuçlanınca bakiyeler, harcama/ödeme listeleri tazelenir.
    ref.listen(paymentProvider(_key), (prev, next) {
      final before = prev?.value?.status;
      final after = next.value?.status;
      if (after != null && after != PaymentStatus.pending && before != after) {
        _poll?.cancel();
        refreshGroupMoney(ref, widget.groupId);
      }
    });

    final payment = ref.watch(paymentProvider(_key));
    final meId = ref.watch(authControllerProvider).value?.id;

    return Scaffold(
      appBar: AppBar(title: const Text('Ödeme')),
      body: Column(
        children: [
          const SimulationBanner(),
          Expanded(
            child: switch (payment) {
              AsyncValue(:final value?) => RefreshIndicator(
                onRefresh: () => ref.refresh(paymentProvider(_key).future),
                child: _body(context, value, meId),
              ),
              AsyncError(:final error) => Center(child: Text(error.toString())),
              _ => const Center(child: CircularProgressIndicator()),
            },
          ),
        ],
      ),
    );
  }

  Widget _body(BuildContext context, Payment p, String? meId) {
    final theme = Theme.of(context);
    final iAmDebtor = p.debtor.userId == meId;
    final debtor = iAmDebtor ? 'Sen' : p.debtor.name;
    final creditor = p.creditor.userId == meId ? 'Sen' : p.creditor.name;

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                formatTl(p.amountKurus),
                style: theme.textTheme.headlineMedium,
              ),
            ),
            PaymentStatusChip(status: p.status),
          ],
        ),
        const SizedBox(height: 4),
        Text('$debtor → $creditor', style: theme.textTheme.titleMedium),
        Text(
          '${formatDate(p.createdAt)} · ${p.providerRef ?? '—'}',
          style: theme.textTheme.bodySmall,
        ),
        const SizedBox(height: 24),
        ...switch (p.status) {
          PaymentStatus.pending when iAmDebtor => [
            _SimulatedBankPanel(payment: p, busy: _deciding, onDecide: _decide),
          ],
          PaymentStatus.pending => [
            const ListTile(
              leading: SizedBox.square(
                dimension: 24,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              title: Text('Ödeyenin bankasından onay bekleniyor'),
            ),
          ],
          PaymentStatus.succeeded => [
            ListTile(
              leading: Icon(
                Icons.check_circle,
                color: theme.colorScheme.primary,
                size: 36,
              ),
              title: const Text('Ödeme tamamlandı'),
              subtitle: Text(
                iAmDebtor
                    ? '${p.creditor.name} kişisine olan borcundan ${formatTl(p.amountKurus)} kapandı.'
                    : 'Bakiyeler güncellendi.',
              ),
            ),
          ],
          PaymentStatus.failed => [
            ListTile(
              leading: Icon(
                Icons.cancel,
                color: theme.colorScheme.error,
                size: 36,
              ),
              title: const Text('Ödeme gerçekleşmedi'),
              subtitle: Text(
                '${p.failureReason ?? 'Banka ödemeyi reddetti'}\n'
                'Borç açık kalmaya devam ediyor.',
              ),
              isThreeLine: true,
            ),
            if (iAmDebtor) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: () => context.pushReplacement(
                  '/groups/${widget.groupId}/pay/${p.creditor.userId}',
                ),
                icon: const Icon(Icons.refresh),
                label: const Text('Yeniden öde'),
              ),
            ],
          ],
        },
      ],
    );
  }
}

/// Gerçek bir sağlayıcıda bu adım kullanıcının KENDİ bankasının uygulamasında olur.
/// Burada aynı adımı taklit eden, açıkça simülasyon olarak işaretli bir panel gösterilir.
/// Herhangi bir gerçek bankanın adı, logosu ya da görünümü kullanılmaz.
class _SimulatedBankPanel extends StatelessWidget {
  const _SimulatedBankPanel({
    required this.payment,
    required this.busy,
    required this.onDecide,
  });

  final Payment payment;
  final bool busy;
  final ValueChanged<bool> onDecide;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: scheme.inverseSurface,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(Icons.account_balance, color: scheme.onInverseSurface),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(
                    'Simüle Banka',
                    style: theme.textTheme.titleMedium?.copyWith(
                      color: scheme.onInverseSurface,
                    ),
                  ),
                ),
                Text(
                  'TEST',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onInverseSurface,
                    letterSpacing: 2,
                  ),
                ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Ödeme onayı', style: theme.textTheme.titleMedium),
                const SizedBox(height: 8),
                _row(context, 'Alıcı', payment.creditor.name),
                _row(context, 'Tutar', formatTl(payment.amountKurus)),
                _row(context, 'Referans', payment.providerRef ?? '—'),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: busy ? null : () => onDecide(false),
                        child: const Text('Reddet'),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: FilledButton(
                        onPressed: busy ? null : () => onDecide(true),
                        child: const Text('Onayla'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _row(BuildContext context, String label, String value) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 2),
    child: Row(
      children: [
        SizedBox(
          width: 88,
          child: Text(label, style: Theme.of(context).textTheme.bodySmall),
        ),
        Expanded(child: Text(value)),
      ],
    ),
  );
}
