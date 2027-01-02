import 'dart:typed_data';

import 'package:e2ee_admin/error_utils.dart';
import 'package:e2ee_admin/models.dart';
import 'package:e2ee_admin/profile_store.dart';
import 'package:e2ee_admin/ssh_admin_controller.dart';
import 'package:e2ee_admin/update_checker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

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

class _FailingSecretStorage implements AdminSecretStorage {
  @override
  Future<void> delete(String key) => throw Exception('keyring locked');

  @override
  Future<String?> read(String key) => throw Exception('keyring locked');

  @override
  Future<void> write(String key, String value) =>
      throw Exception('keyring locked');
}

class _MemSecretStorage implements AdminSecretStorage {
  final Map<String, String> data = {};

  @override
  Future<void> delete(String key) async => data.remove(key);

  @override
  Future<String?> read(String key) async => data[key];

  @override
  Future<void> write(String key, String value) async => data[key] = value;
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  test('validateSafeAppDir validates segments strictly (rejects /./, /../, //, trailing /; allows /opt/app..v2)', () {
    expect(() => SshAdminController.validateSafeAppDir('/opt/chat'), returnsNormally);
    expect(() => SshAdminController.validateSafeAppDir('/opt/app..v2'), returnsNormally);
    expect(SshAdminController.normalizeAppDir('/opt/chat///'), '/opt/chat');
    expect(() => SshAdminController.validateSafeAppDir('/opt/./chat'), throwsA(isA<AdminOperationException>()));
    expect(() => SshAdminController.validateSafeAppDir('/opt/chat/'), throwsA(isA<AdminOperationException>()));
    expect(() => SshAdminController.validateSafeAppDir('/opt//chat'), throwsA(isA<AdminOperationException>()));
    expect(() => SshAdminController.validateSafeAppDir('opt/chat'), throwsA(isA<AdminOperationException>()));
    expect(() => SshAdminController.validateSafeAppDir('/opt/../etc'), throwsA(isA<AdminOperationException>()));
    expect(() => SshAdminController.validateSafeAppDir('/opt/chat;rm -rf /'), throwsA(isA<AdminOperationException>()));
  });

  test('validateSafeServiceName rejects slashes, leading dashes, and shell chars', () {
    expect(() => SshAdminController.validateSafeServiceName('chat.service'), returnsNormally);
    expect(() => SshAdminController.validateSafeServiceName('chat@1'), returnsNormally);
    expect(() => SshAdminController.validateSafeServiceName('-f'), throwsA(isA<AdminOperationException>()));
    expect(() => SshAdminController.validateSafeServiceName('--root'), throwsA(isA<AdminOperationException>()));
    expect(() => SshAdminController.validateSafeServiceName('../chat'), throwsA(isA<AdminOperationException>()));
    expect(() => SshAdminController.validateSafeServiceName('chat;id'), throwsA(isA<AdminOperationException>()));
  });

  test('isHostKeyMatched & HostKeyPromptInfo.isChanged detect both keyType and fingerprint changes', () {
    const saved = 'ssh-ed25519|aa:bb:cc';
    expect(
      SshAdminController.isHostKeyMatched(
        savedEntry: saved,
        keyType: 'ssh-ed25519',
        fingerprint: 'aa:bb:cc',
      ),
      isTrue,
    );
    expect(
      SshAdminController.isHostKeyMatched(
        savedEntry: saved,
        keyType: 'ssh-rsa',
        fingerprint: 'aa:bb:cc',
      ),
      isFalse,
    );
    expect(
      SshAdminController.isHostKeyMatched(
        savedEntry: saved,
        keyType: 'ssh-ed25519',
        fingerprint: 'dd:ee:ff',
      ),
      isFalse,
    );

    const algoChanged = HostKeyPromptInfo(
      host: '203.0.113.10',
      port: 22,
      keyType: 'ssh-rsa',
      fingerprint: 'aa:bb:cc',
      previousKeyType: 'ssh-ed25519',
      previousFingerprint: 'aa:bb:cc',
    );
    expect(algoChanged.isChanged, isTrue);
  });

  test('H-9 / M-21: ProfileStore refuses plaintext fallback and propagates secure storage errors', () async {
    final failingStore = ProfileStore(secretStorage: _FailingSecretStorage());
    await expectLater(
      failingStore.trustHostKey(
        hostPortKey: 'example.com:22',
        keyType: 'ssh-ed25519',
        fingerprint: 'aa:bb',
      ),
      throwsA(isA<AdminOperationException>()),
    );
    final prefs = await SharedPreferences.getInstance();
    expect(prefs.getString('admin_known_hosts_v1'), isNull);

    await expectLater(
      failingStore.deleteRememberedSecret('p1'),
      throwsA(isA<AdminOperationException>()),
    );

    final mem = _MemSecretStorage();
    final okStore = ProfileStore(secretStorage: mem);
    await okStore.trustHostKey(
      hostPortKey: 'example.com:22',
      keyType: 'ssh-ed25519',
      fingerprint: 'aa:bb',
    );
    final hosts = await okStore.loadKnownHosts();
    expect(hosts['example.com:22'], 'ssh-ed25519|aa:bb');
    expect(prefs.getString('admin_known_hosts_v1'), isNull);

    // Re-audit L-23: known_hosts JSON 损坏时必须抛错，绝不静默返回空表降级回首次 TOFU
    mem.data['admin_known_hosts_v1'] = '{not-valid-json';
    await expectLater(
      okStore.loadKnownHosts(),
      throwsA(isA<AdminOperationException>()),
    );
  });

  test('M-29: UpdateChecker handles SemVer prerelease order correctly', () {
    expect(UpdateChecker.compareVersions('v1.4.0', '1.4.0-rc.3'), 1);
    expect(UpdateChecker.compareVersions('1.4.0-rc.2', '1.4.0-rc.3'), -1);
  });

  test('P1-13 / L-4: upsertProfile and deleteProfile roll back both memory and SharedPreferences when secret storage fails', () async {
    final failingCtrl = SshAdminController(
      profileStore: ProfileStore(secretStorage: _FailingSecretStorage()),
    );
    const p1 = ServerProfile(
      id: 'srv-1',
      name: 'Test Server',
      host: '203.0.113.10',
      rememberSecret: true,
    );
    await expectLater(
      failingCtrl.upsertProfile(p1, secret: 's3cr3t'),
      throwsA(isA<AdminOperationException>()),
    );
    expect(failingCtrl.profiles, isEmpty);
    // 重建控制器读取 SharedPreferences，确认未残留半成品写入
    final afterFailedUpsert = SshAdminController(
      profileStore: ProfileStore(secretStorage: _MemSecretStorage()),
    );
    await afterFailedUpsert.init();
    expect(afterFailedUpsert.profiles, isEmpty);

    // 先在正常存储下保存一条配置，再模拟删除密钥失败应同时保留内存与 SharedPreferences
    final mem = _MemSecretStorage();
    final okStore = ProfileStore(secretStorage: mem);
    final okCtrl = SshAdminController(profileStore: okStore);
    await okCtrl.upsertProfile(p1, secret: 's3cr3t');
    expect(okCtrl.profiles.length, 1);

    final failingDelCtrl = SshAdminController(
      profileStore: ProfileStore(secretStorage: _FailingSecretStorage()),
    );
    await failingDelCtrl.init();
    expect(failingDelCtrl.profiles.length, 1);
    await expectLater(
      failingDelCtrl.deleteProfile('srv-1'),
      throwsA(isA<AdminOperationException>()),
    );
    expect(failingDelCtrl.profiles.length, 1);
    expect(failingDelCtrl.profiles.first.id, 'srv-1');

    final afterFailedDelete = SshAdminController(
      profileStore: ProfileStore(secretStorage: mem),
    );
    await afterFailedDelete.init();
    expect(afterFailedDelete.profiles.length, 1);
    expect(afterFailedDelete.profiles.first.id, 'srv-1');
  });

  test('P2-11: admin UpdateChecker rejects cross-repo GitHub web redirect path', () async {
    final client = _FakeHttpClient((req) async {
      if (req.url.host == 'api.github.com') {
        return http.Response('rate limited', 403);
      }
      return http.Response(
        '<html></html>',
        200,
        request: http.Request(
          'GET',
          Uri.parse('https://github.com/evil/other/releases/tag/v9.9.9'),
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

  test('Round 6 M-14 & L-8: explicit empty secret clears keychain and corrupted known_hosts entry is rejected', () async {
    final mem = _MemSecretStorage();
    final store = ProfileStore(secretStorage: mem);
    final ctrl = SshAdminController(profileStore: store);

    const p1 = ServerProfile(
      id: 'srv-clear',
      name: 'Key Clear Test',
      host: '203.0.113.10',
      rememberSecret: true,
    );
    await ctrl.upsertProfile(p1, secret: 'old-passphrase');
    expect(await ctrl.readRememberedSecret('srv-clear'), 'old-passphrase');

    // secret == null 表示未修改，保留旧值
    await ctrl.upsertProfile(p1.copyWith(name: 'Renamed'));
    expect(await ctrl.readRememberedSecret('srv-clear'), 'old-passphrase');

    // 显式传入空字符串 '' 必须清除钥匙串旧密码
    await ctrl.upsertProfile(p1, secret: '');
    expect(await ctrl.readRememberedSecret('srv-clear'), isNull);

    // L-8: 损坏的 known_hosts 条目（缺少 '|'）必须直接拒绝连接，而非降级为首次 TOFU
    mem.data['admin_known_hosts_v1'] = '{"203.0.113.10:22":"corrupted_entry_without_pipe"}';
    await expectLater(
      ctrl.connect(
        profile: p1,
        secret: 'pw',
        onVerifyHostKey: (_) async => true,
      ),
      throwsA(isA<AdminOperationException>()),
    );

    // Round 7 H-1: 断连状态下调用 _runMutation 抛错后不得死锁 _mutationQueue，后续调用必须在超时内正常完成/抛错
    await expectLater(
      ctrl.createUser('alice', 'Password123').timeout(const Duration(seconds: 2)),
      throwsA(isA<AdminOperationException>()),
    );
    await expectLater(
      ctrl.kickUser('alice').timeout(const Duration(seconds: 2)),
      throwsA(isA<AdminOperationException>()),
    );
  });

  test('M-13: formatFingerprint prefixes MD5/SHA256 and matches legacy unprefixed MD5 entries', () {
    final md5Bytes = Uint8List.fromList(List.generate(16, (i) => i));
    final formattedMd5 = SshAdminController.formatFingerprint(md5Bytes);
    expect(formattedMd5, 'MD5:00:01:02:03:04:05:06:07:08:09:0a:0b:0c:0d:0e:0f');

    // 旧版未加 MD5: 前缀的 16 字节已知主机记录仍需向后兼容匹配
    expect(
      SshAdminController.isHostKeyMatched(
        savedEntry: 'ssh-ed25519|00:01:02:03:04:05:06:07:08:09:0a:0b:0c:0d:0e:0f',
        keyType: 'ssh-ed25519',
        fingerprint: formattedMd5,
      ),
      isTrue,
    );

    final sha256Bytes = Uint8List.fromList(List.generate(32, (i) => i + 1));
    final formattedSha = SshAdminController.formatFingerprint(sha256Bytes);
    expect(formattedSha.startsWith('SHA256:'), isTrue);
    expect(formattedSha.endsWith('='), isFalse);
  });

  test('2e31bed M-11: web fallback parses 302 Location redirect with followRedirects=false', () async {
    bool sawNoRedirectReq = false;
    final client = _FakeHttpClient((req) async {
      if (req.url.host == 'api.github.com') {
        return http.Response('rate limited', 403);
      }
      if (req.url.path.endsWith('/releases/latest')) {
        sawNoRedirectReq = !req.followRedirects;
        return http.Response(
          '',
          302,
          headers: {
            'location': 'https://github.com/wuzhuodi/qivern/releases/tag/v9.8.7',
          },
          request: req,
        );
      }
      return http.Response('', 404, request: req);
    });
    final res = await UpdateChecker.checkLatestRelease(
      currentVersion: '2.0.0',
      repo: 'wuzhuodi/qivern',
      httpClient: client,
    );
    expect(sawNoRedirectReq, isTrue);
    expect(res.hasUpdate, isTrue);
    expect(res.latestRelease?.tagName, 'v9.8.7');
  });
}
