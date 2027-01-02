import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:e2ee_app/account_storage.dart';
import 'package:e2ee_app/api.dart';
import 'package:e2ee_app/chat_client.dart';
import 'package:e2ee_app/error_utils.dart';
import 'package:e2ee_app/stores.dart';
import 'package:e2ee_app/vault.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libsignal/libsignal.dart';

class _MemKvStore implements VaultKvStore {
  final Map<String, String> data = {};

  @override
  Future<bool> containsKey(String key) async => data.containsKey(key);

  @override
  Future<void> delete(String key) async => data.remove(key);

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;
}

/// 模拟 Android Keystore / iOS Keychain 硬件绑定生物密钥。
class _FakeHardwareBio implements BiometricAdapter {
  bool available = true;
  bool shouldAuth = true;
  bool invalidated = false;
  final Map<String, Uint8List> hardwareVault = {};

  @override
  Future<bool> isAvailable() async => available;

  @override
  Future<Map<String, dynamic>> wrapDek({
    required String alias,
    required Uint8List dek,
    required String reason,
  }) async {
    if (!available || !shouldAuth) {
      throw const VaultBiometricFailedException();
    }
    hardwareVault[alias] = Uint8List.fromList(dek);
    invalidated = false;
    return {'storedInKeychain': true};
  }

  @override
  Future<Uint8List> unwrapDek({
    required String alias,
    required Map<String, dynamic> wrappedMeta,
    required String reason,
  }) async {
    if (invalidated || !hardwareVault.containsKey(alias)) {
      hardwareVault.remove(alias);
      throw const VaultBiometricInvalidatedException();
    }
    if (!shouldAuth) {
      throw const VaultBiometricFailedException();
    }
    return Uint8List.fromList(hardwareVault[alias]!);
  }

  @override
  Future<void> deleteKey(String alias) async {
    hardwareVault.remove(alias);
  }
}

void main() {
  const fastKdf = KdfParams(memoryKib: 1024, iterations: 1, parallelism: 1);

  setUpAll(() async {
    await LibSignal.init();
  });

  group('VaultPrefs warm-start semantics', () {
    test('defaults to false and ignores legacy require_unlock_on_launch key',
        () {
      const defaults = VaultPrefs();
      expect(defaults.skipUnlockOnWarmStart, isFalse);

      final fromLegacy = VaultPrefs.fromJson({
        'require_unlock_on_launch': true,
        'auto_lock_seconds': 60,
      });
      expect(fromLegacy.skipUnlockOnWarmStart, isFalse);
      expect(fromLegacy.autoLockSeconds, 60);

      final roundtrip = VaultPrefs.fromJson(
        defaults.copyWith(skipUnlockOnWarmStart: true).toJson(),
      );
      expect(roundtrip.skipUnlockOnWarmStart, isTrue);
    });
  });

  group('VaultManager & SignalStoreKeyRing', () {
    test(
        'createVault, unlock, wrong password progressive backoff, lock zeroes keys',
        () async {
      final store = _MemKvStore();
      var now = DateTime(2026, 12, 22, 12, 0, 0);
      final vm = VaultManager(
        store: store,
        biometrics: _FakeHardwareBio(),
        defaultKdfParams: fastKdf,
        clock: () => now,
      );

      final s1 = await vm.createVault('1', 'MasterPass#2026');
      expect(await vm.hasVault('1'), isTrue);
      expect(store.data.containsKey('db_key_1'), isFalse);
      expect(store.data.containsKey('db_key'), isFalse);

      // Refuses overwriting existing vault
      await expectLater(
        vm.createVault('1', 'AnotherPass#2026'),
        throwsStateError,
      );

      final dbKey1 = s1.dbSubkeyHex;
      final sigKey1 = s1.signalSubkey;
      expect(dbKey1.length, 64);
      expect(sigKey1.length, 32);
      expect(s1.dbSubkey, isNot(equals(sigKey1)));

      // A second caller observes the backoff recorded by the first caller.
      await Future.wait([
        expectLater(
          vm.unlock('1', 'WrongPass#2026'),
          throwsA(isA<VaultWrongPasswordException>()),
        ),
        expectLater(
          vm.unlock('1', 'MasterPass#2026'),
          throwsA(isA<VaultRateLimitedException>()),
        ),
      ]);
      expect(vm.masterBackoffRemainingSeconds('1'), 1);

      // Advance clock past backoff -> correct password unlocks & resets backoff
      now = now.add(const Duration(seconds: 2));
      final s2 = await vm.unlock('1', 'MasterPass#2026');
      expect(s2.dbSubkeyHex, dbKey1);
      expect(s2.signalSubkey, sigKey1);
      expect(vm.masterBackoffRemainingSeconds('1'), 0);

      // Lock zeroes memory and blocks further access
      s1.lock();
      expect(s1.isLocked, isTrue);
      expect(() => s1.dbSubkey, throwsStateError);
      expect(() => s1.signalSubkey, throwsStateError);
      s2.lock();
    });

    test('changePassword re-wraps same DEK without changing subkeys', () async {
      final store = _MemKvStore();
      var now = DateTime(2026, 12, 22, 12, 0, 0);
      final vm = VaultManager(
        store: store,
        biometrics: _FakeHardwareBio(),
        defaultKdfParams: fastKdf,
        clock: () => now,
      );

      final s1 = await vm.createVault('1', 'OldMaster#1234');
      final origDbHex = s1.dbSubkeyHex;
      final origSig = s1.signalSubkey;
      s1.lock();

      await vm.changePassword('1', 'OldMaster#1234', 'NewMaster#5678');

      await expectLater(
        vm.unlock('1', 'OldMaster#1234'),
        throwsA(isA<VaultWrongPasswordException>()),
      );

      now = now.add(const Duration(seconds: 5));
      final s2 = await vm.unlock('1', 'NewMaster#5678');
      expect(s2.dbSubkeyHex, origDbHex);
      expect(s2.signalSubkey, origSig);
      s2.lock();
    });

    test(
        'PIN requires 6~8 digits, wipes after 5 crypto failures, and JSON corruption does not consume attempts',
        () async {
      final store = _MemKvStore();
      final vm = VaultManager(
        store: store,
        biometrics: _FakeHardwareBio(),
        defaultKdfParams: fastKdf,
      );

      final s1 = await vm.createVault('1', 'MasterPass#2026');
      final origDbHex = s1.dbSubkeyHex;
      s1.lock();

      // Rejects weak 4-digit PIN
      await expectLater(
        vm.enablePinUnlock('1', 'MasterPass#2026', '2580'),
        throwsArgumentError,
      );

      // Accepts 6-digit PIN
      await vm.enablePinUnlock('1', 'MasterPass#2026', '258096');
      expect(await vm.hasPinUnlock('1'), isTrue);

      final sPin = await vm.unlockWithPin('1', '258096');
      expect(sPin.dbSubkeyHex, origDbHex);
      sPin.lock();

      // Corrupted JSON throws FormatException and does NOT decrement attempts
      final validMeta = store.data['pin_wrapped_dek_1']!;
      store.data['pin_wrapped_dek_1'] = '{corrupted json';
      await expectLater(
        vm.unlockWithPin('1', '258096'),
        throwsFormatException,
      );
      expect(await vm.pinRemainingAttempts('1'), 5);
      store.data['pin_wrapped_dek_1'] = validMeta;

      // 4 wrong attempts throw VaultWrongPinException with countdown
      for (var i = 1; i <= 4; i++) {
        await expectLater(
          vm.unlockWithPin('1', '000000'),
          throwsA(
            isA<VaultWrongPinException>()
                .having((e) => e.remainingAttempts, 'remaining', 5 - i),
          ),
        );
      }
      expect(await vm.hasPinUnlock('1'), isTrue);

      // 5th failure deletes pin_wrapped_dek and forces master password fallback
      await expectLater(
        vm.unlockWithPin('1', '000000'),
        throwsA(isA<VaultPinLockedException>()),
      );
      expect(await vm.hasPinUnlock('1'), isFalse);
      expect(store.data.containsKey('pin_wrapped_dek_1'), isFalse);

      // Master password still unlocks seamlessly
      final sMaster = await vm.unlock('1', 'MasterPass#2026');
      expect(sMaster.dbSubkeyHex, origDbHex);
      sMaster.lock();
    });

    test(
        'hardware biometric unlock survives transient cancel and auto-invalidates on enrollment change',
        () async {
      final store = _MemKvStore();
      final bio = _FakeHardwareBio();
      final vm = VaultManager(
        store: store,
        biometrics: bio,
        defaultKdfParams: fastKdf,
      );

      final s1 = await vm.createVault('1', 'MasterPass#2026');
      final origDbHex = s1.dbSubkeyHex;
      s1.lock();

      await vm.enableBiometricUnlock('1', 'MasterPass#2026');
      expect(await vm.hasBiometricUnlock('1'), isTrue);
      // No plaintext bio_wrap_secret stored in KV!
      expect(store.data.containsKey('bio_wrap_secret_1'), isFalse);

      // Transient cancel does NOT wipe slot
      bio.shouldAuth = false;
      await expectLater(
        vm.unlockWithBiometrics('1'),
        throwsA(isA<VaultBiometricFailedException>()),
      );
      expect(await vm.hasBiometricUnlock('1'), isTrue);

      // Retry succeeds
      bio.shouldAuth = true;
      final sBio = await vm.unlockWithBiometrics('1');
      expect(sBio.dbSubkeyHex, origDbHex);
      sBio.lock();

      // Enrollment change (new fingerprint added) -> hardware key invalidated & slot cleared
      bio.invalidated = true;
      await expectLater(
        vm.unlockWithBiometrics('1'),
        throwsA(isA<VaultBiometricInvalidatedException>()),
      );
      expect(await vm.hasBiometricUnlock('1'), isFalse);
    });

    test('legacy key migration deletes plaintext db_key and wipeVault clears all',
        () async {
      final store = _MemKvStore();
      store.data['db_key_1'] = '0123456789abcdef' * 4;
      store.data['db_key'] = 'fedcba9876543210' * 4;

      final vm = VaultManager(
        store: store,
        biometrics: _FakeHardwareBio(),
        defaultKdfParams: fastKdf,
      );

      expect(await vm.hasLegacyPlainKey('1'), isTrue);
      final mig = await vm.migrateLegacyKey('1', 'MigratedPass#99');
      expect(mig.legacyDbKeyHex, '0123456789abcdef' * 4);
      await vm.deleteLegacyPlainKeys('1');
      expect(store.data.containsKey('db_key_1'), isFalse);
      // M-4: 默认保留全局 db_key 防止破坏同设备其他未迁移旧账号
      expect(store.data.containsKey('db_key'), isTrue);
      await vm.deleteLegacyPlainKeys('1', deleteLegacyGlobalKey: true);
      expect(store.data.containsKey('db_key'), isFalse);
      expect(await vm.hasVault('1'), isTrue);
      mig.session.lock();

      await vm.wipeVault('1');
      expect(store.data.isEmpty, isTrue);
    });

    test(
        'SignalStoreKeyRing binds AAD (enc2:), blocks wrong storageKey, and reads legacy enc1:',
        () async {
      final store = _MemKvStore();
      final vm = VaultManager(
        store: store,
        biometrics: _FakeHardwareBio(),
        defaultKdfParams: fastKdf,
      );
      final s = await vm.createVault('1', 'MasterPass#2026');

      SignalStoreKeyRing.clearKey();
      expect(
        () => SignalStoreKeyRing.encryptValue('secret', storageKey: '1/id'),
        throwsStateError,
      );

      SignalStoreKeyRing.setKey(s.signalSubkey);
      final enc2 = SignalStoreKeyRing.encryptValue(
        'my-identity-private-key',
        storageKey: '1/identity',
      );
      expect(enc2.startsWith('enc2:'), isTrue);
      expect(enc2.contains('my-identity-private-key'), isFalse);
      expect(
        SignalStoreKeyRing.decryptValue(enc2, storageKey: '1/identity'),
        'my-identity-private-key',
      );

      // Cross-key swap must fail AAD authentication
      expect(
        () => SignalStoreKeyRing.decryptValue(enc2, storageKey: '2/identity'),
        throwsA(isA<LibSignalException>()),
      );

      // Legacy enc1: (empty AAD) still decrypts cleanly
      final cipher = Aes256GcmSiv(key: s.signalSubkey);
      final nonce = Uint8List(12);
      final ct = cipher.encrypt(
        plaintext: Uint8List.fromList(utf8.encode('legacy-secret')),
        nonce: nonce,
        associatedData: Uint8List(0),
      );
      final raw = Uint8List(12 + ct.length)
        ..setRange(0, 12, nonce)
        ..setRange(12, 12 + ct.length, ct);
      final enc1 = 'enc1:${base64Encode(raw)}';
      expect(
        SignalStoreKeyRing.decryptValue(enc1, storageKey: '1/identity'),
        'legacy-secret',
      );

      SignalStoreKeyRing.clearKey();
      s.lock();
      expect(
        () => SignalStoreKeyRing.decryptValue(enc2, storageKey: '1/identity'),
        throwsStateError,
      );
    });

    test('friendlyErrorMessage hides technical Exception prefixes', () {
      expect(
        friendlyErrorMessage(Exception('连接已断开，请重试')),
        '连接已断开，请重试',
      );
      expect(
        friendlyErrorMessage(TimeoutException('Future not completed')),
        contains('超时'),
      );
      expect(
        friendlyErrorMessage(ApiException(401, 'HTTP 401 unauthorized')),
        contains('用户名或密码错误'),
      );
      // 服务端返回的友好中文 detail 应直接展示，不带 HTTP 状态码或 JSON 外壳
      expect(
        friendlyErrorMessage(
          ApiException.fromResponse(
            404,
            '创建群聊失败',
            '{"detail":"以下用户不存在: ghost"}',
          ),
        ),
        '以下用户不存在: ghost',
      );
      // 英文或含技术错误码的文案自动降级为友好兜底提示
      expect(
        friendlyErrorMessage(
          Exception('写入 Keychain 失败 (OSStatus=-25299)'),
          fallback: '启用生物验证失败，请稍后重试',
        ),
        '启用生物验证失败，请稍后重试',
      );
      // 保留友好的中文 FormatException（如图片/视频校验提示）
      expect(
        friendlyErrorMessage(const FormatException('视频超过 50 MB 上限，请选择更小的视频')),
        '视频超过 50 MB 上限，请选择更小的视频',
      );
      expect(
        friendlyErrorMessage(const FormatException('Unexpected character at 0')),
        '数据格式异常，无法处理',
      );
    });

    test('onAppResumed does not re-lock after inactive->resumed without pause',
        () async {
      final client = ChatClient('http://127.0.0.1:8000', '1');
      addTearDown(client.dispose);
      expect(client.isLocked, isFalse);

      // 模拟 Face ID / 系统弹窗仅触发 inactive -> resumed（未触发 onAppPaused）
      await client.onAppResumed();
      expect(client.isLocked, isFalse);

      // 真正进入后台 paused 时，默认 skipUnlockOnWarmStart=false 应立即锁定
      client.onAppPaused();
      await Future<void>.delayed(Duration.zero);
      expect(client.isLocked, isTrue);
    });

    test(
        'same username on different servers uses isolated storageId and distinct keys',
        () async {
      // 规范化：大小写、默认端口、末尾斜杠映射到同一服务器
      expect(
        normalizeServerBase('HTTPS://Chat.Example.COM:443/'),
        normalizeServerBase('https://chat.example.com'),
      );
      expect(
        accountStorageId('http://192.168.3.2:8000/', '1'),
        accountStorageId('HTTP://192.168.3.2:8000', '1'),
      );

      // 不同服务器但相同用户名必须得到不同存储 ID
      final idServerA = accountStorageId('https://server-a.example.com', '1');
      final idServerB = accountStorageId('https://server-b.example.com', '1');
      expect(idServerA, isNot(equals(idServerB)));

      // 同一本机存储中，两个服务器的同名账号即使设置相同主密码，也必须生成不同密钥且互不影响
      final store = _MemKvStore();
      final vm = VaultManager(
        store: store,
        biometrics: _FakeHardwareBio(),
        defaultKdfParams: fastKdf,
      );

      final sA = await vm.createVault(idServerA, 'SameMaster#2026');
      final sB = await vm.createVault(idServerB, 'SameMaster#2026');
      expect(sA.dbSubkeyHex, isNot(equals(sB.dbSubkeyHex)));
      expect(sA.signalSubkey, isNot(equals(sB.signalSubkey)));
      final aDbHex = sA.dbSubkeyHex;
      final bDbHex = sB.dbSubkeyHex;
      sA.lock();
      sB.lock();

      // 各自独立解锁仍得到各自的原始子密钥
      final sA2 = await vm.unlock(idServerA, 'SameMaster#2026');
      final sB2 = await vm.unlock(idServerB, 'SameMaster#2026');
      expect(sA2.dbSubkeyHex, aDbHex);
      expect(sB2.dbSubkeyHex, bDbHex);
      sA2.lock();
      sB2.lock();

      // 清除服务器 A 的本地保险库不影响服务器 B
      await vm.wipeVault(idServerA);
      expect(await vm.hasVault(idServerA), isFalse);
      expect(await vm.hasVault(idServerB), isTrue);
      final sB3 = await vm.unlock(idServerB, 'SameMaster#2026');
      expect(sB3.dbSubkeyHex, bDbHex);
      sB3.lock();
    });

    test(
        'ServerFeatures and ChatClient handle independent showUsers/showOnline toggles and lock hygiene',
        () async {
      final fBoth = ServerFeatures.fromJson({
        'show_users': true,
        'show_online': false,
      });
      expect(fBoth.showUsers, isTrue);
      expect(fBoth.showOnline, isFalse);

      final uNoOnline = ServerUser.fromJson({'username': 'wu', 'online': null});
      expect(uNoOnline.username, 'wu');
      expect(uNoOnline.online, isNull);

      final client = ChatClient('https://chat.example.com', 'wu');
      addTearDown(client.dispose);

      // 未连接时在线状态一律返回 null
      expect(client.isPeerOnline('shao'), isNull);
      expect(client.serverConfigLoaded, isFalse);

      // auth_ok 开启双开关
      client.debugInjectWsFrame(jsonEncode({
        'type': 'auth_ok',
        'show_users': true,
        'show_online': true,
      }));
      expect(client.connected, isTrue);
      expect(client.serverConfigLoaded, isTrue);
      expect(client.canShowServerUsers, isTrue);
      expect(client.canShowOnlineStatus, isTrue);
      expect(client.isPeerOnline('wu'), isTrue);

      // 实时上下线事件推送
      client.debugInjectWsFrame(jsonEncode({
        'type': 'presence',
        'username': 'shao',
        'online': true,
      }));
      expect(client.isPeerOnline('shao'), isTrue);

      client.debugInjectWsFrame(jsonEncode({
        'type': 'presence',
        'username': 'shao',
        'online': false,
      }));
      expect(client.isPeerOnline('shao'), isFalse);

      // 管理员单独关闭 show_online（保留 show_users）：立即隐藏所有在线状态
      client.debugInjectWsFrame(jsonEncode({
        'type': 'server_config',
        'show_users': true,
        'show_online': false,
      }));
      expect(client.canShowServerUsers, isTrue);
      expect(client.canShowOnlineStatus, isFalse);
      expect(client.isPeerOnline('shao'), isNull);
      expect(client.isPeerOnline('wu'), isNull);

      // 管理员切换为仅开启 show_online（关闭 show_users）
      client.debugInjectWsFrame(jsonEncode({
        'type': 'server_config',
        'show_users': false,
        'show_online': true,
      }));
      expect(client.canShowServerUsers, isFalse);
      expect(client.canShowOnlineStatus, isTrue);
      expect(client.serverUsers, isEmpty);

      client.debugInjectWsFrame(jsonEncode({
        'type': 'presence',
        'username': 'shao',
        'online': true,
      }));
      expect(client.isPeerOnline('shao'), isTrue);

      // 锁屏后必须立即清空内存中的在线状态记录
      await client.lock();
      expect(client.isLocked, isTrue);
      expect(client.serverUsers, isEmpty);
      expect(client.isPeerOnline('shao'), isNull);
    });
  });
}
