import 'dart:math';

import 'amount.dart';
import 'models.dart';

/// Türkçe yazar kasa fişlerini (ÖKC) kural tabanlı olarak ayrıştırır.
///
/// İki aşama:
///  1. [groupIntoRows]: OCR satırlarını konumlarına göre fiş satırlarına toplar.
///     ML Kit ürün adlarını ve fiyatları çoğu zaman ayrı bloklar olarak döndürür;
///     aynı yükseklikteki parçalar soldan sağa birleştirilir.
///  2. [parseRows]: her satırı sınıflandırır — başlık, kalem, miktar satırı,
///     indirim, servis, KDV, TOPLAM, ödeme bilgisi.
///
/// Sonuç kesin kabul edilmez: uygulamada kullanıcı onayı zorunludur ve
/// kalemler toplamı fiş toplamıyla karşılaştırılır ([ParsedReceipt.mismatchKurus]).
class ReceiptParser {
  const ReceiptParser();

  ParsedReceipt parseOcr(List<OcrLine> lines) => parseRows(groupIntoRows(uprightLines(lines)));

  /// Satırları zaten ayrılmış düz metin (ör. Tesseract çıktısı, yapıştırılan metin).
  ParsedReceipt parseText(String text) => parseRows(text.split(RegExp(r'\r?\n')));

  ParsedReceipt parseRows(List<String> rawRows) => _RowParser(rawRows).run();
}

// ----------------------------------------------------------------- satır gruplama

/// Fotoğraf yan ya da ters çekilmişse kutuları dik fişe göre döndürür.
///
/// OCR motoru yazıyı her yönde okur ama kutuları fotoğrafın koordinatlarında verir;
/// 90° dönük bir fişte bir satırın parçaları alt alta görünür ve satırlar birleşmez.
/// Satırların çoğunun yazı yönü ([OcrLine.angle]) aynı çeyreğe düşüyorsa koordinatlar
/// o kadar geri döndürülür (90°'nin katları: kayıpsız). Kalan küçük eğikliği
/// [estimateSkew] düzeltir.
List<OcrLine> uprightLines(List<OcrLine> lines) {
  final quarters = <int, int>{};
  for (final l in lines) {
    final a = l.angle;
    if (a == null) continue;
    final q = (a / 90).round() % 4; // 0, 1 (90°), 2 (180°), 3 (−90°)
    quarters[q] = (quarters[q] ?? 0) + 1;
  }
  final voted = quarters.values.fold(0, (s, n) => s + n);
  if (voted == 0) return lines;
  final top = quarters.entries.reduce((a, b) => a.value >= b.value ? a : b);
  if (top.key == 0 || top.value < voted * 0.6) return lines;

  // (x, y) noktasını yazı yönü kadar geri döndür: x' = x·cos a + y·sin a, y' = −x·sin a + y·cos a
  final (cos, sin) = switch (top.key) { 1 => (0, 1), 2 => (-1, 0), _ => (0, -1) };
  return [
    for (final l in lines)
      () {
        final xs = [l.left * cos + l.top * sin, l.right * cos + l.bottom * sin];
        final ys = [-l.left * sin + l.top * cos, -l.right * sin + l.bottom * cos];
        return OcrLine(
          text: l.text,
          left: xs.reduce(min),
          right: xs.reduce(max),
          top: ys.reduce(min),
          bottom: ys.reduce(max),
          angle: l.angle == null ? null : l.angle! - top.key * 90,
        );
      }(),
  ];
}

/// Fotoğrafın eğikliğini tahmin eder: satırlar boyunca y'nin x'e göre değişimi (dy/dx).
///
/// Fişteki sola dayalı satırların SOL KENARLARI dikey bir çizgi oluşturur; fotoğraf
/// θ kadar dönmüşse bu çizgi dx/dy = −tanθ eğimini alır, yatay satırlar ise
/// dy/dx = tanθ eğimiyle kayar. Eğim, ardışık sol-kenar noktaları arasındaki
/// eğimlerin ORTANCASI ile bulunur (ortalanmış başlıklar gibi aykırı değerlere dayanıklı).
double estimateSkew(List<OcrLine> parts, double lineHeight) {
  if (parts.length < 4) return 0;
  final minLeft = parts.map((p) => p.left).reduce(min);
  // Sol sütun: sol kenarı en soldakine birkaç satır yüksekliği kadar yakın olanlar
  final column = parts.where((p) => p.left <= minLeft + 3 * lineHeight).toList()
    ..sort((a, b) => a.centerY.compareTo(b.centerY));
  final slopes = <double>[];
  for (var i = 1; i < column.length; i++) {
    final dy = column[i].centerY - column[i - 1].centerY;
    if (dy < lineHeight * 0.8) continue;
    slopes.add((column[i].left - column[i - 1].left) / dy);
  }
  if (slopes.length < 3) return 0;
  slopes.sort();
  final dxPerDy = slopes[slopes.length ~/ 2];
  return (-dxPerDy).clamp(-0.15, 0.15); // ≈ ±8,5°'den fazlası güvenilmez
}

/// OCR parçalarını fiş satırlarına toplar: eğiklik düzeltilmiş dikey merkezleri,
/// satır yüksekliğinin yarısından yakın olan parçalar aynı satıra konur.
List<String> groupIntoRows(List<OcrLine> lines) {
  final parts = lines.where((l) => l.text.trim().isNotEmpty).toList();
  if (parts.isEmpty) return const [];

  final heights = parts.map((l) => l.height).toList()..sort();
  final lineHeight = heights[heights.length ~/ 2];
  final tolerance = lineHeight * 0.5;
  final skew = estimateSkew(parts, lineHeight);
  double y(OcrLine l) => l.centerY - skew * (l.left + l.right) / 2;

  parts.sort((a, b) => y(a).compareTo(y(b)));
  final rows = <List<OcrLine>>[];
  final centers = <double>[];
  for (final part in parts) {
    if (rows.isNotEmpty && (y(part) - centers.last).abs() <= tolerance) {
      rows.last.add(part);
      final n = rows.last.length;
      centers[centers.length - 1] = (centers.last * (n - 1) + y(part)) / n;
    } else {
      rows.add([part]);
      centers.add(y(part));
    }
  }
  return [
    for (final row in rows)
      (row..sort((a, b) => a.left.compareTo(b.left))).map((l) => l.text.trim()).join(' '),
  ];
}

// ------------------------------------------------------------------- yardımcılar

/// Anahtar kelime karşılaştırması için: büyük harf, Türkçe karakterler ASCII'ye,
/// OCR'ın harf yerine okuduğu rakamlar harfe (T0PLAM → TOPLAM).
String foldKeyword(String s) {
  var out = s.toUpperCase();
  const map = {'İ': 'I', 'Ş': 'S', 'Ğ': 'G', 'Ü': 'U', 'Ö': 'O', 'Ç': 'C', '0': 'O', '1': 'I'};
  map.forEach((k, v) => out = out.replaceAll(k, v));
  return out;
}

/// Birim fiyat: akaryakıtta kuruşun altı da yazılır (39,430 TL/LT) → en yakın kuruş.
int? _unitPrice(String token) {
  final m = RegExp(r'^(\d{1,3}(?:\.\d{3})*|\d+)[.,](\d{3})$').firstMatch(token);
  if (m == null) return parseTurkishAmount(token);
  return (int.parse(m[1]!.replaceAll('.', '')) * 100 + int.parse(m[2]!) / 10).round();
}

/// Harflerin arasına karışmış sıfırları O yapar (0TOPARK → OTOPARK, S0GANLI → SOGANLI).
/// Yalnızca harf ve 0'dan oluşan, en az üç harfli parçalara dokunur: 1LT, 500GR, D100 değişmez.
String _fixLetters(String token) {
  if (!token.contains('0')) return token;
  if (!RegExp(r'^[A-Za-zÇĞİÖŞÜçğıöşü0]+$').hasMatch(token)) return token;
  if (RegExp('[A-Za-zÇĞİÖŞÜçğıöşü]').allMatches(token).length < 3) return token;
  return token.replaceAll('0', 'O');
}

/// Sayı gibi görünen bir parçadaki OCR harf karışıklıklarını düzeltir (*34,5O → *34,50).
String _fixDigits(String token) {
  if (!RegExp(r'^[*\-]?[\dOoIlSB.,]+$').hasMatch(token)) return token;
  if (RegExp(r'\d').allMatches(token).length < 2) return token;
  return token
      .replaceAll(RegExp('[Oo]'), '0')
      .replaceAll(RegExp('[Il]'), '1')
      .replaceAll('S', '5')
      .replaceAll('B', '8');
}

final _amountAtEnd = RegExp(
  r'(?:^|\s|(?=\*))(\*?\s?-?\s?\*?\d{1,3}(?:\.\d{3})*,\d{2}|\*?-?\d+\.\d{2})\s*(?:TL|₺)?$',
);
final _qtyRow = RegExp(
  r'^(\d+(?:[.,]\s?\d{1,3})?)\.?\s*(?:AD|ADET|ACET|KG|GR|LT|L)?\.?\s*[Xx*]\s*\*?'
  r'(\d{1,3}(?:\.\d{3})*,\d{2,3}|\d+\.\d{2,3})(?!\d)',
  caseSensitive: false,
);

/// Ürün adının sonuna karışmış, yanlış okunmuş KDV oranı: %08 → S08, 508, Z08, X8; %18 → #18.
/// Türkiye'deki oranlar 0, 1, 8, 10, 18, 20. Önek olmadan yalnızca başında 0 olanlar
/// (08, 01) silinir: "KREMA 20" gibi gerçek ürün adlarına dokunulmaz.
final _misreadVat = RegExp(
  r'\s+(?:[%SsZzXxKkM#]\s?[.,]?\s?0?(?:0|1|8|10|18|20)|0[018]|[235678](?:0[018]|10|18|20)|88)$',
);
final _kdvToken = RegExp(r'\(?%\s?\d{1,2}\)?|\bKDV\s*%?\s?\d{1,2}\b', caseSensitive: false);
final _barcodePrefix = RegExp(r'^\d{8,14}\s+');
final _trailingQty = RegExp(r'\s+(\d{1,2})\s*(?:AD|ADET)\.?$', caseSensitive: false);
final _leadingQty = RegExp(r'^(\d{1,2})\s*(?:AD|ADET|X)\.?\s+', caseSensitive: false);

const _headerKeys = [
  'TARIH',
  'SAAT',
  'FIS NO',
  'FIS',
  'Z NO',
  'EKU',
  'VKN',
  'V.D',
  'VD:',
  'VERGI',
  'MERSIS',
  'TEL',
  'KASIYER',
  'MASA',
  'ADISYON',
  'GARSON',
  'TCKN',
  'BELGE',
  'ETTN',
];
const _paymentKeys = [
  'NAKIT',
  'KREDI',
  'KART',
  'PARA USTU',
  'ODENEN',
  'BANKA',
  'PROVIZYON',
  'ONAY',
  'POS',
];

class _Row {
  _Row(this.raw) {
    final cleaned = raw
        // Tutar önündeki yıldız çoğu zaman ×, #, + ya da $ okunur: "#900,00" → "*900,00"
        .replaceAllMapped(RegExp(r'(^|\s)[×#+$x](?=\d+[,.]\s?\d{2}\b)'), (m) => '${m[1]}*')
        .replaceAllMapped(RegExp(r'(\d)\s*([,.])\s*(\d{2})\b'), (m) => '${m[1]}${m[2]}${m[3]}')
        // Yıldızlı tutarda kuruş ayırıcısı boşluk ya da tire okunabilir: "*626 00", "*200-00"
        .replaceAllMapped(RegExp(r'(\*\d{1,6})[ \-](\d{2})$'), (m) => '${m[1]},${m[2]}')
        // Tutardan sonra yazılmış KDV oranı: "*200.00 %20"
        .replaceFirstMapped(RegExp(r'(\d)\s+%\s?\d{1,2}$'), (m) => m[1]!)
        .replaceAll(RegExp(r'\s+'), ' ')
        .trim();
    // Son parçadaki OCR harf hatalarını düzelt
    final tokens = cleaned.split(' ');
    if (tokens.isNotEmpty) {
      final fixed = _fixDigits(tokens.last);
      fixedDigits = fixed != tokens.last;
      tokens[tokens.length - 1] = fixed;
    }
    text = tokens.join(' ');

    final m = _amountAtEnd.firstMatch(text);
    if (m != null) {
      final token = m.group(1)!.replaceAll(RegExp(r'[\s*]'), '');
      amount = parseTurkishAmount(token);
      label = text.substring(0, m.start).trim();
    } else {
      label = text;
    }
    key = foldKeyword(label);
    letters = key.replaceAll(RegExp('[^A-Z]'), '');
  }

  final String raw;
  late final String text;
  late final String label; // tutar çıkarılmış metin
  late final String key; // anahtar kelime karşılaştırması için
  late final String letters; // yalnızca harfler: "TOPL AM" → "TOPLAM"
  int? amount;
  bool fixedDigits = false;

  bool get hasLetters => RegExp(r'[A-Za-zÇĞİÖŞÜçğıöşü]{2,}').hasMatch(label);
  bool has(String k) => RegExp('(^|[^A-Z])${RegExp.escape(k)}').hasMatch(key);
  bool startsWith(String k) => key.startsWith(k);

  // Anahtar kelimelerin sık OCR hataları: KDV → KDY/KDU, TOPLAM → TOPL AM/TOPLM/TOPAM
  bool get isVat => RegExp(r'^(TOP)?KD[VUYW]').hasMatch(letters) || has('TOPLAM KDV');
  bool get isSubtotal => letters.startsWith('ARATOP');
  bool get isTotal =>
      startsWith('TOPLAM') ||
      startsWith('GENEL TOPLAM') ||
      RegExp(r'^(GENEL)?TOP(LAM|LM|AM|LAN|L)?$').hasMatch(letters);
}

class _MutableItem {
  _MutableItem(this.name, this.lineTotal, this.qty, this.unitPrice, this.confidence);

  String name;
  int lineTotal;
  double qty;
  int unitPrice;
  double confidence;

  ReceiptItem freeze() => ReceiptItem(
        name: name,
        lineTotalKurus: lineTotal,
        qty: qty,
        unitPriceKurus: unitPrice,
        confidence: confidence,
      );
}

class _RowParser {
  _RowParser(List<String> raw)
      : rows = [
          for (final r in raw)
            if (r.trim().isNotEmpty) _Row(r)
        ];

  final List<_Row> rows;
  final items = <_MutableItem>[];
  final warnings = <String>[];
  String? merchant;
  int? total;
  int discount = 0;
  int service = 0;

  ({double qty, int unit})? pendingQty;
  bool afterTotal = false;
  bool totalOnNextRow = false;
  bool lastWasItem = false;

  /// Tutarı olmayan ürün adı: tutar alt satırda tek başına gelebilir ("LİMON KG" / "*3,74").
  String? pendingName;

  /// Tutarsız "TOPKDV" satırı: KDV tutarı alt satıra kayar (çoğu zaman TOPLAM'ın yanına).
  bool vatOnNextRow = false;

  ParsedReceipt run() {
    for (final row in rows) {
      _handle(row);
    }
    if (items.isEmpty) warnings.add('Fişte kalem bulunamadı');
    if (total == null) warnings.add('Fiş toplamı okunamadı');

    final receipt = ParsedReceipt(
      merchant: merchant,
      items: [for (final i in items) i.freeze()],
      totalKurus: total,
      discountKurus: discount,
      serviceKurus: service,
      warnings: warnings,
    );
    final diff = receipt.mismatchKurus;
    if (diff != null && diff != 0) {
      warnings.add(
        'Kalemlerin toplamı fiş toplamından ${formatKurus(diff.abs())} TL '
        '${diff > 0 ? 'eksik' : 'fazla'}',
      );
    }
    return receipt;
  }

  void _handle(_Row row) {
    final wasItem = lastWasItem;
    lastWasItem = false;
    final name = pendingName;
    pendingName = null;
    final vatAbove = vatOnNextRow;
    vatOnNextRow = false;

    // TOPLAM yazısı ile tutar ayrı satırlara düştüyse
    if (totalOnNextRow) {
      totalOnNextRow = false;
      if (row.amount != null && !row.hasLetters) {
        total = row.amount;
        return;
      }
    }
    if (afterTotal) return; // ödeme bilgileri, para üstü vb.

    if (row.isVat) {
      vatOnNextRow = row.amount == null;
      return;
    }
    if (row.isSubtotal) return;
    if (row.isTotal) {
      afterTotal = true;
      if (row.amount != null) {
        total = row.amount!.abs();
        // Üstteki KDV'nin tutarı buraya kaydıysa asıl toplam alt satırdadır; yoksa bu kalır.
        totalOnNextRow = vatAbove;
      } else {
        totalOnNextRow = true;
      }
      return;
    }
    if (vatAbove && row.amount != null && !row.hasLetters) return; // KDV tutarı

    if (row.amount != null && (row.has('INDIRIM') || row.has('ISKONTO') || row.has('KAMPANYA'))) {
      final value = row.amount!.abs();
      // Kalemin hemen altındaki indirim o kaleme aittir (market fişlerinde yaygın)
      if (wasItem && items.last.lineTotal >= value) {
        items.last.lineTotal -= value;
        items.last.confidence = items.last.confidence.clamp(0, 0.9);
      } else {
        discount += value;
      }
      return;
    }
    if (row.amount != null &&
        (row.has('SERVIS') || row.has('SERVICE') || row.has('HIZMET') || row.has('BAHSIS'))) {
      service += row.amount!.abs();
      return;
    }

    if (_paymentKeys.any(row.has) || _paymentKeys.contains(row.letters)) return;

    // Miktar satırı: "2 AD X 12,50" / "0,745 KG X 49,90"
    final q = _qtyRow.firstMatch(row.text);
    if (q != null) {
      final rest = row.text.substring(q.end).replaceAll(_amountAtEnd, '').trim();
      if (!RegExp(r'[A-Za-zÇĞİÖŞÜçğıöşü]{3,}').hasMatch(rest)) {
        final qty = double.tryParse(q.group(1)!.replaceAll(' ', '').replaceAll(',', '.'));
        final unit = _unitPrice(q.group(2)!);
        if (qty != null && unit != null) pendingQty = (qty: qty, unit: unit);
        return;
      }
    }

    if (row.amount == null) {
      if (!row.hasLetters || _isHeader(row)) {
        // Yalnızca KDV oranı ("%01") ad ile tutarın arasına girebilir
        if (RegExp(r'^[%SZ#]?\s?\d{1,2}$').hasMatch(row.text)) pendingName = name;
        return;
      }
      if (merchant == null && items.isEmpty) {
        merchant = row.label;
      } else if (RegExp(r'[A-Za-zÇĞİÖŞÜçğıöşü]{3,}').hasMatch(row.label)) {
        pendingName = row.label;
      }
      return;
    }
    if (_isHeader(row) || row.amount! <= 0) return;
    if (!row.hasLetters) {
      if (name == null) return;
      _addItem(row, name: name);
    } else {
      _addItem(row);
    }
    lastWasItem = true;
  }

  bool _isHeader(_Row row) => _headerKeys.any(row.has);

  void _addItem(_Row row, {String? name}) {
    final raw = (name ?? row.label).replaceAll(_kdvToken, '').replaceFirst(_barcodePrefix, '');
    var cleaned = raw.trim().replaceFirst(_misreadVat, '').split(' ').map(_fixLetters).join(' ');
    var qty = 1.0;
    var unit = row.amount!;
    var confidence = row.fixedDigits ? 0.8 : 1.0;

    final pending = pendingQty;
    pendingQty = null;
    final inlineTrailing = _trailingQty.firstMatch(cleaned);
    final inlineLeading = _leadingQty.firstMatch(cleaned);
    if (pending != null) {
      qty = pending.qty;
      unit = pending.unit;
      // qty × birim fiyat ≈ satır tutarı (tartılı ürünlerde ±1 kuruş yuvarlama)
      final expected = (qty * unit).round();
      if ((expected - row.amount!).abs() > 1) confidence = 0.6;
    } else if (inlineTrailing != null || inlineLeading != null) {
      final m = (inlineTrailing ?? inlineLeading)!;
      qty = double.parse(m.group(1)!);
      cleaned = cleaned.replaceFirst(m.group(0)!, inlineLeading != null ? '' : '').trim();
      if (qty > 0) unit = (row.amount! / qty).round();
    }

    cleaned = cleaned.replaceAll(RegExp(r'\s{2,}'), ' ').trim();
    if (cleaned.length < 2) confidence = confidence.clamp(0, 0.5);
    items.add(_MutableItem(cleaned, row.amount!, qty, unit, confidence));
  }
}
