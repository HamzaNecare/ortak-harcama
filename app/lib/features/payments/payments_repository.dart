import 'dart:math';

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/api_client.dart';
import '../expenses/expense_models.dart';

enum PaymentStatus {
  pending('PENDING', 'Bekliyor'),
  succeeded('SUCCEEDED', 'Başarılı'),
  failed('FAILED', 'Başarısız');

  const PaymentStatus(this.api, this.label);

  final String api;
  final String label;

  static PaymentStatus fromApi(String v) =>
      values.firstWhere((s) => s.api == v);
}

class Payment {
  const Payment({
    required this.id,
    required this.groupId,
    required this.debtor,
    required this.creditor,
    required this.amountKurus,
    required this.status,
    required this.createdAt,
    this.failureReason,
    this.providerRef,
    this.simulated = true,
  });

  final String id;
  final String groupId;
  final PersonRef debtor;
  final PersonRef creditor;
  final int amountKurus;
  final PaymentStatus status;
  final String? failureReason;
  final String? providerRef;
  final DateTime createdAt;

  /// Sunucu her ödemeyi simülasyon olarak işaretler; arayüz bunu her zaman gösterir.
  final bool simulated;

  bool get isFinal => status != PaymentStatus.pending;

  factory Payment.fromJson(Map<String, dynamic> j) => Payment(
    id: j['id'] as String,
    groupId: j['group_id'] as String,
    debtor: PersonRef.fromJson(j['debtor'] as Map<String, dynamic>),
    creditor: PersonRef.fromJson(j['creditor'] as Map<String, dynamic>),
    amountKurus: j['amount_kurus'] as int,
    status: PaymentStatus.fromApi(j['status'] as String),
    failureReason: j['failure_reason'] as String?,
    providerRef: j['provider_ref'] as String?,
    createdAt: DateTime.parse(j['created_at'] as String),
    simulated: j['simulated'] as bool? ?? true,
  );
}

/// Her ödeme GİRİŞİMİ için bir kez üretilir. Aynı girişim (ör. zaman aşımından sonra
/// "tekrar dene") aynı anahtarı gönderir; sunucu ikinci bir ödeme açmaz.
String newIdempotencyKey([Random? random]) {
  final r = random ?? Random.secure();
  return [
    for (var i = 0; i < 16; i++)
      r.nextInt(256).toRadixString(16).padLeft(2, '0'),
  ].join();
}

class PaymentsRepository {
  PaymentsRepository(this._dio);

  final Dio _dio;

  /// Borç kapatma ödemesini başlatır. Aynı [idempotencyKey] ile tekrar → aynı ödeme.
  /// Sonucu beklenen başka bir ödeme varsa 409 ve `detail['payment_id']` döner.
  Future<Payment> start(
    String groupId, {
    required String toUserId,
    required int amountKurus,
    required String idempotencyKey,
  }) => apiCall(() async {
    final r = await _dio.post<Map<String, dynamic>>(
      '/groups/$groupId/payments',
      data: {'to_user_id': toUserId, 'amount_kurus': amountKurus},
      options: Options(headers: {'Idempotency-Key': idempotencyKey}),
    );
    return Payment.fromJson(r.data!);
  });

  Future<Payment> get(String groupId, String paymentId) => apiCall(() async {
    final r = await _dio.get<Map<String, dynamic>>(
      '/groups/$groupId/payments/$paymentId',
    );
    return Payment.fromJson(r.data!);
  });

  Future<List<Payment>> list(String groupId) => apiCall(() async {
    final r = await _dio.get<List<dynamic>>('/groups/$groupId/payments');
    return [
      for (final p in r.data!) Payment.fromJson(p as Map<String, dynamic>),
    ];
  });

  /// SİMÜLE BANKA: ödeyenin bankasında onaylaması / reddetmesi.
  Future<Payment> bankDecision(
    String groupId,
    String paymentId, {
    required bool approve,
  }) => apiCall(() async {
    final r = await _dio.post<Map<String, dynamic>>(
      '/groups/$groupId/payments/$paymentId/simulated-bank',
      data: {'approve': approve},
    );
    return Payment.fromJson(r.data!);
  });
}

final paymentsRepositoryProvider = Provider<PaymentsRepository>(
  (ref) => PaymentsRepository(ref.watch(dioProvider)),
);

final groupPaymentsProvider = FutureProvider.autoDispose
    .family<List<Payment>, String>(
      (ref, groupId) => ref.watch(paymentsRepositoryProvider).list(groupId),
    );

typedef PaymentKey = ({String groupId, String paymentId});

final paymentProvider = FutureProvider.autoDispose.family<Payment, PaymentKey>(
  (ref, key) =>
      ref.watch(paymentsRepositoryProvider).get(key.groupId, key.paymentId),
);

/// Bekleyen ödemenin durumu ne sıklıkla sorgulanır (testlerde kapatılır).
final paymentPollIntervalProvider = Provider<Duration?>(
  (_) => const Duration(seconds: 3),
);
