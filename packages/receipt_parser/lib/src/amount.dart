/// Türkçe fişlerdeki tutar metnini kuruş cinsinden tamsayıya çevirir.
///
/// Desteklenen biçimler:
///   `12,50`  `*12,50`  `1.234,56`  `12,50 TL`  `₺12,50`  `-5,00`  `12.50`  `15`
///
/// Tanınmayan metin için `null` döner. Kayan noktalı sayı hiç kullanılmaz.
int? parseTurkishAmount(String input) {
  var s = input.trim().replaceAll(RegExp(r'\s+'), '');
  s = s.replaceFirst(RegExp(r'^\*'), '');
  s = s.replaceAll(RegExp(r'(TL|TRY|₺)', caseSensitive: false), '');
  if (s.isEmpty) return null;

  var negative = false;
  if (s.startsWith('-')) {
    negative = true;
    s = s.substring(1);
  }

  int? lira;
  int? kurus;

  final commaDecimal = RegExp(r'^(\d{1,3}(?:\.\d{3})+|\d+),(\d{2})$').firstMatch(s);
  final dotDecimal = RegExp(r'^(\d+)\.(\d{2})$').firstMatch(s);
  final wholeNumber = RegExp(r'^\d+$').firstMatch(s);

  if (commaDecimal != null) {
    lira = int.parse(commaDecimal.group(1)!.replaceAll('.', ''));
    kurus = int.parse(commaDecimal.group(2)!);
  } else if (dotDecimal != null) {
    lira = int.parse(dotDecimal.group(1)!);
    kurus = int.parse(dotDecimal.group(2)!);
  } else if (wholeNumber != null) {
    lira = int.parse(s);
    kurus = 0;
  } else {
    return null;
  }

  final value = lira * 100 + kurus;
  return negative ? -value : value;
}

/// Kuruşu Türkçe biçimde gösterir: 123456 → `1.234,56`.
String formatKurus(int kurus) {
  final negative = kurus < 0;
  final abs = kurus.abs();
  final lira = (abs ~/ 100).toString();
  final rest = (abs % 100).toString().padLeft(2, '0');
  final grouped = lira.replaceAllMapped(
    RegExp(r'(\d)(?=(\d{3})+$)'),
    (m) => '${m[1]}.',
  );
  return '${negative ? '-' : ''}$grouped,$rest';
}
