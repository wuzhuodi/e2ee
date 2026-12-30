import 'package:e2ee_admin/error_utils.dart';
import 'package:e2ee_admin/models.dart';
import 'package:e2ee_admin/profile_store.dart';
import 'package:e2ee_admin/ssh_admin_controller.dart';
import 'package:e2ee_admin/update_checker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
}
