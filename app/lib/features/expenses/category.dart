import 'package:material_ui/material_ui.dart';

/// Harcama kategorisi; kullanıcı elle seçer, seçmezse "Diğer" kalır.
enum ExpenseCategory {
  groceries('GROCERIES', 'Market', Icons.shopping_basket_outlined),
  dining('DINING', 'Yeme içme', Icons.restaurant_outlined),
  housing('HOUSING', 'Kira ve ev', Icons.home_outlined),
  bills('BILLS', 'Faturalar', Icons.receipt_outlined),
  transport('TRANSPORT', 'Ulaşım', Icons.directions_bus_outlined),
  travel('TRAVEL', 'Tatil', Icons.luggage_outlined),
  leisure('LEISURE', 'Eğlence', Icons.local_activity_outlined),
  other('OTHER', 'Diğer', Icons.more_horiz);

  const ExpenseCategory(this.api, this.label, this.icon);

  final String api;
  final String label;
  final IconData icon;

  /// Sunucu ileride yeni bir kategori eklerse eski uygulama çökmesin: "Diğer" sayılır.
  static ExpenseCategory fromApi(String? v) =>
      values.firstWhere((c) => c.api == v, orElse: () => other);
}
