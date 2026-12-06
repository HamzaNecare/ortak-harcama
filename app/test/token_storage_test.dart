import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:ortak_harcama/core/token_storage.dart';

/// Web'de düz HTTP'de (Web Crypto yok) güvenli deponun davranışı: her çağrı hata verir.
class _BrokenSecureStorage implements FlutterSecureStorage {
  int calls = 0;

  @override
  dynamic noSuchMethod(Invocation invocation) {
    calls++;
    return Future<Never>.error(StateError('crypto.subtle yok'));
  }
}

/// Çalışan güvenli depo (Keystore / Keychain / HTTPS'te web).
class _WorkingSecureStorage implements FlutterSecureStorage {
  final values = <String, String>{};

  @override
  dynamic noSuchMethod(Invocation invocation) {
    final key = invocation.namedArguments[#key] as String;
    switch (invocation.memberName) {
      case #read:
        return Future<String?>.value(values[key]);
      case #write:
        values[key] = invocation.namedArguments[#value] as String;
        return Future<void>.value();
      case #delete:
        values.remove(key);
        return Future<void>.value();
    }
    return super.noSuchMethod(invocation);
  }
}

void main() {
  test('güvenli depo çalışıyorsa anahtar oraya yazılır', () async {
    final secure = _WorkingSecureStorage();
    final storage = TokenStorage(secure);

    await storage.write('tok');
    expect(secure.values['access_token'], 'tok');
    expect(await TokenStorage(secure).read(), 'tok', reason: 'yeniden açılışta okunur');

    await storage.clear();
    expect(secure.values, isEmpty);
  });

  test('güvenli depo yoksa (düz HTTP web) oturum bellekte sürer, hata fırlatılmaz', () async {
    final secure = _BrokenSecureStorage();
    final storage = TokenStorage(secure);

    expect(await storage.read(), isNull);
    await storage.write('tok');
    expect(await storage.read(), 'tok');

    await storage.clear();
    expect(await storage.read(), isNull);
    expect(secure.calls, 1, reason: 'ilk hatadan sonra depo bir daha denenmez');
  });

  test('ilk işlem yazma olsa da bellekteki anahtar korunur', () async {
    final storage = TokenStorage(_BrokenSecureStorage());
    await storage.write('tok');
    expect(await storage.read(), 'tok');
  });
}
