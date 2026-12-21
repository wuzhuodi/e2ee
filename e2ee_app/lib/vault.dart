import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:libsignal/libsignal.dart';
import 'package:local_auth/local_auth.dart';

/// 解锁方式枚举。
enum UnlockMethod {
  password,
  pin,
  biometric;

  static UnlockMethod fromName(String? name) {
    return switch (name) {
      'pin' => UnlockMethod.pin,
      'biometric' => UnlockMethod.biometric,
      _ => UnlockMethod.password,
    };
  }
}

/// 每用户的安全锁与通知偏好（非敏感配置，不含任何明文密钥）。
class VaultPrefs {
  const VaultPrefs({
    this.requireUnlockOnLaunch = true,
    this.unlockMethod = UnlockMethod.password,
    this.autoLockSeconds = 300,
    this.notificationsEnabled = true,
  });

  factory VaultPrefs.fromJson(Map<String, dynamic> j) {
    return VaultPrefs(
      requireUnlockOnLaunch: j['require_unlock_on_launch'] as bool? ?? true,
      unlockMethod: UnlockMethod.fromName(j['unlock_method'] as String?),
      autoLockSeconds: j['auto_lock_seconds'] as int? ?? 300,
      notificationsEnabled: j['notifications_enabled'] as bool? ?? true,
    );
  }

  /// 每次冷启动是否必须验证。
  final bool requireUnlockOnLaunch;

  /// 当前首选解锁方式。
  final UnlockMethod unlockMethod;

  /// 切后台自动锁定超时时间（秒）：0=立即锁，-1=不自动锁，默认 300 秒（5 分钟）。
  final int autoLockSeconds;

  /// 是否开启新消息本地通知。
  final bool notificationsEnabled;

  VaultPrefs copyWith({
    bool? requireUnlockOnLaunch,
    UnlockMethod? unlockMethod,
    int? autoLockSeconds,
    bool? notificationsEnabled,
  }) {
    return VaultPrefs(
      requireUnlockOnLaunch:
          requireUnlockOnLaunch ?? this.requireUnlockOnLaunch,
      unlockMethod: unlockMethod ?? this.unlockMethod,
      autoLockSeconds: autoLockSeconds ?? this.autoLockSeconds,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'require_unlock_on_launch': requireUnlockOnLaunch,
        'unlock_method': unlockMethod.name,
        'auto_lock_seconds': autoLockSeconds,
        'notifications_enabled': notificationsEnabled,
      };
}

/// 密码错误异常。
class VaultWrongPasswordException implements Exception {
  const VaultWrongPasswordException([this.message = '本地主密码错误']);
  final String message;
  @override
  String toString() => message;
}

/// PIN 码错误异常（携带剩余尝试次数）。
class VaultWrongPinException implements Exception {
  const VaultWrongPinException(this.remainingAttempts);
  final int remainingAttempts;
  @override
  String toString() => 'PIN 码错误，还可尝试 $remainingAttempts 次';
}

/// PIN 码连续输错达上限，快捷槽已删除，必须回退主密码。
class VaultPinLockedException implements Exception {
  const VaultPinLockedException([
    this.message = 'PIN 码连续输错 5 次，已清除 PIN 快捷解锁，请使用本地主密码解锁',
  ]);
  final String message;
  @override
  String toString() => message;
}

/// 生物验证失败、取消或失效异常。
class VaultBiometricFailedException implements Exception {
  const VaultBiometricFailedException([
    this.message = '生物验证未通过，请改用 PIN 码或本地主密码解锁',
  ]);
  final String message;
  @override
  String toString() => message;
}

/// 内存态解锁会话：仅在解锁期间持有 DEK 与两把派生子密钥，锁定时显式清零。
class VaultSession {
  VaultSession._(
    this.username,
    this._dek,
    this._dbSubkey,
    this._signalSubkey,
  );

  final String username;
  final Uint8List _dek;
  final Uint8List _dbSubkey;
  final Uint8List _signalSubkey;
  bool _locked = false;

  bool get isLocked => _locked;

  Uint8List get dbSubkey {
    if (_locked) throw StateError('本地保险库已锁定');
    return Uint8List.fromList(_dbSubkey);
  }

  String get dbSubkeyHex {
    if (_locked) throw StateError('本地保险库已锁定');
    return _bytesToHex(_dbSubkey);
  }

  Uint8List get signalSubkey {
    if (_locked) throw StateError('本地保险库已锁定');
    return Uint8List.fromList(_signalSubkey);
  }

  /// 锁定并显式清零内存中的 DEK 与所有衍生子密钥。
  void lock() {
    if (_locked) return;
    _locked = true;
    _dek.fillRange(0, _dek.length, 0);
    _dbSubkey.fillRange(0, _dbSubkey.length, 0);
    _signalSubkey.fillRange(0, _signalSubkey.length, 0);
  }
}

/// 旧版明文密钥迁移结果。
class LegacyMigrationResult {
  const LegacyMigrationResult({
    required this.session,
    required this.legacyDbKeyHex,
  });

  final VaultSession session;
  final String legacyDbKeyHex;
}

/// 可注入的底层键值存储接口（生产用 FlutterSecureStorage，单测用内存实现）。
abstract class VaultKvStore {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
  Future<bool> containsKey(String key);
}

class SecureStorageVaultKvStore implements VaultKvStore {
  const SecureStorageVaultKvStore();
  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);

  @override
  Future<bool> containsKey(String key) => _storage.containsKey(key: key);
}

/// 可注入的生物验证适配器。
abstract class BiometricAdapter {
  Future<bool> isAvailable();
  Future<String> enrolledSignature();
  Future<bool> authenticate(String reason);
}

class LocalAuthBiometricAdapter implements BiometricAdapter {
  LocalAuthBiometricAdapter();
  final LocalAuthentication _auth = LocalAuthentication();

  @override
  Future<bool> isAvailable() async {
    if (kIsWeb) return false;
    try {
      final supported = await _auth.isDeviceSupported();
      if (!supported) return false;
      final canCheck = await _auth.canCheckBiometrics;
      if (!canCheck) return false;
      final types = await _auth.getAvailableBiometrics();
      return types.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<String> enrolledSignature() async {
    try {
      final types = await _auth.getAvailableBiometrics();
      final names = types.map((t) => t.name).toList()..sort();
      return names.join(',');
    } catch (_) {
      return '';
    }
  }

  @override
  Future<bool> authenticate(String reason) async {
    try {
      return await _auth.authenticate(
        localizedReason: reason,
        biometricOnly: true,
        persistAcrossBackgrounding: true,
      );
    } on PlatformException {
      return false;
    } catch (_) {
      return false;
    }
  }
}

/// Argon2id KDF 参数配置。
class KdfParams {
  const KdfParams({
    required this.memoryKib,
    required this.iterations,
    required this.parallelism,
  });

  factory KdfParams.fromJson(Map<String, dynamic> j) {
    return KdfParams(
      memoryKib: j['memory_kib'] as int? ?? 32768,
      iterations: j['iterations'] as int? ?? 3,
      parallelism: j['parallelism'] as int? ?? 1,
    );
  }

  /// 默认平台参数（目标单次解锁 0.3~1 秒，同时具备高内存抗 GPU 爆破成本）。
  factory KdfParams.platformDefault() {
    if (!kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS)) {
      return const KdfParams(memoryKib: 65536, iterations: 3, parallelism: 1);
    }
    return const KdfParams(memoryKib: 32768, iterations: 3, parallelism: 1);
  }

  final int memoryKib;
  final int iterations;
  final int parallelism;

  Map<String, dynamic> toJson() => {
        'memory_kib': memoryKib,
        'iterations': iterations,
        'parallelism': parallelism,
      };
}

/// 本地密钥保险库管理：Argon2id 密码派生 + Aes256GcmSiv 信封加密 + HKDF 子密钥 +
/// PIN 快捷解锁（双层保护，5 次失败自动抹除）+ 生物验证快捷解锁。
class VaultManager {
  VaultManager({
    VaultKvStore? store,
    BiometricAdapter? biometrics,
    this.defaultKdfParams,
  })  : _store = store ?? const SecureStorageVaultKvStore(),
        _biometrics = biometrics ?? LocalAuthBiometricAdapter();

  static final VaultManager instance = VaultManager();

  static const int maxPinAttempts = 5;
  static const int minMasterPasswordLength = 8;
  static const String _dbSubkeyInfo = 'e2ee/local-db/v1';
  static const String _signalSubkeyInfo = 'e2ee/signal-store/v1';
  static const String _pinCombineInfo = 'e2ee/pin-slot/v1';

  final VaultKvStore _store;
  final BiometricAdapter _biometrics;
  final KdfParams? defaultKdfParams;

  String _vaultMetaKey(String user) => 'vault_meta_$user';
  String _pinWrappedKey(String user) => 'pin_wrapped_dek_$user';
  String _pinDeviceKey(String user) => 'pin_device_key_$user';
  String _pinFailCountKey(String user) => 'pin_fail_count_$user';
  String _bioWrappedKey(String user) => 'bio_wrapped_dek_$user';
  String _bioWrapSecretKey(String user) => 'bio_wrap_secret_$user';
  String _prefsKey(String user) => 'vault_prefs_$user';
  String _legacyUserDbKey(String user) => 'db_key_$user';
  static const String _legacyGlobalDbKey = 'db_key';

  KdfParams get _kdfParams => defaultKdfParams ?? KdfParams.platformDefault();

  Future<bool> hasVault(String username) =>
      _store.containsKey(_vaultMetaKey(username));

  Future<bool> hasLegacyPlainKey(String username) async {
    if (await _store.containsKey(_legacyUserDbKey(username))) return true;
    return _store.containsKey(_legacyGlobalDbKey);
  }

  Future<bool> hasPinUnlock(String username) async {
    return (await _store.containsKey(_pinWrappedKey(username))) &&
        (await _store.containsKey(_pinDeviceKey(username)));
  }

  Future<bool> hasBiometricUnlock(String username) async {
    return (await _store.containsKey(_bioWrappedKey(username))) &&
        (await _store.containsKey(_bioWrapSecretKey(username)));
  }

  Future<bool> isBiometricAvailable() => _biometrics.isAvailable();

  Future<int> pinRemainingAttempts(String username) async {
    final s = await _store.read(_pinFailCountKey(username));
    final fails = int.tryParse(s ?? '') ?? 0;
    return max(0, maxPinAttempts - fails);
  }

  Future<VaultPrefs> loadPrefs(String username) async {
    final raw = await _store.read(_prefsKey(username));
    if (raw == null) return const VaultPrefs();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return VaultPrefs.fromJson(decoded);
      }
    } catch (_) {}
    return const VaultPrefs();
  }

  Future<void> savePrefs(String username, VaultPrefs prefs) async {
    await _store.write(_prefsKey(username), jsonEncode(prefs.toJson()));
  }

  /// 首次创建保险库：生成随机 32 字节 DEK，用主密码派生 KEK 包裹并持久化 vault_meta_$username。
  Future<VaultSession> createVault(String username, String password) async {
    if (password.length < minMasterPasswordLength) {
      throw ArgumentError('本地主密码长度至少 $minMasterPasswordLength 位');
    }
    if (await hasVault(username)) {
      throw StateError('该账号已存在本地保险库，请直接解锁或重置本地数据');
    }
    final dek = _randomBytes(32);
    await _writeVaultMeta(username, dek, password);
    return _buildSession(username, dek);
  }

  /// 迁移旧版明文 db_key：生成新的加密信封 vault_meta_$username，并返回旧 db_key 供 DB 就地重加密。
  Future<LegacyMigrationResult> migrateLegacyKey(
    String username,
    String newPassword,
  ) async {
    if (newPassword.length < minMasterPasswordLength) {
      throw ArgumentError('本地主密码长度至少 $minMasterPasswordLength 位');
    }
    final legacyHex = (await _store.read(_legacyUserDbKey(username))) ??
        (await _store.read(_legacyGlobalDbKey));
    if (legacyHex == null || legacyHex.isEmpty) {
      throw StateError('未找到旧版明文数据库密钥');
    }

    final dek = _randomBytes(32);
    await _writeVaultMeta(username, dek, newPassword);
    final session = await _buildSession(username, dek);
    return LegacyMigrationResult(session: session, legacyDbKeyHex: legacyHex);
  }

  /// 在旧数据库完成重加密后调用，立即删除旧版明文 db_key_$username 与 db_key。
  Future<void> deleteLegacyPlainKeys(String username) async {
    await _store.delete(_legacyUserDbKey(username));
    await _store.delete(_legacyGlobalDbKey);
  }

  /// 若旧数据库重加密中途异常失败，回滚刚写入的 vault_meta_$username 以便下次重试迁移。
  Future<void> rollbackUnfinishedMigration(String username) async {
    await _store.delete(_vaultMetaKey(username));
  }

  /// 用本地主密码解锁保险库。
  Future<VaultSession> unlock(String username, String password) async {
    final dek = await _unwrapDekWithPassword(username, password);
    return _buildSession(username, dek);
  }

  /// 仅重新包裹同一个 DEK，无需重写聊天数据库与 Signal 密钥。
  Future<void> changePassword(
    String username,
    String oldPassword,
    String newPassword,
  ) async {
    if (newPassword.length < minMasterPasswordLength) {
      throw ArgumentError('新密码长度至少 $minMasterPasswordLength 位');
    }
    final dek = await _unwrapDekWithPassword(username, oldPassword);
    try {
      await _writeVaultMeta(username, dek, newPassword);
    } finally {
      dek.fillRange(0, dek.length, 0);
    }
  }

  /// 启用或修改 PIN 码快捷解锁（4~8 位数字，需先验证本地主密码）。
  Future<void> enablePinUnlock(
    String username,
    String masterPassword,
    String pin,
  ) async {
    if (!RegExp(r'^\d{4,8}$').hasMatch(pin)) {
      throw ArgumentError('PIN 码需为 4~8 位数字');
    }
    final dek = await _unwrapDekWithPassword(username, masterPassword);
    final deviceSecret = _randomBytes(32);
    final salt = _randomBytes(16);
    final nonce = _randomBytes(12);
    final kdf = _kdfParams;
    Uint8List? pinKdfKey;
    Uint8List? wrapKey;
    try {
      pinKdfKey = await _deriveArgon2id(pin, salt, kdf);
      wrapKey = await _hkdfCombine(pinKdfKey, deviceSecret, _pinCombineInfo);
      final wrapped = _aesWrap(wrapKey, nonce, dek);

      await _store.write(_pinDeviceKey(username), base64Encode(deviceSecret));
      await _store.write(
        _pinWrappedKey(username),
        jsonEncode({
          'version': 1,
          'kdf': 'argon2id',
          'salt': base64Encode(salt),
          'kdf_params': kdf.toJson(),
          'nonce': base64Encode(nonce),
          'wrapped_dek': base64Encode(wrapped),
        }),
      );
      await _store.delete(_pinFailCountKey(username));
    } finally {
      dek.fillRange(0, dek.length, 0);
      deviceSecret.fillRange(0, deviceSecret.length, 0);
      pinKdfKey?.fillRange(0, pinKdfKey.length, 0);
      wrapKey?.fillRange(0, wrapKey.length, 0);
    }
  }

  /// 关闭 PIN 码快捷解锁并删除相关槽位。
  Future<void> disablePinUnlock(String username) async {
    await _store.delete(_pinWrappedKey(username));
    await _store.delete(_pinDeviceKey(username));
    await _store.delete(_pinFailCountKey(username));
    final prefs = await loadPrefs(username);
    if (prefs.unlockMethod == UnlockMethod.pin) {
      final fallback = await hasBiometricUnlock(username)
          ? UnlockMethod.biometric
          : UnlockMethod.password;
      await savePrefs(username, prefs.copyWith(unlockMethod: fallback));
    }
  }

  /// 使用 PIN 码解锁；连续失败达 5 次时自动删除 pin_wrapped_dek 并强制回退主密码。
  Future<VaultSession> unlockWithPin(String username, String pin) async {
    final metaRaw = await _store.read(_pinWrappedKey(username));
    final devRaw = await _store.read(_pinDeviceKey(username));
    if (metaRaw == null || devRaw == null) {
      throw const VaultPinLockedException('尚未启用 PIN 码解锁，请使用本地主密码');
    }

    final meta = jsonDecode(metaRaw) as Map<String, dynamic>;
    final salt = Uint8List.fromList(base64Decode(meta['salt'] as String));
    final nonce = Uint8List.fromList(base64Decode(meta['nonce'] as String));
    final wrapped =
        Uint8List.fromList(base64Decode(meta['wrapped_dek'] as String));
    final kdf =
        KdfParams.fromJson(meta['kdf_params'] as Map<String, dynamic>);
    final deviceSecret = Uint8List.fromList(base64Decode(devRaw));

    Uint8List? pinKdfKey;
    Uint8List? wrapKey;
    try {
      pinKdfKey = await _deriveArgon2id(pin, salt, kdf);
      wrapKey = await _hkdfCombine(pinKdfKey, deviceSecret, _pinCombineInfo);
      final dek = _aesUnwrap(wrapKey, nonce, wrapped);
      await _store.delete(_pinFailCountKey(username));
      return await _buildSession(username, dek);
    } catch (_) {
      final currentFails =
          (int.tryParse((await _store.read(_pinFailCountKey(username))) ?? '') ??
                  0) +
              1;
      if (currentFails >= maxPinAttempts) {
        await disablePinUnlock(username);
        throw const VaultPinLockedException();
      }
      await _store.write(_pinFailCountKey(username), '$currentFails');
      throw VaultWrongPinException(maxPinAttempts - currentFails);
    } finally {
      deviceSecret.fillRange(0, deviceSecret.length, 0);
      pinKdfKey?.fillRange(0, pinKdfKey.length, 0);
      wrapKey?.fillRange(0, wrapKey.length, 0);
    }
  }

  /// 启用生物验证解锁（指纹 / 面容 / Windows Hello，需先验证本地主密码）。
  Future<void> enableBiometricUnlock(
    String username,
    String masterPassword,
  ) async {
    if (!await _biometrics.isAvailable()) {
      throw const VaultBiometricFailedException('当前设备不支持或未录入生物特征');
    }
    final dek = await _unwrapDekWithPassword(username, masterPassword);
    final bioSecret = _randomBytes(32);
    final nonce = _randomBytes(12);
    try {
      final authed = await _biometrics.authenticate('验证生物特征以启用快捷解锁');
      if (!authed) {
        throw const VaultBiometricFailedException('生物验证未通过，未启用');
      }
      final sig = await _biometrics.enrolledSignature();
      final wrapped = _aesWrap(bioSecret, nonce, dek);
      await _store.write(_bioWrapSecretKey(username), base64Encode(bioSecret));
      await _store.write(
        _bioWrappedKey(username),
        jsonEncode({
          'version': 1,
          'nonce': base64Encode(nonce),
          'wrapped_dek': base64Encode(wrapped),
          'enrolled_sig': sig,
        }),
      );
    } finally {
      dek.fillRange(0, dek.length, 0);
      bioSecret.fillRange(0, bioSecret.length, 0);
    }
  }

  /// 关闭生物验证快捷解锁。
  Future<void> disableBiometricUnlock(String username) async {
    await _store.delete(_bioWrappedKey(username));
    await _store.delete(_bioWrapSecretKey(username));
    final prefs = await loadPrefs(username);
    if (prefs.unlockMethod == UnlockMethod.biometric) {
      final fallback = await hasPinUnlock(username)
          ? UnlockMethod.pin
          : UnlockMethod.password;
      await savePrefs(username, prefs.copyWith(unlockMethod: fallback));
    }
  }

  /// 使用系统级生物验证解锁；验证失败、取消或生物特征集合变更时自动失效并提示回退。
  Future<VaultSession> unlockWithBiometrics(String username) async {
    final metaRaw = await _store.read(_bioWrappedKey(username));
    final secRaw = await _store.read(_bioWrapSecretKey(username));
    if (metaRaw == null || secRaw == null) {
      throw const VaultBiometricFailedException('尚未启用生物验证解锁');
    }
    if (!await _biometrics.isAvailable()) {
      await disableBiometricUnlock(username);
      throw const VaultBiometricFailedException('系统生物验证不可用，请使用密码解锁');
    }

    final meta = jsonDecode(metaRaw) as Map<String, dynamic>;
    final savedSig = meta['enrolled_sig'] as String? ?? '';
    final currentSig = await _biometrics.enrolledSignature();
    if (savedSig.isNotEmpty && currentSig != savedSig) {
      // 检测到生物特征集合变化，自动失效生物解锁槽并要求回退
      await disableBiometricUnlock(username);
      throw const VaultBiometricFailedException('检测到设备生物特征变更，请改用本地主密码重新验证');
    }

    final authed = await _biometrics.authenticate('验证身份以解锁端到端加密聊天');
    if (!authed) {
      throw const VaultBiometricFailedException();
    }

    final bioSecret = Uint8List.fromList(base64Decode(secRaw));
    final nonce = Uint8List.fromList(base64Decode(meta['nonce'] as String));
    final wrapped =
        Uint8List.fromList(base64Decode(meta['wrapped_dek'] as String));
    try {
      final dek = _aesUnwrap(bioSecret, nonce, wrapped);
      return await _buildSession(username, dek);
    } catch (_) {
      await disableBiometricUnlock(username);
      throw const VaultBiometricFailedException('生物解锁密钥已失效，请使用本地主密码解锁');
    } finally {
      bioSecret.fillRange(0, bioSecret.length, 0);
    }
  }

  /// 彻底清除该用户的保险库元数据、快捷解锁槽、偏好与旧版明文密钥。
  Future<void> wipeVault(String username) async {
    await _store.delete(_vaultMetaKey(username));
    await _store.delete(_pinWrappedKey(username));
    await _store.delete(_pinDeviceKey(username));
    await _store.delete(_pinFailCountKey(username));
    await _store.delete(_bioWrappedKey(username));
    await _store.delete(_bioWrapSecretKey(username));
    await _store.delete(_prefsKey(username));
    await _store.delete(_legacyUserDbKey(username));
    await _store.delete(_legacyGlobalDbKey);
  }

  // -------------------------------------------------------------------------
  // 内部密码学原语
  // -------------------------------------------------------------------------

  Future<void> _writeVaultMeta(
    String username,
    Uint8List dek,
    String password,
  ) async {
    final salt = _randomBytes(16);
    final nonce = _randomBytes(12);
    final kdf = _kdfParams;
    final kek = await _deriveArgon2id(password, salt, kdf);
    try {
      final wrapped = _aesWrap(kek, nonce, dek);
      await _store.write(
        _vaultMetaKey(username),
        jsonEncode({
          'version': 1,
          'kdf': 'argon2id',
          'salt': base64Encode(salt),
          'kdf_params': kdf.toJson(),
          'nonce': base64Encode(nonce),
          'wrapped_dek': base64Encode(wrapped),
        }),
      );
    } finally {
      kek.fillRange(0, kek.length, 0);
    }
  }

  Future<Uint8List> _unwrapDekWithPassword(
    String username,
    String password,
  ) async {
    final raw = await _store.read(_vaultMetaKey(username));
    if (raw == null) {
      throw const VaultWrongPasswordException('尚未初始化本地保险库');
    }
    final meta = jsonDecode(raw) as Map<String, dynamic>;
    final salt = Uint8List.fromList(base64Decode(meta['salt'] as String));
    final nonce = Uint8List.fromList(base64Decode(meta['nonce'] as String));
    final wrapped =
        Uint8List.fromList(base64Decode(meta['wrapped_dek'] as String));
    final kdf =
        KdfParams.fromJson(meta['kdf_params'] as Map<String, dynamic>);

    final kek = await _deriveArgon2id(password, salt, kdf);
    try {
      return _aesUnwrap(kek, nonce, wrapped);
    } catch (_) {
      throw const VaultWrongPasswordException();
    } finally {
      kek.fillRange(0, kek.length, 0);
    }
  }

  Future<VaultSession> _buildSession(String username, Uint8List dek) async {
    final dbSubkey = await _hkdfExpand(dek, _dbSubkeyInfo);
    final signalSubkey = await _hkdfExpand(dek, _signalSubkeyInfo);
    return VaultSession._(username, dek, dbSubkey, signalSubkey);
  }

  static Future<Uint8List> _deriveArgon2id(
    String secret,
    Uint8List salt,
    KdfParams params,
  ) async {
    final secretBytes = Uint8List.fromList(utf8.encode(secret));
    final mem = params.memoryKib;
    final iter = params.iterations;
    final par = params.parallelism;
    return Isolate.run(() async {
      final alg = crypto.Argon2id(
        memory: mem,
        parallelism: par,
        iterations: iter,
        hashLength: 32,
      );
      final key = await alg.deriveKey(
        secretKey: crypto.SecretKey(secretBytes),
        nonce: salt,
      );
      final bytes = await key.extractBytes();
      return Uint8List.fromList(bytes);
    });
  }

  static Future<Uint8List> _hkdfExpand(Uint8List ikm, String info) async {
    final hkdf = crypto.Hkdf(
      hmac: crypto.Hmac.sha256(),
      outputLength: 32,
    );
    final key = await hkdf.deriveKey(
      secretKey: crypto.SecretKey(ikm),
      nonce: const <int>[],
      info: utf8.encode(info),
    );
    return Uint8List.fromList(await key.extractBytes());
  }

  static Future<Uint8List> _hkdfCombine(
    Uint8List a,
    Uint8List b,
    String info,
  ) async {
    final combined = Uint8List(a.length + b.length)
      ..setRange(0, a.length, a)
      ..setRange(a.length, a.length + b.length, b);
    try {
      return await _hkdfExpand(combined, info);
    } finally {
      combined.fillRange(0, combined.length, 0);
    }
  }

  static Uint8List _aesWrap(Uint8List key, Uint8List nonce, Uint8List plain) {
    final cipher = Aes256GcmSiv(key: key);
    return cipher.encrypt(
      plaintext: plain,
      nonce: nonce,
      associatedData: Uint8List(0),
    );
  }

  static Uint8List _aesUnwrap(Uint8List key, Uint8List nonce, Uint8List ct) {
    final cipher = Aes256GcmSiv(key: key);
    return cipher.decrypt(
      ciphertext: ct,
      nonce: nonce,
      associatedData: Uint8List(0),
    );
  }

  static Uint8List _randomBytes(int length) {
    final r = Random.secure();
    return Uint8List.fromList(List.generate(length, (_) => r.nextInt(256)));
  }
}

String _bytesToHex(Uint8List bytes) {
  final buf = StringBuffer();
  for (final b in bytes) {
    buf.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return buf.toString();
}
