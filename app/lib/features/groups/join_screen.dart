import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/api_client.dart';
import 'groups_repository.dart';
import 'invite.dart';

/// Davet bağlantısı (karekod) buraya açılır. Katılma kendiliğinden yapılmaz: bir bağlantıya
/// dokunmak kullanıcıyı habersizce bir gruba eklememeli.
class JoinScreen extends ConsumerStatefulWidget {
  const JoinScreen({super.key, required this.code});

  final String code;

  @override
  ConsumerState<JoinScreen> createState() => _JoinScreenState();
}

class _JoinScreenState extends ConsumerState<JoinScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _join(String code) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final group = await ref.read(groupsRepositoryProvider).join(code);
      if (!mounted) return;
      ref.invalidate(groupsProvider);
      final router = GoRouter.of(context);
      router.go('/'); // gruptan geri dönünce grup listesi açılsın
      router.push('/groups/${group.id}');
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _busy = false;
          _error = e.message;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final code = parseInvite(widget.code);
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: 'Gruplarıma dön',
          icon: const Icon(Icons.close),
          onPressed: () => context.go('/'),
        ),
        title: const Text('Gruba katıl'),
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(32),
          child: Column(
            children: code == null
                ? const [Text('Bu davet bağlantısı geçersiz.', textAlign: TextAlign.center)]
                : [
                    Icon(Icons.group_add_outlined, size: 64, color: theme.colorScheme.primary),
                    const SizedBox(height: 16),
                    const Text('Bir gruba davet edildin. Davet kodu:'),
                    const SizedBox(height: 4),
                    Text(
                      code,
                      style: theme.textTheme.headlineSmall?.copyWith(
                        fontFamily: 'monospace',
                        letterSpacing: 3,
                      ),
                    ),
                    if (_error != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 12),
                        child: Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
                      ),
                    const SizedBox(height: 24),
                    FilledButton(
                      onPressed: _busy ? null : () => _join(code),
                      child: _busy
                          ? const SizedBox.square(
                              dimension: 20,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Text('Gruba katıl'),
                    ),
                  ],
          ),
        ),
      ),
    );
  }
}
