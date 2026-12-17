import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/money.dart';
import '../balances/balance_widgets.dart';
import '../balances/balances.dart';
import '../expenses/expenses_repository.dart';
import '../receipts/receipt_import.dart';
import 'group_models.dart';
import 'groups_repository.dart';
import 'invite.dart';

class GroupDetailScreen extends ConsumerWidget {
  const GroupDetailScreen({super.key, required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(groupDetailProvider(groupId));

    return Scaffold(
      appBar: AppBar(
        title: Text(detail.value?.name ?? 'Grup'),
        actions: [
          if (detail.hasValue)
            IconButton(
              tooltip: 'Fişten ekle',
              icon: const Icon(Icons.document_scanner_outlined),
              onPressed: () => startReceiptImport(context, ref, groupId),
            ),
        ],
      ),
      body: switch (detail) {
        AsyncData(:final value) => RefreshIndicator(
            onRefresh: () => ref.refresh(groupDetailProvider(groupId).future),
            child: _DetailBody(group: value),
          ),
        AsyncError(:final error) => Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Text(error.toString(), textAlign: TextAlign.center),
            ),
          ),
        _ => const Center(child: CircularProgressIndicator()),
      },
      floatingActionButton: detail.hasValue
          ? FloatingActionButton.extended(
              onPressed: () async {
                final added = await context.push<bool>('/groups/$groupId/expenses/new');
                if (added == true) refreshGroupMoney(ref, groupId);
              },
              icon: const Icon(Icons.add),
              label: const Text('Harcama ekle'),
            )
          : null,
    );
  }
}

class _DetailBody extends StatelessWidget {
  const _DetailBody({required this.group});

  final GroupDetail group;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        MyBalanceCard(groupId: group.id),
        const SizedBox(height: 16),
        _InviteCard(groupName: group.name, code: group.inviteCode),
        const SizedBox(height: 24),
        Text('Üyeler (${group.members.length})', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        Card(
          margin: EdgeInsets.zero,
          child: Column(
            children: [
              for (final m in group.members)
                ListTile(
                  leading: CircleAvatar(child: Text(m.name.characters.first.toUpperCase())),
                  title: Text(m.name),
                  trailing: m.role == MemberRole.owner
                      ? const Chip(label: Text('Kurucu'), visualDensity: VisualDensity.compact)
                      : null,
                ),
            ],
          ),
        ),
        const SizedBox(height: 24),
        Row(
          children: [
            Expanded(child: Text('Harcamalar', style: theme.textTheme.titleMedium)),
            TextButton.icon(
              onPressed: () => context.push('/groups/${group.id}/summary'),
              icon: const Icon(Icons.bar_chart),
              label: const Text('Özet'),
            ),
            TextButton.icon(
              onPressed: () => context.push('/groups/${group.id}/recurring'),
              icon: const Icon(Icons.event_repeat),
              label: const Text('Düzenli'),
            ),
          ],
        ),
        const SizedBox(height: 8),
        _ExpensesSection(groupId: group.id),
        const SizedBox(height: 80), // FAB için boşluk
      ],
    );
  }
}

class _ExpensesSection extends ConsumerWidget {
  const _ExpensesSection({required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final expenses = ref.watch(groupExpensesProvider(groupId));
    return Card(
      margin: EdgeInsets.zero,
      child: switch (expenses) {
        AsyncData(:final value) when value.isEmpty => const ListTile(
            leading: Icon(Icons.receipt_long_outlined),
            title: Text('Henüz harcama yok'),
            subtitle: Text('Aşağıdaki "Harcama ekle" ile ilk harcamayı gir.'),
          ),
        AsyncData(:final value) => Column(
            children: [
              for (final e in value)
                ListTile(
                  leading: Tooltip(message: e.category.label, child: Icon(e.category.icon)),
                  title: e.recurring
                      ? Row(
                          children: [
                            Flexible(child: Text(e.title)),
                            const SizedBox(width: 6),
                            const Icon(
                              Icons.event_repeat,
                              size: 16,
                              semanticLabel: 'Düzenli harcama',
                            ),
                          ],
                        )
                      : Text(e.title),
                  subtitle: Text(
                    '${e.payer.name} ödedi · '
                    '${e.myShareKurus > 0 ? 'senin payın ${formatTl(e.myShareKurus)}' : 'sana düşen yok'}',
                  ),
                  trailing: Text(formatTl(e.totalKurus), style: Theme.of(context).textTheme.bodyLarge),
                  onTap: () async {
                    final deleted =
                        await context.push<bool>('/groups/$groupId/expenses/${e.id}');
                    if (deleted == true) refreshGroupMoney(ref, groupId);
                  },
                ),
            ],
          ),
        AsyncError(:final error) => ListTile(
            leading: const Icon(Icons.error_outline),
            title: Text(error.toString()),
            trailing: IconButton(
              tooltip: 'Tekrar dene',
              icon: const Icon(Icons.refresh),
              onPressed: () => ref.invalidate(groupExpensesProvider(groupId)),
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

class _InviteCard extends ConsumerWidget {
  const _InviteCard({required this.groupName, required this.code});

  final String groupName;
  final String code;

  void _showQr(BuildContext context, String data, {required bool isLink}) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('"$groupName" grubuna davet', textAlign: TextAlign.center),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Koyu temada da okunabilsin diye her zaman beyaz zemin üstünde siyah
              Container(
                width: 240,
                height: 240,
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: QrImageView(
                  data: data,
                  padding: EdgeInsets.zero,
                  errorCorrectionLevel: QrErrorCorrectLevel.M,
                  semanticsLabel: 'Davet karekodu, kod $code',
                ),
              ),
              const SizedBox(height: 12),
              SelectableText(
                code,
                style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                      fontFamily: 'monospace',
                      letterSpacing: 3,
                    ),
              ),
              const SizedBox(height: 8),
              Text(
                isLink
                    ? 'Arkadaşın telefonunun kamerasıyla okutsun; katılma sayfası açılır.'
                    : 'Arkadaşın uygulamada "Gruba katıl"a dokunup karekodu okutsun.',
                textAlign: TextAlign.center,
              ),
            ],
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final webAppUrl = ref.watch(webAppUrlProvider);
    return Card(
      margin: EdgeInsets.zero,
      color: theme.colorScheme.primaryContainer,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Davet kodu', style: theme.textTheme.labelLarge),
                  const SizedBox(height: 4),
                  SelectableText(
                    code,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontFamily: 'monospace',
                      letterSpacing: 3,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text('Arkadaşların bu kodla gruba katılabilir.'),
                ],
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'Karekodu göster',
              icon: const Icon(Icons.qr_code_2),
              onPressed: () => _showQr(
                context,
                inviteQrData(code, webAppUrl: webAppUrl),
                isLink: webAppUrl != null,
              ),
            ),
            const SizedBox(width: 4),
            IconButton.filledTonal(
              tooltip: 'Kodu kopyala',
              icon: const Icon(Icons.copy),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: code));
                if (!context.mounted) return;
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(const SnackBar(content: Text('Davet kodu kopyalandı')));
              },
            ),
          ],
        ),
      ),
    );
  }
}
