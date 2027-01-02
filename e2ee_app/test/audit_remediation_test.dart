import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:e2ee_app/account_storage.dart';
import 'package:e2ee_app/app_info.dart';
import 'package:e2ee_app/attachment_crypto.dart';
import 'package:e2ee_app/client/lru_attachment_cache.dart';
import 'package:e2ee_app/crypto.dart';
import 'package:e2ee_app/db.dart';
import 'package:e2ee_app/error_utils.dart';
import 'package:e2ee_app/file_safety.dart';
import 'package:e2ee_app/image_utils.dart';
import 'package:e2ee_app/screen_security.dart';
import 'package:e2ee_app/stores.dart';
import 'package:e2ee_app/temp_cleanup.dart';
import 'package:e2ee_app/update_checker.dart';
import 'package:e2ee_app/vault.dart';
import 'package:e2ee_app/widgets/implicit_watermark.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:libsignal/libsignal.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _MemStore implements VaultKvStore {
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

class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this._handler);
  final Future<http.Response> Function(http.BaseRequest req) _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final resp = await _handler(request);
    return http.StreamedResponse(
      Stream.value(resp.bodyBytes),
      resp.statusCode,
      headers: resp.headers,
      request: resp.request ?? request,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const fastKdf = KdfParams(memoryKib: 1024, iterations: 1, parallelism: 1);

  setUpAll(() async {
    await LibSignal.init();
  });

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    ScreenSecurity.debugResetState();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('io.github.wuzhuodi.e2ee/screen_security'),
      (call) async {
        if (call.method == 'getScreenRecordingState') return false;
        return true;
      },
    );
  });

  tearDown(() {
    ScreenSecurity.debugResetState();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('io.github.wuzhuodi.e2ee/screen_security'),
      null,
    );
  });

  group('C-1: Legacy vault & PIN migration AAD verification and auto-rewrap', () {
    test('migrating plain username vault to acct_<32hex> unlocks and rewraps cleanly', () async {
      final store = _MemStore();
      final vm = VaultManager(store: store, defaultKdfParams: fastKdf);

      // 1. 模拟旧版以明文用户名创建的保险库与 PIN 槽
      final legacySession = await vm.createVault('alice', 'OldMaster#2026');
      final expectedDbKeyHex = legacySession.dbSubkeyHex;
      legacySession.lock();
      await vm.enablePinUnlock('alice', 'OldMaster#2026', '246810');

      // 2. 执行旧版账号迁移到 acct_<32hex>
      const serverBase = 'https://e2ee.asia';
      final sid = accountStorageId(serverBase, 'alice');
      expect(sid, startsWith('acct_'));
      expect(sid.endsWith('_alice'), isFalse);

      await AccountStorageMigrator.adoptLegacyIfNeeded(
        username: 'alice',
        storageId: sid,
        debugMemoryStore: store.data,
        debugHasLegacyDbFile: false,
      );

      expect(store.data.containsKey('vault_meta_alice'), isFalse);
      expect(store.data.containsKey('vault_meta_$sid'), isTrue);
      expect(
        store.data[AccountStorageMigrator.legacyAadOwnerKey(sid)],
        'alice',
      );

      // 3. 主密码解锁应成功（依赖 legacy_aad_owner_<sid>），还原同一 DEK，并自动重封装清除 aad_name
      final unlocked = await vm.unlock(sid, 'OldMaster#2026');
      expect(unlocked.dbSubkeyHex, expectedDbKeyHex);
      unlocked.lock();

      final vaultMetaAfter =
          jsonDecode(store.data['vault_meta_$sid']!) as Map<String, dynamic>;
      expect(vaultMetaAfter.containsKey('aad_name'), isFalse);
      // PIN 槽尚未重封装，因此锚点仍保留
      expect(
        store.data.containsKey(AccountStorageMigrator.legacyAadOwnerKey(sid)),
        isTrue,
      );

      // 4. PIN 解锁也应成功、还原同一 DEK，并在重封装后自动清理旧锚点
      final pinUnlocked = await vm.unlockWithPin(sid, '246810');
      expect(pinUnlocked.dbSubkeyHex, expectedDbKeyHex);
      pinUnlocked.lock();

      final pinMetaAfter = jsonDecode(store.data['pin_wrapped_dek_$sid']!)
          as Map<String, dynamic>;
      expect(pinMetaAfter.containsKey('aad_name'), isFalse);
      expect(
        store.data.containsKey(AccountStorageMigrator.legacyAadOwnerKey(sid)),
        isFalse,
      );
    });

    test('already-migrated vault without anchor still unlocks when serverBase verifies hash, and rejects forged aad_name', () async {
      final store = _MemStore();
      final vm = VaultManager(store: store, defaultKdfParams: fastKdf);

      final s = await vm.createVault('alice', 'OldMaster#2026');
      final expectedHex = s.dbSubkeyHex;
      s.lock();

      const serverBase = 'https://e2ee.asia';
      final aliceSid = accountStorageId(serverBase, 'alice');
      final bobSid = accountStorageId(serverBase, 'bob');

      // 模拟在旧版本中已经迁移、没有 legacy_aad_owner_ 的用户数据
      final migratedMeta =
          jsonDecode(store.data.remove('vault_meta_alice')!) as Map<String, dynamic>;
      migratedMeta['aad_name'] = 'alice';
      store.data['vault_meta_$aliceSid'] = jsonEncode(migratedMeta);

      // 尝试将 alice 的密文塞给 bob 的命名空间并伪造 aad_name=alice，必须失败
      store.data['vault_meta_$bobSid'] = jsonEncode(migratedMeta);
      await expectLater(
        vm.unlock(bobSid, 'OldMaster#2026', serverBase: serverBase),
        throwsA(isA<VaultWrongPasswordException>()),
      );

      // alice 本人传入 serverBase 时经 SHA-256 精确验证放行并自动重封装
      final rescued = await vm.unlock(
        aliceSid,
        'OldMaster#2026',
        serverBase: serverBase,
      );
      expect(rescued.dbSubkeyHex, expectedHex);
      rescued.lock();
    });
  });

  group('H-7: FFI legacy database migration aborts on corrupt row', () {
    test('corrupt row rolls back transaction and throws instead of swallowing', () async {
      final dir = await Directory.systemTemp.createTemp('e2ee_db_mig_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final dbPath = '${dir.path}/chat_legacy.db';
      final oldKey = Uint8List.fromList(List.generate(32, (i) => i + 1));
      final oldHex = oldKey.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
      final newKey = Uint8List.fromList(List.generate(32, (i) => i + 50));
      final newHex = newKey.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

      final chatDb = await ChatDatabase.open(
        'legacy',
        dbSubkey: oldKey,
        dbSubkeyHex: oldHex,
        debugOverridePath: dbPath,
        debugForceFfi: true,
      );
      await chatDb.insertMessage(peer: 'bob', outgoing: true, text: 'hello valid');
      await chatDb.lock();

      // 手动插入一条损坏密文行
      sqfliteFfiInit();
      final rawDb = await databaseFactoryFfi.openDatabase(dbPath);
      await rawDb.insert('messages', {
        'peer_id': 'bob',
        'peer_tag': '',
        'peer_enc': '',
        'direction': 0,
        'ciphertext': 'v2:AAAA_CORRUPTED_DATA',
        'timestamp': 1700000000000,
      });
      await rawDb.close();

      await expectLater(
        ChatDatabase.migrateLegacyDatabase(
          'legacy',
          legacyKeyHex: oldHex,
          newDbSubkey: newKey,
          newDbSubkeyHex: newHex,
          debugOverridePath: dbPath,
          debugForceFfi: true,
        ),
        throwsStateError,
      );

      // 验证原有效消息因事务回滚仍可用旧密钥正常读出
      final reopened = await ChatDatabase.open(
        'legacy',
        dbSubkey: oldKey,
        dbSubkeyHex: oldHex,
        debugOverridePath: dbPath,
        debugForceFfi: true,
      );
      final msgs = await reopened.loadMessages('bob');
      expect(msgs.any((m) => m.text == 'hello valid'), isTrue);
      await reopened.lock();
    });
  });

  group('H-8 / M-12 / L-10: Attachment crypto guards', () {
    test('rejects invalid v2 chunkSize header and encryptAttachmentChunkedBytes bounds', () {
      expect(
        () => encryptAttachmentChunkedBytes(Uint8List(16), chunkSize: 16),
        throwsRangeError,
      );
      expect(
        () => encryptAttachmentChunkedBytes(
          Uint8List(16),
          chunkSize: kMaxAttachmentChunkSize + 1,
        ),
        throwsRangeError,
      );
      final bad = BytesBuilder();
      bad.add(kChunkedAttachmentMagic);
      bad.add((ByteData(4)..setUint32(0, 16, Endian.big)).buffer.asUint8List());
      bad.add(Uint8List(32));
      expect(
        () => decryptAttachmentBytesAuto(
          ciphertext: bad.toBytes(),
          keyBase64: base64Encode(Uint8List(32)),
          nonceBase64: base64Encode(Uint8List(12)),
        ),
        throwsFormatException,
      );
    });
  });

  group('Re-audit M-8 & L-15: Malformed GIF rejection & strict acct_ AAD guard', () {
    test('malformed GIF is never passed through raw with unstripped comments', () async {
      // 伪造 GIF89a 头部但截断/损坏（无法通过块解析且不可解码），必须抛 FormatException 而非原样透传
      final malformedGif = Uint8List.fromList([
        ...utf8.encode('GIF89a'),
        1, 0, 1, 0, 0x00, 0, 0,
        0x21, 0xFE, 0x0A, ...utf8.encode('SECRET_GPS'), // 缺少子块终止 0x00 与 Trailer 0x3B
      ]);
      await expectLater(
        prepareImageForSending(malformedGif, filename: 'bad.gif'),
        throwsFormatException,
      );
    });

    test('acct_ namespace refuses suffix-only aad_name spoofing without anchor/serverBase', () async {
      final store = _MemStore();
      final vm = VaultManager(store: store, defaultKdfParams: fastKdf);
      final s = await vm.createVault('deadbeef', 'Pass#2026!');
      s.lock();

      const forgedSid = 'acct_0123456789abcdef01234567_deadbeef';
      final rawMeta = jsonDecode(store.data.remove('vault_meta_deadbeef')!)
          as Map<String, dynamic>;
      rawMeta['aad_name'] = 'deadbeef';
      store.data['vault_meta_$forgedSid'] = jsonEncode(rawMeta);

      await expectLater(
        vm.unlock(forgedSid, 'Pass#2026!'),
        throwsA(isA<VaultWrongPasswordException>()),
      );
    });
  });

  group('M-18: Double extension and macro file safety', () {
    test('detects middle dangerous extensions and macro docs, clamps long ext', () {
      expect(isDangerousExecutableFileName('invoice.exe.txt'), isTrue);
      expect(isDangerousExecutableFileName('report.docm.zip'), isTrue);
      expect(isDangerousExecutableFileName('sheet.xlsm'), isTrue);
      expect(isDangerousExecutableFileName('help.chm'), isTrue);
      expect(isDangerousExecutableFileName('notes.v1.pdf'), isFalse);

      final longExt = sanitizeAttachmentFileName(
        'file.thisextensioniswaytoolongtobekept',
        fallbackExt: '.bin',
      );
      expect(longExt.endsWith('.bin'), isTrue);
    });
  });

  group('M-19: SemVer prerelease comparison and strict GitHub URL validation', () {
    test('SemVer treats prerelease as lower than final release', () {
      expect(UpdateChecker.compareVersions('v1.4.0', '1.4.0-rc.3'), 1);
      expect(UpdateChecker.compareVersions('1.4.0-rc.2', '1.4.0-rc.3'), -1);
      expect(UpdateChecker.compareVersions('1.4.0-rc.10', '1.4.0-rc.2'), 1);
      expect(UpdateChecker.compareVersions('1.4.0-alpha.1', '1.4.0-beta.1'), -1);
    });

    test('rejects non-github.com html_url and falls back safely', () async {
      final client = _FakeHttpClient((_) async {
        return http.Response.bytes(
          utf8.encode(jsonEncode({
            'tag_name': 'v2.0.0',
            'draft': false,
            'prerelease': false,
            'html_url': 'https://evil-github.com/phishing/download',
          })),
          200,
        );
      });
      final res = await UpdateChecker.checkLatestRelease(
        currentVersion: '1.4.0',
        httpClient: client,
      );
      expect(res.hasUpdate, isTrue);
      expect(
        res.latestRelease!.htmlUrl,
        UpdateChecker.fallbackReleasesUrl(),
      );
    });
  });

  group('M-15 & Section 7: ScreenSecurity sync and ImplicitWatermarkOverlay', () {
    test('normalizes default ports, syncs recording overlay, and toggles watermark lifecycle', () async {
      expect(
        ScreenSecurity.formatServerForWatermark('https://E2EE.ASIA:443/'),
        'e2ee.asia',
      );
      expect(
        ScreenSecurity.formatServerForWatermark('http://192.168.1.5:8000/'),
        '192.168.1.5:8000',
      );

      // 解锁但未开启强制策略 -> 无水印
      ScreenSecurity.setWatermarkSession(
        username: 'alice',
        serverBase: 'https://e2ee.asia:443',
        unlocked: true,
      );
      expect(ScreenSecurity.watermarkIdentityNotifier.value, isNull);

      // 服务器开启强制禁止截屏 -> 自动显示水印；用户关闭录屏偏好但系统正在录屏
      await ScreenSecurity.update(preventScreenRecording: false);
      ScreenSecurity.debugSetSystemRecordingActive(true);
      expect(ScreenSecurity.showRecordingPrivacyOverlay.value, isFalse);

      await ScreenSecurity.applyServerPolicy(
        serverBase: 'https://e2ee.asia',
        forceScreenshot: true,
        forceScreenRecording: true,
      );
      // 强制防录屏生效 -> 录屏进行中立即拉起遮罩
      expect(ScreenSecurity.showRecordingPrivacyOverlay.value, isTrue);
      expect(
        ScreenSecurity.watermarkIdentityNotifier.value,
        const WatermarkIdentity(username: 'alice', serverDisplay: 'e2ee.asia'),
      );

      // 相同服务器不同默认端口写法不清除策略
      await ScreenSecurity.clearServerPolicyIfDifferentServer(
        'https://e2ee.asia:443/',
      );
      expect(ScreenSecurity.isServerForced, isTrue);
      expect(ScreenSecurity.watermarkIdentityNotifier.value, isNotNull);

      // 锁屏立即隐藏水印
      ScreenSecurity.setWatermarkSession(unlocked: false);
      expect(ScreenSecurity.watermarkIdentityNotifier.value, isNull);
    });

    testWidgets('ImplicitWatermarkOverlay renders IgnorePointer + CustomPaint without blocking taps', (tester) async {
      var tapped = false;
      await tester.pumpWidget(
        MaterialApp(
          home: Stack(
            children: [
              Center(
                child: ElevatedButton(
                  onPressed: () => tapped = true,
                  child: const Text('Tap Me'),
                ),
              ),
              const Positioned.fill(
                child: ImplicitWatermarkOverlay(
                  identity: WatermarkIdentity(
                    username: 'alice',
                    serverDisplay: 'e2ee.asia',
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      expect(find.byType(ImplicitWatermarkOverlay), findsOneWidget);
      await tester.tap(find.text('Tap Me'));
      expect(tapped, isTrue);
    });
  });

  group('Round 4 P2-11 & P2-12: UpdateChecker repo prefix & biometric error mapping', () {
    test('P2-11: rejects web fallback redirect pointing to a different GitHub repository', () async {
      final client = _FakeHttpClient((req) async {
        if (req.url.host == 'api.github.com') {
          return http.Response('rate limited', 403);
        }
        return http.Response(
          '<html></html>',
          200,
          request: http.Request(
            'GET',
            Uri.parse('https://github.com/other-owner/other-repo/releases/tag/v9.9.9'),
          ),
        );
      });
      final res = await UpdateChecker.checkLatestRelease(
        currentVersion: '1.4.0',
        repo: 'wuzhuodi/qivern',
        httpClient: client,
      );
      expect(res.hasUpdate, isFalse);
      expect(res.latestRelease, isNull);
    });

    test('P2-12: friendlyErrorMessage maps AUTH_CANCELED and AUTH_LOCKOUT cleanly', () {
      expect(
        friendlyErrorMessage(PlatformException(code: 'AUTH_CANCELED')),
        contains('取消'),
      );
      expect(
        friendlyErrorMessage(PlatformException(code: 'AUTH_LOCKOUT')),
        contains('锁定'),
      );
    });

    test('Round 5 M-3: default kAppVersion matches pubspec 2.1.0 without RC drift', () {
      expect(kAppVersion, '2.1.0');
      expect(UpdateChecker.compareVersions('v2.1.0', kAppVersion), 0);
    });
  });

  group('Round 6 H-2, M-5, M-6, L-6: Migration resumability, PIN serialization & truncation check', () {
    test('H-2: interrupted legacy migration resumes and completes DB rename on next launch', () async {
      final store = _MemStore();
      final vm = VaultManager(store: store, defaultKdfParams: fastKdf);
      final s = await vm.createVault('alice', 'ResumePass#2026');
      s.lock();
      await vm.enablePinUnlock('alice', 'ResumePass#2026', '135790');

      final sid = accountStorageId('https://e2ee.asia', 'alice');
      var renameCalls = 0;

      // 首次迁移模拟数据库重命名抛错中断（发生在 vault_meta_ 搬移之前）
      await AccountStorageMigrator.adoptLegacyIfNeeded(
        username: 'alice',
        storageId: sid,
        debugMemoryStore: store.data,
        debugHasLegacyDbFile: true,
        debugRenameDb: (fromId, toId) async {
          renameCalls++;
          throw const FileSystemException('simulated crash during db rename');
        },
      );
      expect(renameCalls, 1);
      // 因为 vault_meta_ 与 migration_done 均在最后写入，此时尚未写入完成标记
      expect(store.data.containsKey(AccountStorageMigrator.legacyMigrationDoneKey(sid)), isFalse);
      expect(store.data.containsKey('vault_meta_alice'), isTrue);

      // 重启后再次调用应完整续迁，完成数据库重命名并最终搬移 vault_meta_ 与写入完成标记
      await AccountStorageMigrator.adoptLegacyIfNeeded(
        username: 'alice',
        storageId: sid,
        debugMemoryStore: store.data,
        debugHasLegacyDbFile: true,
        debugRenameDb: (fromId, toId) async {
          renameCalls++;
        },
      );
      expect(renameCalls, 2);
      expect(store.data.containsKey(AccountStorageMigrator.legacyMigrationDoneKey(sid)), isTrue);
      expect(store.data.containsKey('vault_meta_$sid'), isTrue);
      expect(store.data.containsKey('vault_meta_alice'), isFalse);

      final unlocked = await vm.unlock(sid, 'ResumePass#2026');
      unlocked.lock();
    });

    test('M-6: concurrent wrong unlockWithPin calls serialize and lock accurately at 5 attempts', () async {
      final store = _MemStore();
      final vm = VaultManager(store: store, defaultKdfParams: fastKdf);
      final s = await vm.createVault('bob', 'MasterPass#2026');
      s.lock();
      await vm.enablePinUnlock('bob', 'MasterPass#2026', '246810');

      final errors = await Future.wait(
        List.generate(5, (_) async {
          try {
            await vm.unlockWithPin('bob', '999999');
            return null;
          } catch (e) {
            return e;
          }
        }),
      );
      expect(errors.whereType<VaultWrongPinException>().length, 4);
      expect(errors.whereType<VaultPinLockedException>().length, 1);
      expect(await vm.hasPinUnlock('bob'), isFalse);
    });

    test('L-6: decryptAttachmentFileToFile throws FormatException on truncated chunk', () async {
      final dir = await Directory.systemTemp.createTemp('e2ee_trunc_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final src = File('${dir.path}/plain.bin');
      final enc = File('${dir.path}/enc.bin');
      final out = File('${dir.path}/out.bin');
      await src.writeAsBytes(Uint8List.fromList(List.generate(1024, (i) => i & 0xFF)));
      final meta = await encryptAttachmentFileToTemp(
        inputPath: src.path,
        outputPath: enc.path,
      );
      // 截断最后 10 字节
      final fullBytes = await enc.readAsBytes();
      await enc.writeAsBytes(fullBytes.sublist(0, fullBytes.length - 10));
      await expectLater(
        decryptAttachmentFileToFile(
          encryptedPath: enc.path,
          outputPath: out.path,
          keyBase64: meta.keyBase64,
          nonceBase64: meta.nonceBase64,
        ),
        throwsFormatException,
      );
    });

    test('H-4: concurrent changePassword and enablePinUnlock serialize cleanly without deadlock or stale PIN slot', () async {
      final store = _MemStore();
      var now = DateTime.utc(2027, 1, 2, 12, 0, 0);
      final vm = VaultManager(
        store: store,
        defaultKdfParams: fastKdf,
        clock: () => now,
      );
      final s = await vm.createVault('carol', 'OldMaster#2026');
      s.lock();

      // 并发发起改密与使用旧密码启用 PIN：统一 _masterLocks -> _pinLocks 锁序不得死锁，
      // 改密完成后使用旧密码的并发 enablePinUnlock 必须失败且不残留 PIN 槽位
      final changeFut = vm.changePassword(
        'carol',
        'OldMaster#2026',
        'NewMaster#2026',
      );
      final enablePinFut = vm.enablePinUnlock(
        'carol',
        'OldMaster#2026',
        '135790',
      );

      await changeFut.timeout(const Duration(seconds: 5));
      await expectLater(
        enablePinFut.timeout(const Duration(seconds: 5)),
        throwsA(isA<VaultWrongPasswordException>()),
      );
      expect(await vm.hasPinUnlock('carol'), isFalse);

      // 推进模拟时钟跳过 1 秒主密码失败退避期，再用新密码解锁验证
      now = now.add(const Duration(seconds: 2));
      final unlocked = await vm.unlock('carol', 'NewMaster#2026');
      unlocked.lock();
    });

    test('2c5148d M-4 & L-7: wipeVault serializes under _masterLocks->_pinLocks and savePreview keeps newer entry', () async {
      final store = _MemStore();
      final vm = VaultManager(store: store, defaultKdfParams: fastKdf);
      final s = await vm.createVault('dave', 'DavePass#2026');
      s.lock();
      await vm.enablePinUnlock('dave', 'DavePass#2026', '123456');

      // 并发 wipeVault 与 enablePinUnlock / unlockWithPin 不得死锁且最终彻底清理无残留槽位
      final wipeFut = vm.wipeVault('dave');
      final enablePinFut = vm.enablePinUnlock('dave', 'DavePass#2026', '654321');
      final pinFut = vm.unlockWithPin('dave', '123456');
      await wipeFut.timeout(const Duration(seconds: 5));
      await expectLater(
        enablePinFut.timeout(const Duration(seconds: 5)),
        throwsA(isA<VaultWrongPasswordException>()),
      );
      try {
        final sPin = await pinFut.timeout(const Duration(seconds: 5));
        sPin.lock();
      } on VaultPinLockedException {
        // 若 wipeVault 先拿到 _pinLocks，则 unlockWithPin 应抛出 VaultPinLockedException
      }
      expect(await vm.hasVault('dave'), isFalse);
      expect(await vm.hasPinUnlock('dave'), isFalse);

      // L-7: 同路径并发 savePreview，先完成者不得误删后发起的跟踪 Future
      final dir = await Directory.systemTemp.createTemp('e2ee_save_race_');
      addTearDown(() async {
        if (await dir.exists()) await dir.delete(recursive: true);
      });
      final target = File('${dir.path}/preview.bin');
      await target.writeAsBytes([1, 2, 3]);
      final c1 = Completer<void>();
      final c2 = Completer<void>();
      final f1 = TempPreviewCleaner.savePreview(target, () => c1.future);
      final f2 = TempPreviewCleaner.savePreview(target, () => c2.future);
      c1.complete();
      await f1;
      var deleteDone = false;
      final delFut = TempPreviewCleaner.deleteQuietly(target).then((_) {
        deleteDone = true;
      });
      await Future<void>.delayed(const Duration(milliseconds: 30));
      // 第二个保存尚未结束，deleteQuietly 必须等待而不提前删文件
      expect(deleteDone, isFalse);
      expect(await target.exists(), isTrue);
      c2.complete();
      await Future.wait([f2, delFut]);
      expect(deleteDone, isTrue);
      expect(await target.exists(), isFalse);
    });

    test('2e31bed H-3 & M-4: LruAttachmentCache.get returns isolated copy and deleteLegacyPlainKeys preserves global db_key by default', () async {
      final cache = LruAttachmentCache(maxTotalBytes: 8);
      cache.put('k1', Uint8List.fromList([1, 2, 3, 4]));
      final snap = cache.get('k1')!;
      // 触发驱逐并原地清零缓存内部缓冲后，调用方此前取出的字节副本不得被清零破坏
      cache.put('k2', Uint8List.fromList([5, 6, 7, 8, 9]));
      expect(snap, [1, 2, 3, 4]);
      cache.clear();
      expect(snap, [1, 2, 3, 4]);

      // M-4: 迁移单账号删除旧明文密钥时，默认保留共享的旧版全局 db_key 不影响同设备其他未迁移账号
      final store = _MemStore();
      store.data['db_key_alice'] = '11' * 32;
      store.data['db_key'] = '22' * 32;
      final vm = VaultManager(store: store, defaultKdfParams: fastKdf);
      await vm.deleteLegacyPlainKeys('alice');
      expect(store.data.containsKey('db_key_alice'), isFalse);
      expect(store.data.containsKey('db_key'), isTrue);
      await vm.deleteLegacyPlainKeys('alice', deleteLegacyGlobalKey: true);
      expect(store.data.containsKey('db_key'), isFalse);
    });

    test('fresh identity uploads full OPK batch even when server still reports old device OPK counts', () async {
      await LibSignal.init();
      FlutterSecureStorage.setMockInitialValues({});
      SignalStoreKeyRing.setKey(
        Uint8List.fromList(List<int>.generate(32, (i) => i + 7)),
      );
      addTearDown(SignalStoreKeyRing.clearKey);

      final session = await CryptoSession.create(
        'alice',
        storageId: 'fresh_device_alice',
      );
      // 模拟旧设备在服务端残留 64 EC / 32 Kyber 预钥，新设备首次同步不能跳过 OPK 生成
      final first = await session.generateReplenishBundleIfNeeded(
        serverEcCount: 64,
        serverKyberCount: 32,
      );
      expect(first, isNotNull);
      expect(
        (first!['one_time_prekeys'] as List).length,
        CryptoSession.defaultEcOpkBatchSize,
      );
      expect(
        (first['one_time_kyber_prekeys'] as List).length,
        CryptoSession.defaultKyberOpkBatchSize,
      );

      // 若首次上传因断网失败尚未 markBundleUploaded，重试时仍必须带满额新 OPK
      final retry = await session.generateReplenishBundleIfNeeded(
        serverEcCount: 64,
        serverKyberCount: 32,
      );
      expect(retry, isNotNull);
      expect(
        (retry!['one_time_prekeys'] as List).length,
        CryptoSession.defaultEcOpkBatchSize,
      );
      expect(
        (retry['one_time_kyber_prekeys'] as List).length,
        CryptoSession.defaultKyberOpkBatchSize,
      );

      // 确认上传成功后，服务端余量充足时不再重复生成 OPK
      await session.markBundleUploaded();
      final afterAck = await session.generateReplenishBundleIfNeeded(
        serverEcCount: 64,
        serverKyberCount: 32,
      );
      expect(afterAck, isNull);
    });
  });
}
