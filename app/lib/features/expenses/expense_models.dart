import '../../core/money.dart';
import 'category.dart';

enum SplitType {
  equal('EQUAL', 'Eşit'),
  ratio('RATIO', 'Oransal'),
  itemized('ITEMIZED', 'Ürün bazında');

  const SplitType(this.api, this.label);

  final String api;
  final String label;

  static SplitType fromApi(String v) => values.firstWhere((t) => t.api == v);
}

class PersonRef {
  const PersonRef({required this.userId, required this.name});

  final String userId;
  final String name;

  factory PersonRef.fromJson(Map<String, dynamic> j) =>
      PersonRef(userId: j['user_id'] as String, name: j['name'] as String);
}

class ExpenseSummary {
  const ExpenseSummary({
    required this.id,
    required this.title,
    required this.splitType,
    required this.totalKurus,
    required this.payer,
    required this.myShareKurus,
    required this.spentOn,
    this.category = ExpenseCategory.other,
    this.recurring = false,
  });

  final String id;
  final String title;
  final SplitType splitType;
  final int totalKurus;
  final PersonRef payer;
  final int myShareKurus;

  /// Harcamanın ait olduğu gün.
  final DateTime spentOn;
  final ExpenseCategory category;

  /// Düzenli harcamadan kendiliğinden eklendi.
  final bool recurring;

  factory ExpenseSummary.fromJson(Map<String, dynamic> j) => ExpenseSummary(
        id: j['id'] as String,
        title: j['title'] as String,
        splitType: SplitType.fromApi(j['split_type'] as String),
        totalKurus: j['total_kurus'] as int,
        payer: PersonRef.fromJson(j['payer'] as Map<String, dynamic>),
        myShareKurus: j['my_share_kurus'] as int,
        spentOn: DateTime.parse(j['spent_on'] as String),
        category: ExpenseCategory.fromApi(j['category'] as String?),
        recurring: j['recurring'] as bool? ?? false,
      );
}

class ShareLine {
  const ShareLine({required this.person, required this.amountKurus});

  final PersonRef person;
  final int amountKurus;
}

/// Fişteki adet ya da ağırlık: `2`, `0,644`.
String formatQty(double q) =>
    q == q.roundToDouble() ? q.toInt().toString() : q.toString().replaceAll('.', ',');

class ExpenseItemLine {
  const ExpenseItemLine({
    required this.name,
    required this.qty,
    required this.lineTotalKurus,
    required this.assignees,
  });

  final String name;
  final double qty;
  final int lineTotalKurus;
  final List<PersonRef> assignees;
}

class ExpenseDetail {
  const ExpenseDetail({
    required this.id,
    required this.groupId,
    required this.title,
    required this.splitType,
    required this.totalKurus,
    required this.discountKurus,
    required this.serviceKurus,
    required this.payer,
    required this.createdBy,
    required this.spentOn,
    required this.shares,
    required this.items,
    this.category = ExpenseCategory.other,
    this.recurring = false,
  });

  final String id;
  final String groupId;
  final String title;
  final SplitType splitType;
  final int totalKurus;
  final int discountKurus;
  final int serviceKurus;
  final PersonRef payer;
  final PersonRef createdBy;
  final DateTime spentOn;
  final ExpenseCategory category;
  final bool recurring;
  final List<ShareLine> shares;
  final List<ExpenseItemLine> items;

  factory ExpenseDetail.fromJson(Map<String, dynamic> j) => ExpenseDetail(
        id: j['id'] as String,
        groupId: j['group_id'] as String,
        title: j['title'] as String,
        splitType: SplitType.fromApi(j['split_type'] as String),
        totalKurus: j['total_kurus'] as int,
        discountKurus: j['discount_kurus'] as int,
        serviceKurus: j['service_kurus'] as int,
        payer: PersonRef.fromJson(j['payer'] as Map<String, dynamic>),
        createdBy: PersonRef.fromJson(j['created_by'] as Map<String, dynamic>),
        spentOn: DateTime.parse(j['spent_on'] as String),
        category: ExpenseCategory.fromApi(j['category'] as String?),
        recurring: j['recurring'] as bool? ?? false,
        shares: [
          for (final s in j['shares'] as List)
            ShareLine(
              person: PersonRef.fromJson(s as Map<String, dynamic>),
              amountKurus: s['share_kurus'] as int,
            ),
        ],
        items: [
          for (final i in j['items'] as List)
            ExpenseItemLine(
              name: i['name'] as String,
              qty: (i['qty'] as num).toDouble(),
              lineTotalKurus: i['line_total_kurus'] as int,
              assignees: [
                for (final a in i['assignees'] as List)
                  PersonRef.fromJson(a as Map<String, dynamic>),
              ],
            ),
        ],
      );
}

/// Sunucuya gönderilecek harcama (yeni ya da düzenlenmiş).
class NewExpense {
  const NewExpense.simple({
    required this.title,
    required this.payerId,
    required this.splitType,
    required int this.amountKurus,
    required this.participants,
    this.category = ExpenseCategory.other,
    this.spentOn,
  })  : items = const [],
        discountKurus = 0,
        serviceKurus = 0;

  const NewExpense.itemized({
    required this.title,
    required this.payerId,
    required this.items,
    this.discountKurus = 0,
    this.serviceKurus = 0,
    this.category = ExpenseCategory.other,
    this.spentOn,
  })  : splitType = SplitType.itemized,
        amountKurus = null,
        participants = const {};

  final String title;
  final String payerId;
  final SplitType splitType;
  final ExpenseCategory category;

  /// Boşsa sunucu yeni harcamada bugünü yazar, düzenlemede eski günü korur.
  final DateTime? spentOn;
  final int? amountKurus;

  /// kullanıcı → ağırlık (Eşit'te hepsi 1)
  final Map<String, int> participants;
  final List<({String name, double qty, int lineTotalKurus, Set<String> people})> items;
  final int discountKurus;
  final int serviceKurus;

  Map<String, dynamic> toJson() => {
        'title': title,
        'payer_id': payerId,
        'split_type': splitType.api,
        'category': category.api,
        if (spentOn != null) 'spent_on': isoDate(spentOn!),
        if (splitType != SplitType.itemized) ...{
          'amount_kurus': amountKurus,
          'participants': [
            for (final e in participants.entries) {'user_id': e.key, 'weight': e.value},
          ],
        } else ...{
          'items': [
            for (final i in items)
              {
                'name': i.name,
                'qty': i.qty,
                'line_total_kurus': i.lineTotalKurus,
                'assignees': [
                  for (final p in i.people) {'user_id': p},
                ],
              },
          ],
          'discount_kurus': discountKurus,
          'service_kurus': serviceKurus,
        },
      };
}
