/// Bölüşme motorunun Dart karşılığı — yalnızca ekrandaki ANLIK ÖNİZLEME içindir.
/// Kayıt sırasında paylar sunucuda (backend/app/services/split.py) yeniden hesaplanır.
///
/// İki uygulama testdata/split_vectors.json ile birbirine karşı doğrulanır
/// (test/split_test.dart ve backend/tests/test_split.py).
///
/// Ara çarpımlar 10^20'yi bulabildiği için (ör. indirim × ara toplam) BigInt kullanılır;
/// Dart'ın int'i yerelde 64 bit, web'de ise 2^53 ile sınırlıdır.
library;

class SplitException implements Exception {
  SplitException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// `amount` kuruşu `weights` oranlarında, hiç kuruş kaybetmeden dağıtır
/// (en büyük kalan yöntemi; eşitlikte anahtar sırası).
Map<String, int> allocate(int amount, Map<String, int> weights) {
  if (amount < 0) throw SplitException('Tutar negatif olamaz');
  if (weights.isEmpty) throw SplitException('En az bir kişi seçilmeli');
  if (weights.values.any((w) => w <= 0)) throw SplitException('Oranlar pozitif olmalı');

  final a = BigInt.from(amount);
  final total = BigInt.from(weights.values.fold<int>(0, (s, w) => s + w));
  final keys = weights.keys.toList()..sort();

  final shares = <String, int>{};
  final fraction = <String, BigInt>{};
  for (final k in keys) {
    final product = a * BigInt.from(weights[k]!);
    shares[k] = (product ~/ total).toInt();
    fraction[k] = product % total;
  }
  var remainder = amount - shares.values.fold<int>(0, (s, v) => s + v);
  final byFraction = [...keys]
    ..sort((x, y) {
      final c = fraction[y]!.compareTo(fraction[x]!);
      return c != 0 ? c : x.compareTo(y);
    });
  for (final k in byFraction) {
    if (remainder == 0) break;
    shares[k] = shares[k]! + 1;
    remainder--;
  }
  return shares;
}

Map<String, int> splitEqual(int amount, List<String> people) {
  if (people.toSet().length != people.length) {
    throw SplitException('Aynı kişi birden fazla seçilmiş');
  }
  return allocate(amount, {for (final p in people) p: 1});
}

Map<String, int> splitRatio(int amount, Map<String, int> weights) => allocate(amount, weights);

/// Kayıtlı paylardan, aynı payları kuruşu kuruşuna veren en sade oranlar
/// (oranlar sunucuda saklanmaz). [maxWeight]'e kadar bulunamazsa `null`.
Map<String, int>? ratioFromShares(Map<String, int> shares, {int maxWeight = 20}) {
  final amount = shares.values.fold<int>(0, (s, v) => s + v);
  if (amount <= 0) return null;
  for (var sum = shares.length; sum <= shares.length * maxWeight; sum++) {
    final weights = shares.map((k, v) => MapEntry(k, (v * sum / amount).round()));
    if (weights.values.any((w) => w < 1 || w > maxWeight)) continue;
    final again = splitRatio(amount, weights);
    if (shares.entries.every((e) => again[e.key] == e.value)) return weights;
  }
  return null;
}

class SplitItem {
  const SplitItem(this.lineTotal, this.weights);

  final int lineTotal;
  final Map<String, int> weights;
}

Map<String, int> splitItemized(
  List<SplitItem> items, {
  int discount = 0,
  int service = 0,
}) {
  if (items.isEmpty) throw SplitException('En az bir kalem eklenmeli');
  if (discount < 0 || service < 0) {
    throw SplitException('İndirim ve servis ücreti negatif olamaz');
  }

  final subtotals = <String, int>{};
  for (final item in items) {
    if (item.lineTotal < 0) throw SplitException('Kalem tutarı negatif olamaz');
    allocate(item.lineTotal, item.weights).forEach((p, v) {
      subtotals[p] = (subtotals[p] ?? 0) + v;
    });
  }

  final subtotal = subtotals.values.fold<int>(0, (s, v) => s + v);
  if (discount > subtotal) {
    throw SplitException('İndirim, kalemlerin toplamından büyük olamaz');
  }
  final payers = {
    for (final e in subtotals.entries)
      if (e.value > 0) e.key: e.value,
  };
  if (service > 0 && payers.isEmpty) {
    throw SplitException('Servis ücreti için en az bir kalemin tutarı olmalı');
  }
  final d = discount > 0 ? allocate(discount, payers) : const <String, int>{};
  final s = service > 0 ? allocate(service, payers) : const <String, int>{};

  return {
    for (final k in subtotals.keys) k: subtotals[k]! - (d[k] ?? 0) + (s[k] ?? 0),
  };
}
