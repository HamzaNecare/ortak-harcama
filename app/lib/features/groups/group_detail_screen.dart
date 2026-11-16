import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'group_models.dart';
import 'groups_repository.dart';

class GroupDetailScreen extends ConsumerWidget {
  const GroupDetailScreen({super.key, required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final detail = ref.watch(groupDetailProvider(groupId));

    return Scaffold(
      appBar: AppBar(title: Text(detail.value?.name ?? 'Grup')),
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
        _InviteCard(code: group.inviteCode),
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
        Text('Harcamalar', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        const Card(
          margin: EdgeInsets.zero,
          child: ListTile(
            leading: Icon(Icons.receipt_long_outlined),
            title: Text('Henüz harcama yok'),
            subtitle: Text('Harcama ekleme 3. haftada geliyor.'),
          ),
        ),
      ],
    );
  }
}

class _InviteCard extends StatelessWidget {
  const _InviteCard({required this.code});

  final String code;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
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
