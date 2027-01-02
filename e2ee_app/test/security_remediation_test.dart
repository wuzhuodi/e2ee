import 'package:e2ee_app/api.dart';
import 'package:e2ee_app/client/lru_attachment_cache.dart';
import 'package:e2ee_app/screen_security.dart';
import 'package:e2ee_app/stores.dart';
import 'package:e2ee_app/vault.dart';
import 'package:flutter/services.dart';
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
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('io.github.wuzhuodi.e2ee/screen_security'),
      (call) async => true,
    );
    SignalStoreKeyRing.setStrictV2Only(false);
    SignalStoreKeyRing.clearKey();
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('io.github.wuzhuodi.e2ee/screen_security'),
      null,
    );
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

    // 公网强制 HTTPS，本地/私有局域网允许 HTTP；省略协议前缀默认补全 https://
    expect(Api.normalizeServerBaseUrl('chat.example.com'), 'https://chat.example.com');
    expect(Api.normalizeServerBaseUrl(' chat.example.com:8443/team/// '), 'https://chat.example.com:8443/team');
    expect(Api.normalizeServerBaseUrl('HTTPS://Chat.Example.com/'), 'https://chat.example.com');
    expect(Api.normalizeServerBaseUrl('http://127.0.0.1:8000/'), 'http://127.0.0.1:8000');
    expect(() => Api.validateServerBaseUrl('https://chat.example.com'), returnsNormally);
    expect(() => Api.validateServerBaseUrl('http://127.0.0.1:8000'), returnsNormally);
    expect(() => Api.validateServerBaseUrl('http://192.168.3.2:8000'), returnsNormally);
    expect(() => Api.validateServerBaseUrl('http://[fd00::1]:8000'), returnsNormally);
    expect(() => Api.validateServerBaseUrl('http://[fe80::1]:8000'), returnsNormally);
    expect(() => Api.validateServerBaseUrl('http://[::ffff:192.168.1.5]:8000'), returnsNormally);
    expect(() => Api.validateServerBaseUrl('http://chat.example.com'), throwsFormatException);
    expect(() => Api.validateServerBaseUrl('ftp://chat.example.com'), throwsFormatException);
    expect(() => Api.validateServerBaseUrl('ws://chat.example.com'), throwsFormatException);
    expect(() => Api.validateServerBaseUrl('://chat.example.com'), throwsFormatException);
    expect(() => Api.validateServerBaseUrl('//chat.example.com'), throwsFormatException);
    expect(() => Api.validateServerBaseUrl('javascript:alert(1)'), throwsFormatException);
    expect(() => Api.validateServerBaseUrl('user:pass@chat.example.com'), throwsFormatException);
  });

  test('LruAttachmentCache zeroes evicted and cleared internal buffers while keeping caller copies intact (S-12 / H-3)', () {
    final cache = LruAttachmentCache(maxTotalBytes: 8);
    cache.put('k1', Uint8List.fromList([1, 2, 3, 4, 5]));
    final internal1 = cache.debugPeekInternalBuffer('k1')!;
    final stored1 = cache.get('k1')!;
    expect(stored1, [1, 2, 3, 4, 5]);

    // 插入 k2 触发驱逐 k1：内部缓冲被原地清零（S-12），调用方已取出的副本不受破坏（H-3）
    cache.put('k2', Uint8List.fromList([6, 7, 8, 9, 10]));
    expect(internal1.every((b) => b == 0), isTrue);
    expect(stored1, [1, 2, 3, 4, 5]);

    final internal2 = cache.debugPeekInternalBuffer('k2')!;
    final stored2 = cache.get('k2')!;
    cache.clear();
    expect(internal2.every((b) => b == 0), isTrue);
    expect(stored2, [6, 7, 8, 9, 10]);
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
    expect(
      () => SignalStoreKeyRing.decryptValue('enc2:AAAA', storageKey: 'k'),
      throwsFormatException,
    );
  });

  test('KdfParams.fromJson clamps out-of-range DoS parameters', () {
    final clamped = KdfParams.fromJson({
      'memory_kib': 999999999,
      'iterations': 999,
      'parallelism': 0,
    });
    expect(clamped.memoryKib, 262144);
    expect(clamped.iterations, 16);
    expect(clamped.parallelism, 1);
  });

  test('ScreenSecurity defaults to both enabled and enforces server forced policy until server changes', () async {
    final def = await ScreenSecurity.readPreferences();
    expect(def.preventScreenshot, isTrue);
    expect(def.preventScreenRecording, isTrue);
    expect(def.serverForced, isFalse);

    await ScreenSecurity.update(preventScreenshot: false);
    final after1 = await ScreenSecurity.readPreferences();
    expect(after1.preventScreenshot, isFalse);
    expect(after1.preventScreenRecording, isTrue);

    // 服务器强制开启后，即使原用户偏好为 false，生效值强制为 true，且用户无法手动关闭
    await ScreenSecurity.applyServerPolicy(
      serverBase: 'https://server-a.example.com',
      forced: true,
    );
    final forcedState = await ScreenSecurity.readPreferences();
    expect(forcedState.serverForced, isTrue);
    expect(forcedState.preventScreenshot, isTrue);
    expect(forcedState.preventScreenRecording, isTrue);

    final rejected = await ScreenSecurity.update(
      preventScreenshot: false,
      preventScreenRecording: false,
    );
    expect(rejected, isFalse);
    final stillForced = await ScreenSecurity.readPreferences();
    expect(stillForced.preventScreenshot, isTrue);
    expect(stillForced.preventScreenRecording, isTrue);

    // 仍在同一服务器时不会解除强制策略
    await ScreenSecurity.clearServerPolicyIfDifferentServer(
      'https://server-a.example.com/',
    );
    expect((await ScreenSecurity.readPreferences()).serverForced, isTrue);

    // 更换到不同服务器后自动解除原服务器强制策略，恢复用户先前的偏好（false / true）
    await ScreenSecurity.clearServerPolicyIfDifferentServer(
      'https://server-b.example.com',
    );
    final afterSwitch = await ScreenSecurity.readPreferences();
    expect(afterSwitch.serverForced, isFalse);
    expect(afterSwitch.preventScreenshot, isFalse);
    expect(afterSwitch.preventScreenRecording, isTrue);

    // 独立强制开关：仅强制禁止截屏时，禁止录屏仍可由用户关闭，禁止截屏不可关闭
    await ScreenSecurity.applyServerPolicy(
      serverBase: 'https://server-c.example.com',
      forceScreenshot: true,
      forceScreenRecording: false,
    );
    final split1 = await ScreenSecurity.readPreferences();
    expect(split1.serverForcedScreenshot, isTrue);
    expect(split1.serverForcedScreenRecording, isFalse);
    expect(split1.preventScreenshot, isTrue);
    expect(split1.preventScreenRecording, isTrue);

    final okDisableSr = await ScreenSecurity.update(preventScreenRecording: false);
    expect(okDisableSr, isTrue);
    final afterSrOff = await ScreenSecurity.readPreferences();
    expect(afterSrOff.preventScreenRecording, isFalse);
    expect(afterSrOff.preventScreenshot, isTrue);

    final rejectDisableSs = await ScreenSecurity.update(preventScreenshot: false);
    expect(rejectDisableSs, isFalse);
    expect((await ScreenSecurity.readPreferences()).preventScreenshot, isTrue);

    // 仅强制禁止录屏时，禁止录屏被锁定为 true，禁止截屏恢复用户偏好 false
    await ScreenSecurity.applyServerPolicy(
      serverBase: 'https://server-c.example.com',
      forceScreenshot: false,
      forceScreenRecording: true,
    );
    final split2 = await ScreenSecurity.readPreferences();
    expect(split2.serverForcedScreenshot, isFalse);
    expect(split2.serverForcedScreenRecording, isTrue);
    expect(split2.preventScreenshot, isFalse);
    expect(split2.preventScreenRecording, isTrue);
  });
}
