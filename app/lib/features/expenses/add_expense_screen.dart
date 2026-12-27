import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:receipt_parser/receipt_parser.dart' show ParsedReceipt, ReceiptSource, formatKurus;

import '../../core/api_client.dart';
import '../../core/money.dart';
import '../auth/auth_controller.dart';
import '../groups/group_models.dart';
import '../groups/groups_repository.dart';
import '../recurring/recurring.dart';
import 'category.dart';
import 'expense_models.dart';
import 'expenses_repository.dart';
import 'split.dart';

/// Harcama ekleme ve düzenleme formu. Paylar yazarken anında önizlenir (Dart bölüşme motoru);
/// kayıt sırasında sunucu aynı hesabı kendisi yeniden yapar.
///
/// [receipt] verilirse (fiş tarama/yapıştırma) form ürün bazında doldurulmuş açılır.
/// Bu bir TASLAKTIR: kalemler toplamı fiş toplamını tutmuyorsa kullanıcı farkı
/// açıkça onaylamadan kayıt yapılamaz.
class AddExpenseScreen extends ConsumerWidget {
  const AddExpenseScreen({super.key, required this.groupId, this.receipt});

  final String groupId;
  final ParsedReceipt? receipt;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final group = ref.watch(groupDetailProvider(groupId));
    final me = ref.watch(authControllerProvider).value;
    return switch (group) {
      AsyncData(:final value) when me != null =>
        _ExpenseForm(group: value, meId: me.id, receipt: receipt),
      AsyncError(:final error) => Scaffold(
          appBar: AppBar(),
          body: Center(child: Text(error.toString())),
        ),
      _ => const Scaffold(body: Center(child: CircularProgressIndicator())),
    };
  }
}

/// Kayıtlı harcamayı aynı formda, dolu olarak açar. Kaydedilince `true` ile kapanır.
class EditExpenseScreen extends ConsumerWidget {
  const EditExpenseScreen({super.key, required this.groupId, required this.expenseId});

  final String groupId;
  final String expenseId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final group = ref.watch(groupDetailProvider(groupId));
    final expense = ref.watch(expenseDetailProvider((groupId: groupId, expenseId: expenseId)));
    final me = ref.watch(authControllerProvider).value;
    final error = group.error ?? expense.error;
    if (error != null) {
      return Scaffold(appBar: AppBar(), body: Center(child: Text(error.toString())));
    }
    final (g, e) = (group.value, expense.value);
    if (g == null || e == null || me == null) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }
    return _ExpenseForm(group: g, meId: me.id, expense: e);
  }
}

class _ItemDraft {
  _ItemDraft({String name = '', String amount = '', this.qty = 1, this.flagged = false})
      : name = TextEditingController(text: name),
        amount = TextEditingController(text: amount);

  final TextEditingController name;
  final TextEditingController amount;
  final people = <String>{};

  /// Fişte okunan adet ya da ağırlık. Hesaba girmez; tutar satırın toplamıdır.
  final double qty;

  /// OCR bu kalemden emin değil (düşük güven) → kart vurgulanır.
  bool flagged;

  void dispose() {
    name.dispose();
    amount.dispose();
  }
}

class _Preview {
  const _Preview({this.shares, this.total, this.error});

  final Map<String, int>? shares;
  final int? total;
  final String? error;

  bool get ok => error == null && shares != null;
}

class _ExpenseForm extends ConsumerStatefulWidget {
  const _ExpenseForm({required this.group, required this.meId, this.receipt, this.expense});

  final GroupDetail group;
  final ParsedReceipt? receipt;

  /// Doluysa yeni kayıt yerine bu harcama düzenlenir.
  final ExpenseDetail? expense;
  final String meId;

  @override
  ConsumerState<_ExpenseForm> createState() => _ExpenseFormState();
}

class _ExpenseFormState extends ConsumerState<_ExpenseForm> {
  final _title = TextEditingController();
  final _amount = TextEditingController();
  final _discount = TextEditingController();
  final _service = TextEditingController();
  final _items = <_ItemDraft>[];

  late String _payerId;
  late final Set<String> _equalPeople;
  late final Map<String, int> _weights;
  SplitType _type = SplitType.equal;
  ExpenseCategory _category = ExpenseCategory.other;

  /// Boşsa bugün.
  DateTime? _spentOn;

  /// Düzenlenen harcamanın oranları paylarından bulunamadı.
  bool _ratioLost = false;
  bool _repeat = false;
  int _repeatDay = DateTime.now().day;
  bool _saving = false;
  bool _acceptMismatch = false;
  String? _saveError;

  /// Ürün bazında bölüşmede kalemler her ay değişir; tekrar yalnızca sabit tutarlarda sunulur.
  bool get _repeats => widget.expense == null && _repeat && _type != SplitType.itemized;

  List<GroupMember> get _members => widget.group.members;

  @override
  void initState() {
    super.initState();
    final ids = _members.map((m) => m.userId).toList();
    _payerId = ids.contains(widget.meId) ? widget.meId : ids.first;
    _equalPeople = ids.toSet();
    _weights = {for (final id in ids) id: 1};

    if (widget.expense case final e?) {
      _fillFrom(e, ids);
      return;
    }
    final r = widget.receipt;
    if (r == null) {
      _items.add(_ItemDraft());
      return;
    }
    _type = SplitType.itemized;
    _title.text = r.merchant ?? '';
    for (final i in r.items) {
      _items.add(_ItemDraft(
        name: i.name,
        amount: formatKurus(i.lineTotalKurus),
        qty: i.qty,
        flagged: i.confidence < 0.9,
      ));
    }
    if (_items.isEmpty) _items.add(_ItemDraft());
    if (r.discountKurus > 0) _discount.text = formatKurus(r.discountKurus);
    if (r.serviceKurus > 0) _service.text = formatKurus(r.serviceKurus);
  }

  void _fillFrom(ExpenseDetail e, List<String> ids) {
    _title.text = e.title;
    _type = e.splitType;
    _category = e.category;
    _payerId = e.payer.userId;
    _spentOn = e.spentOn;
    if (e.splitType == SplitType.itemized) {
      for (final i in e.items) {
        _items.add(
          _ItemDraft(name: i.name, amount: formatKurus(i.lineTotalKurus), qty: i.qty)
            ..people.addAll(i.assignees.map((p) => p.userId)),
        );
      }
      if (e.discountKurus > 0) _discount.text = formatKurus(e.discountKurus);
      if (e.serviceKurus > 0) _service.text = formatKurus(e.serviceKurus);
      return;
    }
    _items.add(_ItemDraft());
    _amount.text = formatKurus(e.totalKurus);
    final shares = {for (final s in e.shares) s.person.userId: s.amountKurus};
    _equalPeople.retainAll(shares.keys);
    if (e.splitType == SplitType.ratio) {
      final ratio = ratioFromShares(shares);
      _ratioLost = ratio == null;
      for (final id in ids) {
        _weights[id] = ratio?[id] ?? (shares.containsKey(id) ? 1 : 0);
      }
    }
  }

  @override
  void dispose() {
    for (final c in [_title, _amount, _discount, _service]) {
      c.dispose();
    }
    for (final i in _items) {
      i.dispose();
    }
    super.dispose();
  }

  /// Boş alan 0 sayılır; geçersiz metin `null`.
  int? _optionalAmount(TextEditingController c) =>
      c.text.trim().isEmpty ? 0 : parseUserAmount(c.text);

  _Preview _preview() {
    try {
      switch (_type) {
        case SplitType.equal:
        case SplitType.ratio:
          final amount = parseUserAmount(_amount.text);
          if (amount == null || amount == 0) return const _Preview(error: 'Tutarı gir');
          final Map<String, int> shares;
          if (_type == SplitType.equal) {
            if (_equalPeople.isEmpty) return const _Preview(error: 'En az bir kişi seç');
            shares = splitEqual(amount, [
              for (final m in _members)
                if (_equalPeople.contains(m.userId)) m.userId,
            ]);
          } else {
            final weights = {
              for (final e in _weights.entries)
                if (e.value > 0) e.key: e.value,
            };
            if (weights.isEmpty) return const _Preview(error: 'En az bir kişi seç');
            shares = splitRatio(amount, weights);
          }
          return _Preview(shares: shares, total: amount);

        case SplitType.itemized:
          final items = <SplitItem>[];
          for (final d in _items) {
            final label = d.name.text.trim();
            if (label.isEmpty) return const _Preview(error: 'Kalem adlarını gir');
            final amount = parseUserAmount(d.amount.text);
            if (amount == null) return _Preview(error: '"$label" için tutar gir');
            if (d.people.isEmpty) {
              return _Preview(error: '"$label" kalemini kimlerin paylaştığını seç');
            }
            items.add(SplitItem(amount, {for (final p in d.people) p: 1}));
          }
          final discount = _optionalAmount(_discount);
          final service = _optionalAmount(_service);
          if (discount == null) return const _Preview(error: 'İndirim tutarı geçersiz');
          if (service == null) return const _Preview(error: 'Servis tutarı geçersiz');
          final shares = splitItemized(items, discount: discount, service: service);
          final total = shares.values.fold<int>(0, (s, v) => s + v);
          if (total <= 0) return const _Preview(error: 'Toplam sıfır olamaz');
          return _Preview(shares: shares, total: total);
      }
    } on SplitException catch (e) {
      return _Preview(error: e.message);
    }
  }

  NewExpense _build(_Preview p) {
    final title = _title.text.trim();
    if (_type == SplitType.itemized) {
      return NewExpense.itemized(
        title: title,
        payerId: _payerId,
        items: [
          for (final d in _items)
            (
              name: d.name.text.trim(),
              qty: d.qty,
              lineTotalKurus: parseUserAmount(d.amount.text)!,
              people: {...d.people},
            ),
        ],
        discountKurus: _optionalAmount(_discount)!,
        serviceKurus: _optionalAmount(_service)!,
        category: _category,
        spentOn: _spentOn,
      );
    }
    return NewExpense.simple(
      title: title,
      payerId: _payerId,
      splitType: _type,
      amountKurus: p.total!,
      category: _category,
      spentOn: _repeats ? null : _spentOn,
      participants: {
        for (final id in p.shares!.keys) id: _type == SplitType.ratio ? _weights[id]! : 1,
      },
    );
  }

  Future<void> _save(_Preview p) async {
    setState(() {
      _saving = true;
      _saveError = null;
    });
    try {
      if (widget.expense case final e?) {
        await ref.read(expensesRepositoryProvider).update(widget.group.id, e.id, _build(p));
      } else if (_repeats) {
        await ref
            .read(recurringRepositoryProvider)
            .create(widget.group.id, _build(p), dayOfMonth: _repeatDay);
      } else {
        await ref.read(expensesRepositoryProvider).create(widget.group.id, _build(p));
      }
      if (mounted) context.pop(true);
    } on ApiException catch (e) {
      if (mounted) {
        setState(() {
          _saving = false;
          _saveError = e.message;
        });
      }
    }
  }

  void _changed([Object? _]) => setState(() {});

  static DateTime _today() => DateUtils.dateOnly(DateTime.now());

  Future<void> _pickDate() async {
    final today = _today();
    final current = _spentOn ?? today;
    final picked = await showDatePicker(
      context: context,
      initialDate: current,
      firstDate: DateTime(2000), // sunucudaki alt sınır
      lastDate: current.isAfter(today) ? current : today,
      helpText: 'Harcama tarihi',
    );
    if (picked == null || !mounted) return;
    // Yeni harcamada bugün boş gönderilir: günü sunucu yazar
    final isDefault = widget.expense == null && picked == today;
    setState(() => _spentOn = isDefault ? null : picked);
  }

  Widget _dateField() {
    final day = _spentOn ?? _today();
    return InkWell(
      borderRadius: BorderRadius.circular(4),
      onTap: _pickDate,
      child: InputDecorator(
        decoration: const InputDecoration(
          labelText: 'Tarih',
          suffixIcon: Icon(Icons.calendar_today_outlined),
          border: OutlineInputBorder(),
        ),
        child: Text(
          day == _today() ? 'Bugün' : formatDate(day),
          style: Theme.of(context).textTheme.bodyLarge,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final preview = _preview();
    final titleOk = _title.text.trim().isNotEmpty;
    final receiptTotal = widget.receipt?.totalKurus;
    final mismatch = receiptTotal != null && preview.ok && preview.total != receiptTotal
        ? receiptTotal - preview.total!
        : null;
    final canSave =
        preview.ok && titleOk && !_saving && (mismatch == null || _acceptMismatch);

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.expense == null ? 'Harcama ekle' : 'Harcamayı düzenle'),
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
        children: [
          if (widget.expense?.recurring ?? false)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: Text(
                'Bu kayıt düzenli bir harcamadan geldi. Değişiklik yalnızca bu kaydı etkiler, '
                'sonraki aylar aynı kalır.',
                style: theme.textTheme.bodySmall,
              ),
            ),
          TextField(
            controller: _title,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Açıklama',
              hintText: 'ör. Market, Akşam yemeği',
              border: OutlineInputBorder(),
            ),
            onChanged: _changed,
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<ExpenseCategory>(
            initialValue: _category,
            decoration: const InputDecoration(
              labelText: 'Kategori',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final c in ExpenseCategory.values)
                DropdownMenuItem(
                  value: c,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [Icon(c.icon, size: 20), const SizedBox(width: 12), Text(c.label)],
                  ),
                ),
            ],
            onChanged: (v) => setState(() => _category = v!),
          ),
          const SizedBox(height: 16),
          DropdownButtonFormField<String>(
            initialValue: _payerId,
            decoration: const InputDecoration(
              labelText: 'Kim ödedi?',
              border: OutlineInputBorder(),
            ),
            items: [
              for (final m in _members)
                DropdownMenuItem(
                  value: m.userId,
                  child: Text(m.userId == widget.meId ? '${m.name} (sen)' : m.name),
                ),
            ],
            onChanged: (v) => setState(() => _payerId = v!),
          ),
          // Düzenli harcamanın gününü aşağıdaki ayın günü belirler
          if (!_repeats) ...[const SizedBox(height: 16), _dateField()],
          const SizedBox(height: 16),
          SegmentedButton<SplitType>(
            segments: [
              for (final t in SplitType.values)
                ButtonSegment(value: t, label: Text(t.label)),
            ],
            selected: {_type},
            onSelectionChanged: (s) => setState(() => _type = s.first),
          ),
          const SizedBox(height: 16),
          if (_type == SplitType.itemized)
            ..._itemizedFields(theme)
          else ...[
            TextField(
              controller: _amount,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              decoration: const InputDecoration(
                labelText: 'Tutar',
                hintText: '0,00',
                suffixText: '₺',
                border: OutlineInputBorder(),
              ),
              onChanged: _changed,
            ),
            const SizedBox(height: 8),
            Text(
              _type == SplitType.equal
                  ? 'Kimler arasında eşit bölünsün?'
                  : 'Oranları ayarla (0 = katılmıyor)',
              style: theme.textTheme.titleSmall,
            ),
            if (_ratioLost && _type == SplitType.ratio)
              Text(
                'Eski oranlar bulunamadı; oranları yeniden ayarla.',
                style: TextStyle(color: theme.colorScheme.error),
              ),
            for (final m in _members) _personRow(m, preview),
            if (widget.expense == null) ...[const SizedBox(height: 8), ..._repeatFields()],
          ],
          const SizedBox(height: 16),
          if (receiptTotal != null && preview.ok) ...[
            _ReceiptCheck(
              receiptTotal: receiptTotal,
              mismatch: mismatch,
              accepted: _acceptMismatch,
              onAccept: (v) => setState(() => _acceptMismatch = v),
            ),
            const SizedBox(height: 12),
          ],
          _PreviewCard(preview: preview, members: _members, meId: widget.meId),
          if (_saveError != null)
            Padding(
              padding: const EdgeInsets.only(top: 12),
              child: Text(_saveError!, style: TextStyle(color: theme.colorScheme.error)),
            ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton(
            onPressed: canSave ? () => _save(preview) : null,
            child: _saving
                ? const SizedBox.square(
                    dimension: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    preview.ok ? 'Kaydet · ${formatTl(preview.total!)}' : 'Kaydet',
                  ),
          ),
        ),
      ),
    );
  }

  List<Widget> _repeatFields() {
    final today = DateTime.now();
    final first = firstDue(_repeatDay, today);
    final isToday = first == DateTime(today.year, today.month, today.day);
    return [
      SwitchListTile(
        contentPadding: EdgeInsets.zero,
        secondary: const Icon(Icons.event_repeat),
        title: const Text('Her ay tekrarla'),
        subtitle: const Text('Kira, internet gibi giderler kendiliğinden eklenir'),
        value: _repeat,
        onChanged: (v) => setState(() => _repeat = v),
      ),
      if (_repeat) ...[
        const SizedBox(height: 8),
        DropdownButtonFormField<int>(
          initialValue: _repeatDay,
          menuMaxHeight: 320,
          decoration: InputDecoration(
            labelText: 'Ayın kaçıncı günü?',
            helperText: [
              isToday ? 'İlki bugün eklenir.' : 'İlki ${formatDate(first)} günü eklenir.',
              if (_repeatDay > 28) 'Kısa aylarda ayın son günü kullanılır.',
            ].join(' '),
            helperMaxLines: 3,
            border: const OutlineInputBorder(),
          ),
          items: [
            for (var d = 1; d <= 31; d++) DropdownMenuItem(value: d, child: Text('$d')),
          ],
          onChanged: (v) => setState(() => _repeatDay = v!),
        ),
      ],
    ];
  }

  Widget _personRow(GroupMember m, _Preview preview) {
    final share = preview.shares?[m.userId];
    final shareText = Text(share == null ? '—' : formatTl(share));
    if (_type == SplitType.equal) {
      final selected = _equalPeople.contains(m.userId);
      return ListTile(
        contentPadding: EdgeInsets.zero,
        leading: Checkbox(
          value: selected,
          onChanged: (v) => setState(
            () => v! ? _equalPeople.add(m.userId) : _equalPeople.remove(m.userId),
          ),
        ),
        title: Text(m.name),
        trailing: shareText,
        onTap: () => setState(
          () => selected ? _equalPeople.remove(m.userId) : _equalPeople.add(m.userId),
        ),
      );
    }
    final w = _weights[m.userId]!;
    return ListTile(
      contentPadding: EdgeInsets.zero,
      title: Text(m.name),
      subtitle: shareText,
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          IconButton(
            tooltip: '${m.name} oranını azalt',
            icon: const Icon(Icons.remove_circle_outline),
            onPressed: w > 0 ? () => setState(() => _weights[m.userId] = w - 1) : null,
          ),
          SizedBox(width: 24, child: Text('$w', textAlign: TextAlign.center)),
          IconButton(
            tooltip: '${m.name} oranını artır',
            icon: const Icon(Icons.add_circle_outline),
            onPressed: w < 20 ? () => setState(() => _weights[m.userId] = w + 1) : null,
          ),
        ],
      ),
    );
  }

  /// Kimseye atanmamış kalemleri tüm üyelere böler (uzun fişlerde hızlandırır).
  void _assignRestToEveryone() => setState(() {
        for (final d in _items) {
          if (d.people.isEmpty) d.people.addAll(_members.map((m) => m.userId));
        }
      });

  List<Widget> _itemizedFields(ThemeData theme) => [
        if (widget.receipt != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Text(
              widget.receipt!.source == ReceiptSource.ai
                  ? 'Kalemleri yapay zekâ okudu, hata yapmış olabilir: fişle karşılaştır. '
                      'Sonra her kalemi kimlerin paylaştığını seç.'
                  : 'Fişten okunan kalemler. Her kalemi kimlerin paylaştığını seç; '
                      'hatalı okunanları düzelt.',
              style: theme.textTheme.bodySmall,
            ),
          ),
        if (_items.any((d) => d.people.isEmpty) && _items.length > 1)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              onPressed: _assignRestToEveryone,
              icon: const Icon(Icons.group_outlined),
              label: const Text('Atanmamış kalemleri herkese böl'),
            ),
          ),
        for (final (i, d) in _items.indexed)
          Card(
            margin: const EdgeInsets.only(bottom: 12),
            shape: d.flagged
                ? RoundedRectangleBorder(
                    side: BorderSide(color: theme.colorScheme.error),
                    borderRadius: BorderRadius.circular(12),
                  )
                : null,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 4, 8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: d.name,
                          textCapitalization: TextCapitalization.sentences,
                          decoration: InputDecoration(
                            labelText: 'Kalem ${i + 1}${d.qty == 1 ? '' : ' (× ${formatQty(d.qty)})'}',
                            helperText: d.flagged ? 'Okuma belirsiz — kontrol et' : null,
                            helperMaxLines: 2,
                            hintText: 'ör. Lahmacun',
                            isDense: true,
                            border: const OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() => d.flagged = false),
                        ),
                      ),
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 110,
                        child: TextField(
                          controller: d.amount,
                          keyboardType:
                              const TextInputType.numberWithOptions(decimal: true),
                          decoration: const InputDecoration(
                            labelText: 'Tutar',
                            suffixText: '₺',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => setState(() => d.flagged = false),
                        ),
                      ),
                      IconButton(
                        tooltip: 'Kalemi sil',
                        icon: const Icon(Icons.delete_outline),
                        onPressed: _items.length > 1
                            ? () => setState(() => _items.removeAt(i).dispose())
                            : null,
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 4,
                    children: [
                      for (final m in _members)
                        FilterChip(
                          label: Text(m.name),
                          selected: d.people.contains(m.userId),
                          onSelected: (on) => setState(
                            () => on ? d.people.add(m.userId) : d.people.remove(m.userId),
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        Align(
          alignment: Alignment.centerLeft,
          child: TextButton.icon(
            onPressed: () => setState(() => _items.add(_ItemDraft())),
            icon: const Icon(Icons.add),
            label: const Text('Kalem ekle'),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Expanded(
              child: TextField(
                controller: _discount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'İndirim',
                  suffixText: '₺',
                  border: OutlineInputBorder(),
                ),
                onChanged: _changed,
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: TextField(
                controller: _service,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(
                  labelText: 'Servis / bahşiş',
                  suffixText: '₺',
                  border: OutlineInputBorder(),
                ),
                onChanged: _changed,
              ),
            ),
          ],
        ),
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(
            'İndirim ve servis, herkesin ara toplamına oranla dağıtılır.',
            style: theme.textTheme.bodySmall,
          ),
        ),
      ];
}

class _PreviewCard extends StatelessWidget {
  const _PreviewCard({required this.preview, required this.members, required this.meId});

  final _Preview preview;
  final List<GroupMember> members;
  final String meId;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (!preview.ok) {
      return Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          leading: Icon(Icons.info_outline, color: theme.colorScheme.outline),
          title: Text(preview.error ?? ''),
        ),
      );
    }
    final shares = preview.shares!;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Column(
          children: [
            ListTile(
              dense: true,
              title: Text('Paylar', style: theme.textTheme.titleSmall),
              trailing: Text(
                formatTl(preview.total!),
                style: theme.textTheme.titleSmall,
              ),
            ),
            for (final m in members)
              if (shares.containsKey(m.userId))
                ListTile(
                  dense: true,
                  title: Text(m.userId == meId ? '${m.name} (sen)' : m.name),
                  trailing: Text(formatTl(shares[m.userId]!), style: theme.textTheme.bodyLarge),
                ),
          ],
        ),
      ),
    );
  }
}


/// Fiş toplamı ile kalemlerden hesaplanan toplamın karşılaştırması.
class _ReceiptCheck extends StatelessWidget {
  const _ReceiptCheck({
    required this.receiptTotal,
    required this.mismatch,
    required this.accepted,
    required this.onAccept,
  });

  final int receiptTotal;

  /// fiş toplamı − hesaplanan toplam; `null` → tutarlı
  final int? mismatch;
  final bool accepted;
  final ValueChanged<bool> onAccept;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final diff = mismatch;
    if (diff == null) {
      return Card(
        margin: EdgeInsets.zero,
        child: ListTile(
          leading: Icon(Icons.verified_outlined, color: scheme.primary),
          title: Text('Fiş toplamıyla uyumlu (${formatTl(receiptTotal)})'),
        ),
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      color: scheme.errorContainer,
      child: Column(
        children: [
          ListTile(
            leading: Icon(Icons.warning_amber_rounded, color: scheme.onErrorContainer),
            title: Text(
              'Fiş toplamı ${formatTl(receiptTotal)}, kalemler '
              '${formatTl(diff.abs())} ${diff > 0 ? 'eksik' : 'fazla'}',
              style: TextStyle(color: scheme.onErrorContainer),
            ),
            subtitle: Text(
              'Okunamayan ya da yanlış okunan bir kalem olabilir. Kalemleri fişle karşılaştır.',
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
          CheckboxListTile(
            value: accepted,
            onChanged: (v) => onAccept(v ?? false),
            title: Text(
              'Kontrol ettim, farka rağmen kaydet',
              style: TextStyle(color: scheme.onErrorContainer),
            ),
          ),
        ],
      ),
    );
  }
}
