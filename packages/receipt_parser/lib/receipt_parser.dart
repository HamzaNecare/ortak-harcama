/// Türkçe fiş ayrıştırıcı.
///
/// - Veri modelleri, tutar okuma/biçimlendirme, toplam tutarlılık kontrolü
/// - [ReceiptParser]: OCR satırlarını konuma göre birleştirme ve kural tabanlı ayrıştırma
library;

export 'src/amount.dart';
export 'src/models.dart';
export 'src/evaluation.dart';
export 'src/parser.dart' show ReceiptParser, estimateSkew, foldKeyword, groupIntoRows, uprightLines;
export 'src/region.dart';
