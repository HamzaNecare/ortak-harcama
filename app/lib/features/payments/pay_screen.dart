import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:receipt_parser/receipt_parser.dart' show formatKurus;

import '../../core/api_client.dart';
import '../../core/money.dart';
import '../auth/auth_controller.dart';
import '../balances/balances.dart';
import 'payment_widgets.dart';
import 'payments_repository.dart';

/// Borç kapatma ödemesini başlatır (SİMÜLASYON).
///
/// Tutar, sunucudaki sadeleştirilmiş plandan gelir; kullanıcı yalnızca daha AZ ödemeyi
/// seçebilir (kısmi ödeme). Sunucu tutarı ayrıca kendisi doğrular.
class PayScreen extends ConsumerStatefulWidget {
  const PayScreen({super.key, required this.groupId, required this.toUserId});

  final String groupId;
  final String toUserId;

  @override
  ConsumerState<PayScreen> createState() => _PayScreenState();
}

class _PayScreenState extends ConsumerState<PayScreen> {
  final _amount = TextEditingController();
  bool _prefilled = false;
  bool _busy = false;
  String? _error;
  bool _lastWasNetworkError = false;

  /// Bu ekrandaki ödeme girişiminin idempotentlik anahtarı. Yalnızca tutar değişince
  /// (yani başka bir istek olunca) yenilenir; ağ hatasından sonra tekrar denemede AYNI
  /// anahtar gönderilir ki sunucuya ulaşmış bir istek ikinci ödeme açmasın.
  String? _key;

  @override
  void initState() {
    super.initState();
    _amount.addListener(() {
      _key = null;
      if (_error != null) setState(() => _error = null);
    });
  }

  @override
  void dispose() {
    _amount.dispose();
    super.dispose();
  }

  Future<void> _submit(int owed) async {
    final amount = parseUserAmount(_amount.text);
    if (amount == null || amount <= 0) {
      setState(() => _error = 'Geçerli bir tutar gir');
      return;
    }
    if (amount > owed) {
      setState(
        () =>
            _error = 'En fazla borcun kadar ödeyebilirsin (${formatTl(owed)})',
      );
      return;
    }
    final key = _key ??= newIdempotencyKey();
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final p = await ref
          .read(paymentsRepositoryProvider)
          .start(
            widget.groupId,
            toUserId: widget.toUserId,
            amountKurus: amount,
            idempotencyKey: key,
          );
      ref.invalidate(groupPaymentsProvider(widget.groupId));
      if (mounted) {
        context.pushReplacement('/groups/${widget.groupId}/payments/${p.id}');
      }
    } on ApiException catch (e) {
      if (!mounted) return;
      final pendingId = e.detail['payment_id'];
      if (e.statusCode == 409 && pendingId is String) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(e.message)));
        context.pushReplacement(
          '/groups/${widget.groupId}/payments/$pendingId',
        );
        return;
      }
      setState(() {
        _busy = false;
        _lastWasNetworkError = e.isNetworkError;
        _error = e.isNetworkError
            ? 'Bağlantı koptu. Ödeme sunucuya ulaşmış olabilir; "Tekrar dene" aynı '
                  'ödemeyi sürdürür, ikinci bir ödeme açılmaz.'
            : e.message;
      });
      if (!e.isNetworkError) _key = null; // sunucu reddetti: ödeme açılmadı
    }
  }

  @override
  Widget build(BuildContext context) {
    final balances = ref.watch(groupBalancesProvider(widget.groupId));
    final meId = ref.watch(authControllerProvider).value?.id;

    return Scaffold(
      appBar: AppBar(title: const Text('Borcunu öde')),
      body: Column(
        children: [
          const SimulationBanner(),
          Expanded(
            child: switch (balances) {
              AsyncValue(:final value?) => _form(context, value, meId),
              AsyncError(:final error) => Center(child: Text(error.toString())),
              _ => const Center(child: CircularProgressIndicator()),
            },
          ),
        ],
      ),
    );
  }

  Widget _form(BuildContext context, GroupBalances b, String? meId) {
    final theme = Theme.of(context);
    final transfer = b.simplified
        .where(
          (t) =>
              t.debtor.userId == meId && t.creditor.userId == widget.toUserId,
        )
        .firstOrNull;
    if (transfer == null) {
      return const Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Bu kişiye ödenecek borcun kalmadı.',
            textAlign: TextAlign.center,
          ),
        ),
      );
    }
    final owed = transfer.amountKurus;
    if (!_prefilled) {
      _prefilled = true;
      _amount.value = TextEditingValue(text: formatKurus(owed));
      _key = null;
    }

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: CircleAvatar(
              child: Text(transfer.creditor.name.characters.first),
            ),
            title: Text(transfer.creditor.name),
            subtitle: Text('Toplam borcun ${formatTl(owed)}'),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _amount,
          enabled: !_busy,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Ödenecek tutar',
            suffixText: '₺',
            helperText: 'Borcun tamamını ya da bir kısmını ödeyebilirsin.',
            errorText: _lastWasNetworkError ? null : _error,
            errorMaxLines: 3,
          ),
        ),
        if (_error != null && _lastWasNetworkError) ...[
          const SizedBox(height: 12),
          Card(
            margin: EdgeInsets.zero,
            color: theme.colorScheme.errorContainer,
            child: ListTile(
              leading: const Icon(Icons.wifi_off),
              title: Text(_error!),
            ),
          ),
        ],
        const SizedBox(height: 24),
        FilledButton.icon(
          onPressed: _busy ? null : () => _submit(owed),
          icon: _busy
              ? const SizedBox.square(
                  dimension: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Icon(
                  _lastWasNetworkError && _error != null
                      ? Icons.refresh
                      : Icons.account_balance,
                ),
          label: Text(
            _lastWasNetworkError && _error != null
                ? 'Tekrar dene'
                : 'Banka ile öde',
          ),
        ),
        const SizedBox(height: 12),
        Text(
          'Ödemeyi bankanda onayladığında borcun kapanır. Bu bir simülasyondur: '
          'bir sonraki ekran gerçek bir bankanın onay adımını taklit eder.',
          style: theme.textTheme.bodySmall,
        ),
      ],
    );
  }
}
