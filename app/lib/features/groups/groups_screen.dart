import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../widgets/text_prompt_dialog.dart';
import '../auth/auth_controller.dart';
import '../balances/balance_widgets.dart';
import '../system/health.dart';
import 'group_models.dart';
import 'groups_repository.dart';
import 'invite.dart';

/// Ana ekran: kullanıcının grupları.
class GroupsScreen extends ConsumerWidget {
  const GroupsScreen({super.key});

  Future<void> _createGroup(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(groupsRepositoryProvider);
    final group = await showTextPrompt(
      context,
      title: 'Yeni grup',
      label: 'Grup adı',
      hint: 'ör. Ev Arkadaşları, Kapadokya Gezisi',
      action: 'Oluştur',
      onSubmit: repo.create,
    );
    if (group == null || !context.mounted) return;
    ref.invalidate(groupsProvider);
    context.push('/groups/${group.id}');
  }

  Future<void> _joinGroup(BuildContext context, WidgetRef ref) async {
    final repo = ref.read(groupsRepositoryProvider);
    final scanner = ref.read(inviteScannerProvider);
    final group = await showTextPrompt(
      context,
      title: 'Gruba katıl',
      helper: scanner == null
          ? 'Karekodla katılmak için onu telefonunun kamerasıyla okut.'
          : null,
      scan: scanner == null
          ? null
          : (icon: Icons.qr_code_scanner, tooltip: 'Karekodu okut', run: scanner),
      label: 'Davet kodu',
      hint: 'ör. K7M2QX9P',
      action: 'Katıl',
      capitalization: TextCapitalization.characters,
      onSubmit: repo.join,
    );
    if (group == null || !context.mounted) return;
    ref.invalidate(groupsProvider);
    context.push('/groups/${group.id}');
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final groups = ref.watch(groupsProvider);
    final user = ref.watch(authControllerProvider).value;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Gruplarım'),
        actions: [
          IconButton(
            tooltip: 'Gruba katıl',
            icon: const Icon(Icons.group_add_outlined),
            onPressed: () => _joinGroup(context, ref),
          ),
          PopupMenuButton<String>(
            tooltip: 'Hesap',
            icon: const Icon(Icons.account_circle_outlined),
            itemBuilder: (_) => [
              PopupMenuItem(
                enabled: false,
                child: Text(user == null ? '' : '${user.name}\n${user.email}'),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(value: 'logout', child: Text('Çıkış yap')),
            ],
            onSelected: (v) {
              if (v == 'logout') ref.read(authControllerProvider.notifier).logout();
            },
          ),
        ],
      ),
      body: Column(
        children: [
          const _ConnectionWarning(),
          Expanded(
            child: RefreshIndicator(
              onRefresh: () => ref.refresh(groupsProvider.future),
              child: switch (groups) {
                AsyncData(:final value) when value.isEmpty => const _EmptyState(),
                AsyncData(:final value) => _GroupList(groups: value),
                AsyncError(:final error) => _ErrorState(
                    message: error.toString(),
                    onRetry: () => ref.invalidate(groupsProvider),
                  ),
                _ => const Center(child: CircularProgressIndicator()),
              },
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _createGroup(context, ref),
        icon: const Icon(Icons.add),
        label: const Text('Grup oluştur'),
      ),
    );
  }
}

class _GroupList extends StatelessWidget {
  const _GroupList({required this.groups});

  final List<GroupSummary> groups;

  @override
  Widget build(BuildContext context) {
    return ListView.separated(
      padding: const EdgeInsets.only(bottom: 96),
      itemCount: groups.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, i) {
        final g = groups[i];
        return ListTile(
          leading: CircleAvatar(child: Text(g.name.characters.first.toUpperCase())),
          title: Text(g.name),
          subtitle: Text(
            g.myNetKurus == 0
                ? '${g.memberCount} üye'
                : '${g.memberCount} üye · ${netLabel(g.myNetKurus)}',
          ),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => context.push('/groups/${g.id}'),
        );
      },
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    // RefreshIndicator'ın çalışması için kaydırılabilir olmalı
    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        const SizedBox(height: 48),
        Icon(Icons.groups_outlined, size: 72, color: theme.colorScheme.outline),
        const SizedBox(height: 12),
        Text(
          'Henüz bir grubun yok',
          textAlign: TextAlign.center,
          style: theme.textTheme.titleMedium,
        ),
        const SizedBox(height: 4),
        const Text(
          'Yeni bir grup oluştur ya da arkadaşının paylaştığı davet koduyla katıl.',
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _ErrorState extends StatelessWidget {
  const _ErrorState({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(32),
      children: [
        const SizedBox(height: 48),
        Icon(Icons.error_outline, size: 56, color: Theme.of(context).colorScheme.error),
        const SizedBox(height: 12),
        Text(message, textAlign: TextAlign.center),
        const SizedBox(height: 12),
        Center(
          child: OutlinedButton(onPressed: onRetry, child: const Text('Tekrar dene')),
        ),
      ],
    );
  }
}

/// Sunucu veya veritabanı erişilemezse üstte uyarı şeridi gösterir.
class _ConnectionWarning extends ConsumerWidget {
  const _ConnectionWarning();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(backendHealthProvider).value;
    if (health == null || (health.apiOk && health.databaseOk)) {
      return const SizedBox.shrink();
    }
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.errorContainer,
      child: ListTile(
        dense: true,
        leading: Icon(Icons.cloud_off, color: scheme.onErrorContainer),
        title: Text(
          health.apiOk ? 'Sunucu veritabanına ulaşamıyor' : 'Sunucuya ulaşılamıyor',
          style: TextStyle(color: scheme.onErrorContainer),
        ),
        trailing: IconButton(
          tooltip: 'Yeniden dene',
          icon: Icon(Icons.refresh, color: scheme.onErrorContainer),
          onPressed: () => ref.invalidate(backendHealthProvider),
        ),
      ),
    );
  }
}
