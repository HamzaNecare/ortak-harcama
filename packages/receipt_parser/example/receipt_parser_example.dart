import 'package:receipt_parser/receipt_parser.dart';

void main() {
  final total = parseTurkishAmount('*1.234,56');
  print('Kuruş: $total → ${formatKurus(total!)} TL');
}
