import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../system/health.dart';

/// Ana ekran taslağı: gruplar listesi (boş durum) + sunucu bağlantı göstergesi.
class HomeScreen extends ConsumerWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final health = ref.watch(backendHealthProvider);
    final theme = Theme.of(context);

    return Scaffold(
      appBar: AppBar(title: const Text('Gruplarım')),
      body: Column(
        children: [
          _ConnectionBanner(
            health: health,
            onRetry: () => ref.invalidate(backendHealthProvider),
          ),
          Expanded(
            child: Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.groups_outlined, size: 72, color: theme.colorScheme.outline),
                    const SizedBox(height: 12),
                    Text('Henüz bir grubun yok', style: theme.textTheme.titleMedium),
                    const SizedBox(height: 4),
                    const Text(
                      'Ev arkadaşların veya yol arkadaşlarınla bir grup oluştur.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: null, // Hafta 2: grup oluşturma
        icon: const Icon(Icons.add),
        label: const Text('Grup oluştur'),
      ),
    );
  }
}

class _ConnectionBanner extends StatelessWidget {
  const _ConnectionBanner({required this.health, required this.onRetry});

  final AsyncValue<BackendHealth> health;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (icon, text, color) = switch (health) {
      AsyncData(:final value) when value.apiOk && value.databaseOk =>
        (Icons.cloud_done, 'Sunucu ve veritabanı bağlı', scheme.primary),
      AsyncData(:final value) when value.apiOk =>
        (Icons.cloud_off, 'Sunucu çalışıyor, veritabanına ulaşılamıyor', scheme.error),
      AsyncData() || AsyncError() =>
        (Icons.cloud_off, 'Sunucuya ulaşılamıyor', scheme.error),
      _ => (Icons.cloud_sync, 'Sunucu kontrol ediliyor…', scheme.outline),
    };

    return Material(
      color: color.withValues(alpha: 0.08),
      child: ListTile(
        dense: true,
        leading: Icon(icon, color: color),
        title: Text(text),
        trailing: IconButton(
          tooltip: 'Yeniden dene',
          icon: const Icon(Icons.refresh),
          onPressed: onRetry,
        ),
      ),
    );
  }
}
