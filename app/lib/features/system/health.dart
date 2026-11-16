import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';

class BackendHealth {
  const BackendHealth({required this.apiOk, required this.databaseOk});

  final bool apiOk;
  final bool databaseOk;
}

/// Sunucunun `/health` uç noktasını sorgular; ulaşılamazsa apiOk=false döner.
final backendHealthProvider = FutureProvider<BackendHealth>((ref) async {
  try {
    final res = await ref.watch(dioProvider).get<Map<String, dynamic>>('/health');
    final body = res.data ?? const {};
    return BackendHealth(
      apiOk: body['status'] == 'ok',
      databaseOk: body['database'] == 'ok',
    );
  } catch (_) {
    return const BackendHealth(apiOk: false, databaseOk: false);
  }
});
