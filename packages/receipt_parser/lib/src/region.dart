import 'dart:math';

import 'models.dart';

/// Fotoğraftaki yazı alanı (piksel) ve yazının yönü (derece, [OcrLine.angle] ile aynı anlam).
///
/// Yapay zekâ modelleri yan çekilmiş yazıda çok hata yapar. Cihazdaki OCR yönü zaten bulduğu
/// için sunucuya gönderilir; sunucu fotoğrafı buna göre kırpar ve düzeltir
/// (backend/app/receipts/image.py).
class TextRegion {
  const TextRegion({
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
    required this.angle,
  });

  final double left;
  final double top;
  final double right;
  final double bottom;
  final double angle;

  Map<String, dynamic> toJson() => {
        'left': left,
        'top': top,
        'right': right,
        'bottom': bottom,
        'angle': angle,
      };
}

/// OCR satırlarından yazı alanını çıkarır; satır ya da yön bilgisi yoksa `null`.
TextRegion? textRegion(List<OcrLine> lines) {
  final directed = lines.where((l) => l.angle != null).toList();
  // Çok kısa parçalar (fişin yanındaki klavye tuşu gibi) alanı büyütmesin, yönü bozmasın
  final long = directed.where((l) => l.text.length >= 5).toList();
  final used = long.isEmpty ? directed : long;
  if (used.isEmpty) return null;

  double offset(OcrLine l, int quarter) => (l.angle! - quarter * 90 + 180) % 360 - 180;
  int votes(int quarter) =>
      used.where((l) => offset(l, quarter).abs() < 45).fold(0, (sum, l) => sum + l.text.length);
  final quarter = [0, 1, 2, 3].reduce((a, b) => votes(a) >= votes(b) ? a : b);
  final tilts = [
    for (final l in used)
      if (offset(l, quarter).abs() < 45) offset(l, quarter),
  ]..sort();
  final tilt = tilts.isEmpty ? 0.0 : tilts[tilts.length ~/ 2];
  final angle = quarter * 90 + tilt;

  return TextRegion(
    left: max(0, used.map((l) => l.left).reduce(min)),
    top: max(0, used.map((l) => l.top).reduce(min)),
    right: max(0, used.map((l) => l.right).reduce(max)),
    bottom: max(0, used.map((l) => l.bottom).reduce(max)),
    angle: angle > 180 ? angle - 360 : angle,
  );
}
