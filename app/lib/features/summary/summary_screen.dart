import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/money.dart';
import 'summary.dart';

/// Grubun harcama özeti: seçilen ayın toplamı, kategoriler ve ay ay gidiş.
class SummaryScreen extends ConsumerStatefulWidget {
  const SummaryScreen({super.key, required this.groupId});

  final String groupId;

  @override
  ConsumerState<SummaryScreen> createState() => _SummaryScreenState();
}

class _SummaryScreenState extends ConsumerState<SummaryScreen> {
  String? _month;
  bool _mine = false;

  /// Ay değişirken ekran boşalmasın diye son gelen özet soluk gösterilir.
  GroupSpending? _last;

  @override
  Widget build(BuildContext context) {
    final provider = groupSpendingProvider((groupId: widget.groupId, month: _month));
    final spending = ref.watch(provider);
    if (spending.hasValue) _last = spending.value;
    final shown = spending.value ?? (spending.hasError ? null : _last);

    return Scaffold(
      appBar: AppBar(title: const Text('Harcama özeti')),
      body: switch (spending) {
        AsyncError(:final error) when !spending.isLoading => Center(
            child: Padding(
              padding: const EdgeInsets.all(32),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(error.toString(), textAlign: TextAlign.center),
                  const SizedBox(height: 12),
                  OutlinedButton(
                    onPressed: () => ref.invalidate(provider),
                    child: const Text('Tekrar dene'),
                  ),
                ],
              ),
            ),
          ),
        _ when shown == null => const Center(child: CircularProgressIndicator()),
        _ => Opacity(
            opacity: spending.hasValue ? 1 : 0.5,
            child: RefreshIndicator(
              onRefresh: () {
                ref.invalidate(weekForecastProvider(widget.groupId));
                return ref.refresh(provider.future);
              },
              child: _body(context, shown),
            ),
          ),
      },
    );
  }

  Widget _body(BuildContext context, GroupSpending s) {
    final theme = Theme.of(context);
    // Çoktan aza; seçili görünümde 0 olan kategoriler gösterilmez
    final categories = s.byCategory.entries.where((e) => e.value.of(mine: _mine) > 0).toList()
      ..sort((a, b) => b.value.of(mine: _mine).compareTo(a.value.of(mine: _mine)));
    final largest = categories.isEmpty ? 0 : categories.first.value.of(mine: _mine);

    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        _ForecastCard(groupId: widget.groupId),
        const SizedBox(height: 24),
        Align(
          alignment: Alignment.centerLeft,
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const [
              ButtonSegment(value: false, label: Text('Grubun toplamı')),
              ButtonSegment(value: true, label: Text('Benim payım')),
            ],
            selected: {_mine},
            onSelectionChanged: (v) => setState(() => _mine = v.first),
          ),
        ),
        const SizedBox(height: 20),
        Text(monthName(s.month), style: theme.textTheme.titleMedium),
        Text(formatTl(s.amounts.of(mine: _mine)), style: theme.textTheme.displaySmall),
        Text(
          s.expenseCount == 0 ? 'Bu ay harcama yok' : 'Grupta ${s.expenseCount} harcama',
          style: theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 24),
        if (categories.isNotEmpty) ...[
          Text('Kategoriler', style: theme.textTheme.titleMedium),
          const SizedBox(height: 4),
          for (final e in categories)
            _CategoryBar(
              icon: e.key.icon,
              label: e.key.label,
              kurus: e.value.of(mine: _mine),
              largest: largest,
            ),
          const SizedBox(height: 24),
        ],
        Text('Aylara göre', style: theme.textTheme.titleMedium),
        const SizedBox(height: 4),
        Text(
          'Ayrıntısını görmek için bir aya dokun.',
          style: theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant),
        ),
        const SizedBox(height: 12),
        _MonthChart(
          months: {for (final e in s.byMonth.entries) e.key: e.value.of(mine: _mine)},
          selected: _month ?? s.month,
          onSelect: (m) => setState(() => _month = m),
        ),
      ],
    );
  }
}

/// Bu haftanın tahmini: kendi payım (regresyon) ve grubun toplamı.
class _ForecastCard extends ConsumerWidget {
  const _ForecastCard({required this.groupId});

  final String groupId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodyMedium?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Card.outlined(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: switch (ref.watch(weekForecastProvider(groupId))) {
          AsyncValue(:final value?) => _forecast(theme, muted, value),
          AsyncValue(hasError: true) => Text('Bu haftanın tahmini şu an alınamadı.', style: muted),
          _ => const SizedBox(height: 96, child: Center(child: CircularProgressIndicator())),
        },
      ),
    );
  }

  Widget _forecast(ThemeData theme, TextStyle? muted, WeekForecast f) {
    final small = theme.textTheme.bodySmall?.copyWith(color: theme.colorScheme.onSurfaceVariant);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text('Bu hafta · ${weekRange(f.weekStart, f.weekEnd)}', style: theme.textTheme.titleMedium),
        const SizedBox(height: 12),
        if (f.available) ...[
          Text('Tahmini payın', style: muted),
          Text(
            'yaklaşık ${formatTlWhole(f.predictedKurus!)}',
            style: theme.textTheme.headlineSmall,
          ),
          const SizedBox(height: 4),
          Text(
            'Şu ana kadar ${formatTl(f.spentSoFarKurus)} · '
            'genelde haftada ${formatTlWhole(f.usualKurus!)}',
            style: muted,
          ),
          if (f.recurringKurus > 0)
            Text('Düzenli giderlerdeki ${formatTl(f.recurringKurus)} payın dahil', style: muted),
          const Divider(height: 24),
          Text('Grubun tahmini toplamı: yaklaşık ${formatTlWhole(f.groupPredictedKurus)}'),
          if (f.membersWithoutForecast > 0)
            Text(
              '${f.membersWithoutForecast} kişinin geçmişi henüz yetmiyor; '
              'onların yalnızca bu haftaki harcaması dahil.',
              style: small,
            ),
          const SizedBox(height: 8),
          Text(
            'Son ${f.historyWeeks} haftandaki harcamalardan regresyonla (Elastic Net) '
            'tahmin edilir.',
            style: small,
          ),
        ] else ...[
          Text(
            'Tahmin için ${f.historyWeeks} haftalık harcama geçmişi gerekiyor; '
            '${f.weeksUntilAvailable} hafta sonra hazır olur.',
          ),
          const SizedBox(height: 4),
          Text('Bu hafta şu ana kadar payın: ${formatTl(f.spentSoFarKurus)}', style: muted),
          Text('Grubun bu haftaki harcaması: ${formatTl(f.groupSpentSoFarKurus)}', style: muted),
        ],
      ],
    );
  }
}

/// Simge, ad ve tutar; altında en büyük kategoriye göre uzunluğu olan çubuk.
class _CategoryBar extends StatelessWidget {
  const _CategoryBar({
    required this.icon,
    required this.label,
    required this.kurus,
    required this.largest,
  });

  final IconData icon;
  final String label;
  final int kurus;
  final int largest;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 20, color: theme.colorScheme.onSurfaceVariant),
                const SizedBox(width: 8),
                Expanded(child: Text(label, style: theme.textTheme.bodyLarge)),
                Text(formatTl(kurus), style: theme.textTheme.bodyLarge),
              ],
            ),
            const SizedBox(height: 6),
            FractionallySizedBox(
              widthFactor: math.max(kurus / largest, 0.01),
              child: Container(
                height: 8,
                decoration: BoxDecoration(
                  color: theme.colorScheme.primary,
                  borderRadius: const BorderRadius.horizontal(right: Radius.circular(4)),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Ay ay sütunlar. Seçili ay vurgulanır; tutarı yukarıdaki büyük sayıdır, diğerlerininki
/// üzerine gelince (ya da ekran okuyucuda) okunur.
class _MonthChart extends StatelessWidget {
  const _MonthChart({required this.months, required this.selected, required this.onSelect});

  final Map<String, int> months;
  final String selected;
  final ValueChanged<String> onSelect;

  static const _plotHeight = 140.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final largest = months.values.fold(0, math.max);

    return Column(
      children: [
        SizedBox(
          height: _plotHeight + 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              border: Border(bottom: BorderSide(color: scheme.outlineVariant)),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final MapEntry(key: month, value: kurus) in months.entries)
                  Expanded(
                    child: Tooltip(
                      message: '${monthName(month)}: ${formatTl(kurus)}',
                      excludeFromSemantics: true,
                      child: Semantics(
                        button: true,
                        selected: month == selected,
                        label: '${monthName(month)}: ${formatTl(kurus)}',
                        child: InkWell(
                          key: ValueKey('ay-$month'),
                          onTap: () => onSelect(month),
                          child: Align(
                            alignment: Alignment.bottomCenter,
                            child: Container(
                              width: 20,
                              height: kurus == 0 ? 0 : math.max(3, _plotHeight * kurus / largest),
                              decoration: BoxDecoration(
                                color: month == selected ? scheme.primary : scheme.outline,
                                borderRadius: const BorderRadius.vertical(top: Radius.circular(4)),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 6),
        ExcludeSemantics(
          child: Row(
            children: [
              for (final month in months.keys)
                Expanded(
                  child: GestureDetector(
                    onTap: () => onSelect(month),
                    child: Text(
                      monthName(month).substring(0, 3),
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: month == selected ? scheme.onSurface : scheme.onSurfaceVariant,
                        fontWeight: month == selected ? FontWeight.w700 : null,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
