import 'package:e2ee_admin/error_utils.dart';
import 'package:e2ee_admin/ssh_admin_controller.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('validateSafeAppDir rejects relative paths and traversal', () {
    expect(() => SshAdminController.validateSafeAppDir('/opt/chat'), returnsNormally);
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

  test('isHostKeyMatched requires both keyType and fingerprint to match', () {
    const saved = 'ssh-ed25519|aa:bb:cc';
    expect(
      SshAdminController.isHostKeyMatched(
        savedEntry: saved,
        keyType: 'ssh-ed25519',
        fingerprint: 'aa:bb:cc',
      ),
      isTrue,
    );
    // 算法变更即使指纹相同也必须拒绝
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
  });
}
