import 'dart:typed_data';

import 'package:e2ee_app/api.dart';
import 'package:e2ee_app/client/lru_attachment_cache.dart';
import 'package:e2ee_app/screen_security.dart';
import 'package:e2ee_app/stores.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libsignal/libsignal.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUpAll(() async {
    await LibSignal.init();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    SignalStoreKeyRing.setStrictV2Only(false);
    SignalStoreKeyRing.clearKey();
  });

  tearDown(() {
    SignalStoreKeyRing.setStrictV2Only(false);
    SignalStoreKeyRing.clearKey();
  });

  test('Api validates attachmentId, safeShortId, and server URL scheme (S-02/S-14)', () {
    const validId = '0123456789abcdef0123456789abcdef';
    expect(Api.validateAttachmentId(validId), validId);
    expect(() => Api.validateAttachmentId('../etc/passwd'), throwsFormatException);
    expect(() => Api.validateAttachmentId('short'), throwsFormatException);
    expect(() => Api.validateAttachmentId('0123456789abcdef0123456789abcdeG'), throwsFormatException);

    expect(Api.safeShortId('abc'), 'abc');
    expect(Api.safeShortId(validId), '01234567');

    // 公网强制 HTTPS，本地/私有局域网允许 HTTP
    expect(() => Api.validateServerBaseUrl('https://chat.example.com'), returnsNormally);
    expect(() => Api.validateServerBaseUrl('http://127.0.0.1:8000'), returnsNormally);
    expect(() => Api.validateServerBaseUrl('http://192.168.3.2:8000'), returnsNormally);
    expect(() => Api.validateServerBaseUrl('http://chat.example.com'), throwsFormatException);
    expect(() => Api.validateServerBaseUrl('ftp://chat.example.com'), throwsFormatException);
  });

  test('LruAttachmentCache zeroes evicted and cleared buffers (S-12)', () {
    final cache = LruAttachmentCache(maxTotalBytes: 8);
    cache.put('k1', Uint8List.fromList([1, 2, 3, 4, 5]));
    final stored1 = cache.get('k1')!;
    expect(stored1, [1, 2, 3, 4, 5]);

    // 插入 k2 触发驱逐 k1，原缓存副本应被清零
    cache.put('k2', Uint8List.fromList([6, 7, 8, 9, 10]));
    expect(stored1.every((b) => b == 0), isTrue);

    final stored2 = cache.get('k2')!;
    cache.clear();
    expect(stored2.every((b) => b == 0), isTrue);
    expect(cache.length, 0);
    expect(cache.totalBytes, 0);
  });

  test('SignalStoreKeyRing strict mode blocks plaintext fallback (S-10)', () {
    SignalStoreKeyRing.setKey(Uint8List.fromList(List.generate(32, (i) => i + 1)));
    final enc = SignalStoreKeyRing.encryptValue('secret', storageKey: 'k');
    expect(SignalStoreKeyRing.decryptValue(enc, storageKey: 'k'), 'secret');

    SignalStoreKeyRing.setStrictV2Only(true);
    expect(SignalStoreKeyRing.decryptValue(enc, storageKey: 'k'), 'secret');
    expect(
      () => SignalStoreKeyRing.decryptValue('raw-plaintext', storageKey: 'k'),
      throwsFormatException,
    );
  });

  test('ScreenSecurity defaults to both enabled and persists toggles', () async {
    final def = await ScreenSecurity.readPreferences();
    expect(def.preventScreenshot, isTrue);
    expect(def.preventScreenRecording, isTrue);

    await ScreenSecurity.update(preventScreenshot: false);
    final after1 = await ScreenSecurity.readPreferences();
    expect(after1.preventScreenshot, isFalse);
    expect(after1.preventScreenRecording, isTrue);

    await ScreenSecurity.update(preventScreenRecording: false);
    final after2 = await ScreenSecurity.readPreferences();
    expect(after2.preventScreenshot, isFalse);
    expect(after2.preventScreenRecording, isFalse);
  });
}
