/// OCR motorundan (ML Kit veya sunucudaki Tesseract) gelen tek bir metin satırı.
class OcrLine {
  const OcrLine({
    required this.text,
    required this.left,
    required this.top,
    required this.right,
    required this.bottom,
  });

  final String text;
  final double left;
  final double top;
  final double right;
  final double bottom;

  double get centerY => (top + bottom) / 2;
  double get height => bottom - top;

  factory OcrLine.fromJson(Map<String, dynamic> json) => OcrLine(
        text: json['text'] as String,
        left: (json['left'] as num).toDouble(),
        top: (json['top'] as num).toDouble(),
        right: (json['right'] as num).toDouble(),
        bottom: (json['bottom'] as num).toDouble(),
      );

  Map<String, dynamic> toJson() => {
        'text': text,
        'left': left,
        'top': top,
        'right': right,
        'bottom': bottom,
      };
}

/// Fişten okunan bir kalem. Tutarlar kuruş cinsindendir.
class ReceiptItem {
  const ReceiptItem({
    required this.name,
    required this.lineTotalKurus,
    this.qty = 1,
    int? unitPriceKurus,
    this.confidence = 1,
  }) : unitPriceKurus = unitPriceKurus ?? lineTotalKurus;

  final String name;

  /// Adet veya ağırlık (ör. 0.750 KG). Hesaplamada kullanılmaz, yalnızca gösterim içindir;
  /// para hesabı her zaman [lineTotalKurus] üzerinden yapılır.
  final double qty;
  final int unitPriceKurus;
  final int lineTotalKurus;

  /// 0–1 arası; düşük güvenli satırlar düzeltme ekranında vurgulanır.
  final double confidence;

  Map<String, dynamic> toJson() => {
        'name': name,
        'qty': qty,
        'unitPriceKurus': unitPriceKurus,
        'lineTotalKurus': lineTotalKurus,
        'confidence': confidence,
      };
}

/// Ayrıştırma sonucu: kullanıcı onayına sunulan harcama taslağı.
class ParsedReceipt {
  const ParsedReceipt({
    required this.items,
    this.merchant,
    this.totalKurus,
    this.discountKurus = 0,
    this.serviceKurus = 0,
    this.warnings = const [],
  });

  final List<ReceiptItem> items;

  /// Fişin başındaki işletme adı (harcama başlığı önerisi); bulunamadıysa `null`.
  final String? merchant;

  /// Fişte yazan TOPLAM; okunamadıysa `null`.
  final int? totalKurus;
  final int discountKurus;
  final int serviceKurus;
  final List<String> warnings;

  int get itemsSumKurus => items.fold(0, (sum, i) => sum + i.lineTotalKurus);

  /// Kalemlerden hesaplanan tutar (indirim düşülmüş, servis eklenmiş).
  int get computedTotalKurus => itemsSumKurus - discountKurus + serviceKurus;

  /// Fiş toplamı ile hesaplanan toplam arasındaki fark.
  /// `0` → tutarlı; `null` → fiş toplamı okunamadı. Sıfırdan farklıysa
  /// düzeltme ekranı kalemleri kırmızı işaretler ve kayda izin vermez.
  int? get mismatchKurus =>
      totalKurus == null ? null : totalKurus! - computedTotalKurus;

  bool get isConsistent => mismatchKurus == 0;

  Map<String, dynamic> toJson() => {
        'merchant': merchant,
        'items': items.map((i) => i.toJson()).toList(),
        'totalKurus': totalKurus,
        'discountKurus': discountKurus,
        'serviceKurus': serviceKurus,
        'warnings': warnings,
      };
}
