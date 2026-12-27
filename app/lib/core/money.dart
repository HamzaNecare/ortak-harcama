import 'package:receipt_parser/receipt_parser.dart';

/// Tek bir harcama için üst sınır (sunucuyla aynı): 100 milyon TL.
const maxKurus = 10000000000;

/// Kullanıcının yazdığı tutarı kuruşa çevirir. Geçersizse `null`.
///
/// Kabul edilenler: `125`  `125,5`  `125,50`  `1.250,50`  `12.5`  `₺ 40`
/// Türkçe kuralı: virgül ondalık, nokta binlik ayırıcıdır; yalnızca
/// "12.5" / "12.50" gibi tek noktalı ve 1–2 haneli kesirler ondalık sayılır.
int? parseUserAmount(String input) {
  final s = input.replaceAll(RegExp(r'\s|₺|TL', caseSensitive: false), '');
  if (s.isEmpty) return null;

  int lira;
  var kurusText = '';
  final comma = RegExp(r'^(\d{1,3}(?:\.\d{3})+|\d+)(?:,(\d{1,2}))?$').firstMatch(s);
  final dot = RegExp(r'^(\d+)\.(\d{1,2})$').firstMatch(s);
  if (dot != null) {
    lira = int.parse(dot.group(1)!);
    kurusText = dot.group(2)!;
  } else if (comma != null) {
    lira = int.parse(comma.group(1)!.replaceAll('.', ''));
    kurusText = comma.group(2) ?? '';
  } else {
    return null;
  }
  final kurus = int.parse(kurusText.padRight(2, '0'));
  final value = lira * 100 + kurus;
  return value > maxKurus ? null : value;
}

/// 123456 → `1.234,56 ₺`
String formatTl(int kurus) => '${formatKurus(kurus)} ₺';

const _months = [
  'Ocak', 'Şubat', 'Mart', 'Nisan', 'Mayıs', 'Haziran', //
  'Temmuz', 'Ağustos', 'Eylül', 'Ekim', 'Kasım', 'Aralık',
];

/// "2026-12" → `Aralık 2026`
String monthName(String yearMonth) {
  final [year, month] = yearMonth.split('-');
  return '${_months[int.parse(month) - 1]} $year';
}

/// Tahmin gibi kuruşuna kadar kesin olmayan tutarlar: 85049 → `850 ₺`
String formatTlWhole(int kurus) {
  final text = formatKurus((kurus / 100).round() * 100);
  return '${text.substring(0, text.length - 3)} ₺';
}

/// Haftanın günleri: `14–20 Aralık`, ay değişiyorsa `28 Aralık – 3 Ocak`.
String weekRange(DateTime start, DateTime end) => start.month == end.month
    ? '${start.day}–${end.day} ${_months[end.month - 1]}'
    : '${start.day} ${_months[start.month - 1]} – ${end.day} ${_months[end.month - 1]}';

/// Sunucudan gelen ISO zamanı `16.11.2026` biçiminde gösterir.
String formatDate(DateTime dt) {
  final l = dt.toLocal();
  String two(int n) => n.toString().padLeft(2, '0');
  return '${two(l.day)}.${two(l.month)}.${l.year}';
}

/// Sunucunun beklediği gün: `2026-11-16`.
String isoDate(DateTime d) =>
    '${d.year.toString().padLeft(4, '0')}-'
    '${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
