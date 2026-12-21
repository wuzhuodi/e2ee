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

class _FakeBio implements BiometricAdapter {
  bool available = true;
  bool shouldAuth = true;
  String sig = 'face';

  @override
  Future<bool> authenticate(String reason) async => shouldAuth;

  @override
  Future<String> enrolledSignature() async => sig;

  @override
  Future<bool> isAvailable() async => available;
}

void main() {
  const fastKdf = KdfParams(memoryKib: 1024, iterations: 1, parallelism: 1);

  setUpAll(() async {
    await LibSignal.init();
  });

  group('VaultManager & SignalStoreKeyRing', () {
    test('createVault, unlock, wrong password, lock zeroes keys', () async {
      final store = _MemKvStore();
      final vm = VaultManager(
        store: store,
        biometrics: _FakeBio(),
        defaultKdfParams: fastKdf,
      );

      final s1 = await vm.createVault('1', 'MasterPass#2026');
      expect(await vm.hasVault('1'), isTrue);
      expect(store.data.containsKey('db_key_1'), isFalse);
      expect(store.data.containsKey('db_key'), isFalse);

      final dbKey1 = s1.dbSubkeyHex;
      final sigKey1 = s1.signalSubkey;
      expect(dbKey1.length, 64);
      expect(sigKey1.length, 32);
      expect(s1.dbSubkey, isNot(equals(sigKey1)));

      // Wrong password fails cleanly
      await expectLater(
        vm.unlock('1', 'WrongPass#2026'),
        throwsA(isA<VaultWrongPasswordException>()),
      );

      // Correct password unlocks identical subkeys
      final s2 = await vm.unlock('1', 'MasterPass#2026');
      expect(s2.dbSubkeyHex, dbKey1);
      expect(s2.signalSubkey, sigKey1);

      // Lock zeroes memory and blocks further access
      s1.lock();
      expect(s1.isLocked, isTrue);
      expect(() => s1.dbSubkey, throwsStateError);
      expect(() => s1.signalSubkey, throwsStateError);
      s2.lock();
    });

    test('changePassword re-wraps same DEK without changing subkeys', () async {
      final store = _MemKvStore();
      final vm = VaultManager(
        store: store,
        biometrics: _FakeBio(),
        defaultKdfParams: fastKdf,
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

      final s2 = await vm.unlock('1', 'NewMaster#5678');
      expect(s2.dbSubkeyHex, origDbHex);
      expect(s2.signalSubkey, origSig);
      s2.lock();
    });

    test('PIN unlock works and wipes PIN slot after 5 consecutive failures',
        () async {
      final store = _MemKvStore();
      final vm = VaultManager(
        store: store,
        biometrics: _FakeBio(),
        defaultKdfParams: fastKdf,
      );

      final s1 = await vm.createVault('1', 'MasterPass#2026');
      final origDbHex = s1.dbSubkeyHex;
      s1.lock();

      await vm.enablePinUnlock('1', 'MasterPass#2026', '2580');
      expect(await vm.hasPinUnlock('1'), isTrue);

      final sPin = await vm.unlockWithPin('1', '2580');
      expect(sPin.dbSubkeyHex, origDbHex);
      sPin.lock();

      // 4 wrong attempts throw VaultWrongPinException with countdown
      for (var i = 1; i <= 4; i++) {
        await expectLater(
          vm.unlockWithPin('1', '0000'),
          throwsA(
            isA<VaultWrongPinException>()
                .having((e) => e.remainingAttempts, 'remaining', 5 - i),
          ),
        );
      }
      expect(await vm.hasPinUnlock('1'), isTrue);

      // 5th failure deletes pin_wrapped_dek and forces master password fallback
      await expectLater(
        vm.unlockWithPin('1', '0000'),
        throwsA(isA<VaultPinLockedException>()),
      );
      expect(await vm.hasPinUnlock('1'), isFalse);
      expect(store.data.containsKey('pin_wrapped_dek_1'), isFalse);

      // Master password still unlocks seamlessly
      final sMaster = await vm.unlock('1', 'MasterPass#2026');
      expect(sMaster.dbSubkeyHex, origDbHex);
      sMaster.lock();
    });

    test('biometric unlock works and auto-invalidates on enrollment change',
        () async {
      final store = _MemKvStore();
      final bio = _FakeBio();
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

      final sBio = await vm.unlockWithBiometrics('1');
      expect(sBio.dbSubkeyHex, origDbHex);
      sBio.lock();

      // Enrollment changes -> invalidates biometric slot
      bio.sig = 'face,fingerprint';
      await expectLater(
        vm.unlockWithBiometrics('1'),
        throwsA(isA<VaultBiometricFailedException>()),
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
        biometrics: _FakeBio(),
        defaultKdfParams: fastKdf,
      );

      expect(await vm.hasLegacyPlainKey('1'), isTrue);
      final mig = await vm.migrateLegacyKey('1', 'MigratedPass#99');
      expect(mig.legacyDbKeyHex, '0123456789abcdef' * 4);
      await vm.deleteLegacyPlainKeys('1');
      expect(store.data.containsKey('db_key_1'), isFalse);
      expect(store.data.containsKey('db_key'), isFalse);
      expect(await vm.hasVault('1'), isTrue);
      mig.session.lock();

      await vm.wipeVault('1');
      expect(store.data.isEmpty, isTrue);
    });

    test('SignalStoreKeyRing encrypts/decrypts and blocks when locked',
        () async {
      final store = _MemKvStore();
      final vm = VaultManager(
        store: store,
        biometrics: _FakeBio(),
        defaultKdfParams: fastKdf,
      );
      final s = await vm.createVault('1', 'MasterPass#2026');

      SignalStoreKeyRing.clearKey();
      expect(() => SignalStoreKeyRing.encryptValue('secret'), throwsStateError);

      SignalStoreKeyRing.setKey(s.signalSubkey);
      final enc = SignalStoreKeyRing.encryptValue('my-identity-private-key');
      expect(enc.startsWith('enc1:'), isTrue);
      expect(enc.contains('my-identity-private-key'), isFalse);
      expect(SignalStoreKeyRing.decryptValue(enc), 'my-identity-private-key');

      SignalStoreKeyRing.clearKey();
      s.lock();
      expect(() => SignalStoreKeyRing.decryptValue(enc), throwsStateError);
    });
  });
}
