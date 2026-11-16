/// Türkçe fiş ayrıştırıcı.
///
/// - Veri modelleri, tutar okuma/biçimlendirme, toplam tutarlılık kontrolü
/// - [ReceiptParser]: OCR satırlarını konuma göre birleştirme ve kural tabanlı ayrıştırma
library;

export 'src/amount.dart';
export 'src/models.dart';
export 'src/parser.dart' show ReceiptParser, foldKeyword, groupIntoRows;
