import 'package:flutter_test/flutter_test.dart';
import 'package:ortak_harcama/core/config.dart';

void main() {
  test('same-origin: API sayfanın kökeninde /api altında', () {
    expect(
      AppConfig.resolve('same-origin', Uri.parse('https://abc-def.trycloudflare.com/#/login')),
      'https://abc-def.trycloudflare.com/api',
    );
    expect(
      AppConfig.resolve('same-origin', Uri.parse('http://192.168.1.156:8080/')),
      'http://192.168.1.156:8080/api',
    );
  });

  test('açık adres verilirse olduğu gibi kullanılır', () {
    expect(
      AppConfig.resolve('http://192.168.1.156:8000', Uri.parse('http://x/')),
      'http://192.168.1.156:8000',
    );
  });
}
