import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';

import 'package:cryptography/cryptography.dart' as crypto;
import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:libsignal/libsignal.dart';

import 'account_storage.dart';
import 'l10n/app_locale.dart';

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
    this.skipUnlockOnWarmStart = false,
    this.unlockMethod = UnlockMethod.password,
    this.autoLockSeconds = 300,
    this.notificationsEnabled = true,
  });

  factory VaultPrefs.fromJson(Map<String, dynamic> j) {
    // 兼容忽略旧键 'require_unlock_on_launch'，默认 false（热启动也要验证）。
    return VaultPrefs(
      skipUnlockOnWarmStart: j['skip_unlock_on_warm_start'] as bool? ?? false,
      unlockMethod: UnlockMethod.fromName(j['unlock_method'] as String?),
      autoLockSeconds: j['auto_lock_seconds'] as int? ?? 300,
      notificationsEnabled: j['notifications_enabled'] as bool? ?? true,
    );
  }

  /// 热启动免验证开关：
  /// - true：后台切前台 / Windows 托盘恢复时不要求重新验证（冷启动仍需验证）；
  /// - false（默认）：切入后台即锁定，热启动与冷启动均需重新验证。
  final bool skipUnlockOnWarmStart;

  /// 当前首选解锁方式。
  final UnlockMethod unlockMethod;

  /// 仅当 [skipUnlockOnWarmStart] == true 时作为长时间后台兜底锁定超时（秒）：
  /// 0=立即锁，-1=不自动锁（纯热启动免验），默认 300 秒（5 分钟）。
  final int autoLockSeconds;

  /// 是否开启新消息本地通知。
  final bool notificationsEnabled;

  VaultPrefs copyWith({
    bool? skipUnlockOnWarmStart,
    UnlockMethod? unlockMethod,
    int? autoLockSeconds,
    bool? notificationsEnabled,
  }) {
    return VaultPrefs(
      skipUnlockOnWarmStart:
          skipUnlockOnWarmStart ?? this.skipUnlockOnWarmStart,
      unlockMethod: unlockMethod ?? this.unlockMethod,
      autoLockSeconds: autoLockSeconds ?? this.autoLockSeconds,
      notificationsEnabled: notificationsEnabled ?? this.notificationsEnabled,
    );
  }

  Map<String, dynamic> toJson() => {
        'skip_unlock_on_warm_start': skipUnlockOnWarmStart,
        'unlock_method': unlockMethod.name,
        'auto_lock_seconds': autoLockSeconds,
        'notifications_enabled': notificationsEnabled,
      };
}

/// 密码错误异常。
class VaultWrongPasswordException implements Exception {
  const VaultWrongPasswordException([this._message]);
  final String? _message;
  String get message => _message ?? appL10n.vaultWrongPassword;
  @override
  String toString() => message;
}

/// 连续主密码错误后的渐进式退避限流异常。
class VaultRateLimitedException implements Exception {
  const VaultRateLimitedException(this.remainingSeconds);
  final int remainingSeconds;
  @override
  String toString() => appL10n.vaultRateLimited(remainingSeconds);
}

/// PIN 码错误异常（携带剩余尝试次数）。
class VaultWrongPinException implements Exception {
  const VaultWrongPinException(this.remainingAttempts);
  final int remainingAttempts;
  @override
  String toString() => appL10n.vaultWrongPin(remainingAttempts);
}

/// PIN 码连续输错达上限，快捷槽已删除，必须回退主密码。
class VaultPinLockedException implements Exception {
  const VaultPinLockedException([this._message]);
  final String? _message;
  String get message => _message ?? appL10n.vaultPinLocked;
  @override
  String toString() => message;
}

/// 生物验证失败或用户取消异常（不删除槽位，允许重试）。
class VaultBiometricFailedException implements Exception {
  const VaultBiometricFailedException([this._message]);
  final String? _message;
  String get message => _message ?? appL10n.vaultBioFailed;
  @override
  String toString() => message;
}

/// 硬件绑定生物密钥因生物特征集合变更或系统重置已失效（自动清除槽位，需主密码重绑）。
class VaultBiometricInvalidatedException extends VaultBiometricFailedException {
  const VaultBiometricInvalidatedException([super._message]);

  @override
  String get message => _message ?? appL10n.vaultBioInvalidated;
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
    if (_locked) throw StateError(appL10n.errVaultLocked);
    return Uint8List.fromList(_dbSubkey);
  }

  String get dbSubkeyHex {
    if (_locked) throw StateError(appL10n.errVaultLocked);
    return _bytesToHex(_dbSubkey);
  }

  Uint8List get signalSubkey {
    if (_locked) throw StateError(appL10n.errVaultLocked);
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

/// 硬件绑定生物密钥适配器：
/// - Android：AndroidKeyStore 硬件密钥 + CryptoObject + setInvalidatedByBiometricEnrollment(true)
/// - iOS：Keychain + SecAccessControl(.biometryCurrentSet)
/// - 桌面端等无法硬件绑定环境：明确返回不可用，不以纯前端 bool 门禁冒充硬件防篡改。
abstract class BiometricAdapter {
  Future<bool> isAvailable();

  /// 在硬件受保护密钥下加密/存入 DEK，返回可持久化到元数据槽位的非敏感结构（如 iv/ciphertext）。
  Future<Map<String, dynamic>> wrapDek({
    required String alias,
    required Uint8List dek,
    required String reason,
  });

  /// 触发系统生物识别并由硬件密钥解包释放 DEK；生物特征变更时抛出 [VaultBiometricInvalidatedException]。
  Future<Uint8List> unwrapDek({
    required String alias,
    required Map<String, dynamic> wrappedMeta,
    required String reason,
  });

  Future<void> deleteKey(String alias);
}

class HardwareBiometricAdapter implements BiometricAdapter {
  const HardwareBiometricAdapter();

  static const MethodChannel _channel =
      MethodChannel('com.example.e2ee_app/biometric_key');

  static bool get _isMobilePlatform =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS);

  @override
  Future<bool> isAvailable() async {
    if (!_isMobilePlatform) return false;
    try {
      final res = await _channel.invokeMethod<bool>('isHardwareKeySupported');
      return res ?? false;
    } catch (_) {
      return false;
    }
  }

  @override
  Future<Map<String, dynamic>> wrapDek({
    required String alias,
    required Uint8List dek,
    required String reason,
  }) async {
    final l10n = appL10n;
    if (!_isMobilePlatform) {
      throw VaultBiometricFailedException(l10n.vaultBioUnsupportedPlatform);
    }
    try {
      final res = await _channel.invokeMapMethod<String, dynamic>(
        'wrapWithBiometric',
        {
          'alias': alias,
          'plaintext': base64Encode(dek),
          'reason': reason,
          'title': l10n.vaultBioPromptTitleEnable,
          'cancelText': l10n.vaultBioPromptCancel,
        },
      );
      if (res == null) {
        throw VaultBiometricFailedException(l10n.vaultBioEnableFailed);
      }
      return Map<String, dynamic>.from(res);
    } on PlatformException catch (e) {
      if (e.code == 'UNSUPPORTED') {
        throw VaultBiometricFailedException(l10n.errBiometricUnsupported);
      }
      if (e.code == 'AUTH_CANCELED') {
        throw VaultBiometricFailedException(l10n.vaultBioCanceledNotEnabled);
      }
      if (e.code == 'AUTH_LOCKOUT') {
        throw VaultBiometricFailedException(l10n.vaultBioLockoutWait);
      }
      if (e.code == 'AUTH_FAILED') {
        throw VaultBiometricFailedException(l10n.vaultBioFailedNotEnabled);
      }
      throw VaultBiometricFailedException(l10n.vaultBioEnableRetry);
    }
  }

  @override
  Future<Uint8List> unwrapDek({
    required String alias,
    required Map<String, dynamic> wrappedMeta,
    required String reason,
  }) async {
    final l10n = appL10n;
    if (!_isMobilePlatform) {
      throw VaultBiometricInvalidatedException(l10n.vaultBioUnsupportedUnlock);
    }
    try {
      final args = <String, dynamic>{
        'alias': alias,
        'reason': reason,
        'title': l10n.vaultBioPromptTitleUnlock,
        'cancelText': l10n.vaultBioPromptUsePassword,
      };
      if (wrappedMeta['iv'] != null) args['iv'] = wrappedMeta['iv'];
      if (wrappedMeta['ciphertext'] != null) {
        args['ciphertext'] = wrappedMeta['ciphertext'];
      }
      final b64 = await _channel.invokeMethod<String>(
        'unwrapWithBiometric',
        args,
      );
      if (b64 == null || b64.isEmpty) {
        throw const VaultBiometricFailedException();
      }
      return Uint8List.fromList(base64Decode(b64));
    } on PlatformException catch (e) {
      if (e.code == 'KEY_INVALIDATED' || e.code == 'UNSUPPORTED') {
        throw const VaultBiometricInvalidatedException();
      }
      if (e.code == 'AUTH_CANCELED') {
        throw VaultBiometricFailedException(l10n.vaultBioCanceledUnlock);
      }
      if (e.code == 'AUTH_LOCKOUT') {
        throw VaultBiometricFailedException(l10n.vaultBioLockoutUnlock);
      }
      throw const VaultBiometricFailedException();
    }
  }

  @override
  Future<void> deleteKey(String alias) async {
    if (!_isMobilePlatform) return;
    try {
      await _channel.invokeMethod<void>('deleteKey', {'alias': alias});
    } catch (_) {}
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
    final mem = (j['memory_kib'] as int? ?? 32768).clamp(1024, 262144);
    final iter = (j['iterations'] as int? ?? 3).clamp(1, 16);
    final par = (j['parallelism'] as int? ?? 1).clamp(1, 8);
    return KdfParams(
      memoryKib: mem,
      iterations: iter,
      parallelism: par,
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

/// 本地密钥保险库管理：Argon2id 密码派生 + Aes256GcmSiv(AAD) 信封加密 + HKDF 子密钥 +
/// PIN 快捷解锁（6~8 位数字，双层保护，5 次密码学认证失败自动抹除）+ 硬件绑定生物验证解锁。
class VaultManager {
  VaultManager({
    VaultKvStore? store,
    BiometricAdapter? biometrics,
    this.defaultKdfParams,
    DateTime Function()? clock,
  })  : _store = store ?? const SecureStorageVaultKvStore(),
        _biometrics = biometrics ?? const HardwareBiometricAdapter(),
        _clock = clock ?? DateTime.now;

  static final VaultManager instance = VaultManager();

  static const int maxPinAttempts = 5;
  static const int minPinLength = 6;
  static const int maxPinLength = 8;
  static const int minMasterPasswordLength = 8;
  static const int _currentEnvelopeVersion = 2;
  static const List<int> _masterBackoffSec = [0, 1, 2, 5, 10];

  static const String _dbSubkeyInfo = 'e2ee/local-db/v1';
  static const String _signalSubkeyInfo = 'e2ee/signal-store/v1';
  static const String _pinCombineInfo = 'e2ee/pin-slot/v1';

  final VaultKvStore _store;
  final BiometricAdapter _biometrics;
  final KdfParams? defaultKdfParams;
  final DateTime Function() _clock;

  final Map<String, int> _masterFailCount = {};
  final Map<String, DateTime> _masterLockoutUntil = {};
  final Set<String> _masterFailLoadedUsers = {};

  String _vaultMetaKey(String user) => 'vault_meta_$user';
  String _masterFailStateKey(String user) => 'master_fail_state_$user';
  String _pinWrappedKey(String user) => 'pin_wrapped_dek_$user';
  String _pinDeviceKey(String user) => 'pin_device_key_$user';
  String _pinFailCountKey(String user) => 'pin_fail_count_$user';
  String _bioWrappedKey(String user) => 'bio_wrapped_dek_$user';
  String _legacyBioWrapSecretKey(String user) => 'bio_wrap_secret_$user';
  String _bioKeyAlias(String user) => 'e2ee_bio_dek_$user';
  String _prefsKey(String user) => 'vault_prefs_$user';
  String _onboardingDoneKey(String user) => 'onboarding_done_$user';
  String _legacyUserDbKey(String user) => 'db_key_$user';
  String _legacyAadOwnerKey(String user) =>
      AccountStorageMigrator.legacyAadOwnerKey(user);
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
    final raw = await _store.read(_bioWrappedKey(username));
    if (raw == null) return false;
    try {
      final meta = jsonDecode(raw);
      return meta is Map<String, dynamic> &&
          meta['hardware_bound'] == true &&
          (meta['version'] as int? ?? 1) >= 2;
    } catch (_) {
      return false;
    }
  }

  Future<bool> isBiometricAvailable() => _biometrics.isAvailable();

  /// 返回当前主密码错误退避剩余秒数（0 表示可立即尝试）。
  int masterBackoffRemainingSeconds(String username) {
    final until = _masterLockoutUntil[username];
    if (until == null) return 0;
    final diff = until.difference(_clock());
    if (diff <= Duration.zero) return 0;
    return (diff.inMilliseconds / 1000).ceil();
  }

  /// 从安全存储预热已持久化的主密码失败退避计数与截止时间，防止强杀重开绕过限流。
  Future<int> loadPersistedMasterBackoffSeconds(String username) async {
    await _ensureMasterFailStateLoaded(username);
    return masterBackoffRemainingSeconds(username);
  }

  Future<void> _ensureMasterFailStateLoaded(String username) async {
    if (_masterFailLoadedUsers.contains(username)) return;
    _masterFailLoadedUsers.add(username);
    try {
      final raw = await _store.read(_masterFailStateKey(username));
      if (raw == null || raw.isEmpty) return;
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return;
      final fails = (decoded['fails'] as num?)?.toInt() ?? 0;
      final untilMs = (decoded['until_ms'] as num?)?.toInt() ?? 0;
      if (fails > 0) {
        _masterFailCount[username] = fails;
      }
      if (untilMs > 0) {
        _masterLockoutUntil[username] =
            DateTime.fromMillisecondsSinceEpoch(untilMs);
      }
    } catch (_) {}
  }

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

  /// 该账号（服务器 + 用户名）在本客户端是否已完成首次登录欢迎引导。
  Future<bool> isOnboardingCompleted(String username) async {
    return (await _store.read(_onboardingDoneKey(username))) == 'true';
  }

  /// 标记该账号在本客户端已完成首次登录欢迎引导。
  Future<void> markOnboardingCompleted(String username) async {
    await _store.write(_onboardingDoneKey(username), 'true');
  }

  /// 首次创建保险库：生成随机 32 字节 DEK，用主密码派生 KEK 包裹并持久化 vault_meta_$username。
  Future<VaultSession> createVault(String username, String password) async {
    if (password.length < minMasterPasswordLength) {
      throw ArgumentError(appL10n.vaultMasterMinLength(minMasterPasswordLength));
    }
    if (await hasVault(username)) {
      throw StateError(appL10n.vaultAlreadyExists);
    }
    final dek = _randomBytes(32);
    try {
      await _writeVaultMeta(username, dek, password);
      return await _buildSession(username, dek);
    } catch (_) {
      dek.fillRange(0, dek.length, 0);
      rethrow;
    }
  }

  /// 迁移旧版明文 db_key：生成新的加密信封 vault_meta_$username，并返回旧 db_key 供 DB 就地重加密。
  Future<LegacyMigrationResult> migrateLegacyKey(
    String username,
    String newPassword,
  ) async {
    if (newPassword.length < minMasterPasswordLength) {
      throw ArgumentError(appL10n.vaultMasterMinLength(minMasterPasswordLength));
    }
    final legacyHex = (await _store.read(_legacyUserDbKey(username))) ??
        (await _store.read(_legacyGlobalDbKey));
    if (legacyHex == null || legacyHex.isEmpty) {
      throw StateError(appL10n.vaultLegacyKeyNotFound);
    }

    final dek = _randomBytes(32);
    try {
      await _writeVaultMeta(username, dek, newPassword);
      final session = await _buildSession(username, dek);
      return LegacyMigrationResult(session: session, legacyDbKeyHex: legacyHex);
    } catch (_) {
      dek.fillRange(0, dek.length, 0);
      rethrow;
    }
  }

  /// 在旧数据库完成重加密后调用，立即删除该账号的旧版明文 `db_key_$username`。
  /// [deleteLegacyGlobalKey] 默认 false，避免同设备多账号场景下误删其他未迁移旧账号共用的全局 `db_key`。
  Future<void> deleteLegacyPlainKeys(
    String username, {
    bool deleteLegacyGlobalKey = false,
  }) async {
    await _store.delete(_legacyUserDbKey(username));
    if (deleteLegacyGlobalKey) {
      await _store.delete(_legacyGlobalDbKey);
    }
  }

  /// 若旧数据库重加密中途异常失败，回滚刚写入的 vault_meta_$username 以便下次重试迁移。
  Future<void> rollbackUnfinishedMigration(String username) async {
    await _store.delete(_vaultMetaKey(username));
  }

  /// 调用方已持有 `_masterLocks[username]` 时使用的主密码解封核心实现（带持久化失败计数与渐进退避）。
  Future<({Uint8List dek, bool needsRewrap})>
      _unwrapDekWithPasswordGuardedMetaUnlocked(
    String username,
    String password, {
    String? serverBase,
  }) async {
    await _ensureMasterFailStateLoaded(username);
    final remain = masterBackoffRemainingSeconds(username);
    if (remain > 0) {
      throw VaultRateLimitedException(remain);
    }
    try {
      final result = await _unwrapDekWithPasswordMeta(
        username,
        password,
        serverBase: serverBase,
      );
      _masterFailCount.remove(username);
      _masterLockoutUntil.remove(username);
      await _store.delete(_masterFailStateKey(username));
      return result;
    } on VaultWrongPasswordException {
      final fails = (_masterFailCount[username] ?? 0) + 1;
      _masterFailCount[username] = fails;
      final delaySec =
          _masterBackoffSec[min(fails, _masterBackoffSec.length - 1)];
      DateTime? until;
      if (delaySec > 0) {
        until = _clock().add(Duration(seconds: delaySec));
        _masterLockoutUntil[username] = until;
      }
      await _store.write(
        _masterFailStateKey(username),
        jsonEncode({
          'fails': fails,
          'until_ms': until?.millisecondsSinceEpoch ?? 0,
        }),
      );
      rethrow;
    }
  }

  /// 用本地主密码解锁保险库（内置跨重启持久化的渐进式错误退避延迟）。
  /// 若该信封来自旧版迁移（携带旧版 `aad_name` 或旧版本），解锁成功后在同一临界区内自动以当前 [username] 重封装。
  Future<VaultSession> unlock(
    String username,
    String password, {
    String? serverBase,
  }) =>
      _withUserLock(_masterLocks, username, () async {
        final res = await _unwrapDekWithPasswordGuardedMetaUnlocked(
          username,
          password,
          serverBase: serverBase,
        );
        if (res.needsRewrap) {
          try {
            await _writeVaultMeta(username, res.dek, password);
            await _cleanupLegacyAadOwnerIfDone(username);
          } catch (e) {
            debugPrint('自动重封装旧版保险库信封失败（不影响本次解锁）: $e');
          }
        }
        return await _buildSession(username, res.dek);
      });

  /// 按用户串行化 PIN 校验与启停操作，杜绝并发修改 pin_fail_count 弱化 5 次锁定限制。
  final Map<String, Future<void>> _pinLocks = {};

  Future<T> _withPinLock<T>(String username, Future<T> Function() fn) {
    return _withUserLock(_pinLocks, username, fn);
  }

  final Map<String, Future<void>> _masterLocks = {};

  Future<T> _withUserLock<T>(Map<String, Future<void>> locks, String username, Future<T> Function() fn) {
    final prev = locks[username] ?? Future<void>.value();
    final done = Completer<void>();
    final next = prev.then((_) => done.future);
    locks[username] = next;
    return prev.then((_) async {
      try {
        return await fn();
      } finally {
        done.complete();
        if (identical(locks[username], next)) {
          locks.remove(username);
        }
      }
    });
  }

  /// 重新包裹 DEK 并先失效旧的 PIN / 生物快捷解锁槽位，全程持有 `_masterLocks`（统一锁序 `_masterLocks -> _pinLocks`），
  /// 彻底杜绝改密窗口内并发注册快捷槽位或覆写 `vault_meta_` 竞态。
  Future<void> changePassword(
    String username,
    String oldPassword,
    String newPassword, {
    String? serverBase,
  }) =>
      _withUserLock(_masterLocks, username, () async {
        if (newPassword.length < minMasterPasswordLength) {
          throw ArgumentError(
            appL10n.vaultNewMasterMinLength(minMasterPasswordLength),
          );
        }
        final dek = (await _unwrapDekWithPasswordGuardedMetaUnlocked(
          username,
          oldPassword,
          serverBase: serverBase,
        ))
            .dek;
        try {
          // 先失效旧的 PIN 与生物识别快捷解锁槽位，再写入新主密码信封，杜绝改密中途崩溃或并发残留旧槽位
          await _withPinLock(username, () => _disablePinUnlockInternal(username));
          await _disableBiometricUnlockInternal(username);
          await _writeVaultMeta(username, dek, newPassword);
          await _cleanupLegacyAadOwnerIfDone(username);
        } finally {
          dek.fillRange(0, dek.length, 0);
        }
      });

  /// 启用或修改 PIN 码快捷解锁（6~8 位数字，需先验证本地主密码；统一遵循 `_masterLocks -> _pinLocks` 锁序）。
  Future<void> enablePinUnlock(
    String username,
    String masterPassword,
    String pin, {
    String? serverBase,
  }) =>
      _withUserLock(
        _masterLocks,
        username,
        () => _withPinLock(username, () async {
          if (!RegExp(r'^\d{6,8}$').hasMatch(pin)) {
            throw ArgumentError(
              appL10n.welcomeErrPinDigits(minPinLength, maxPinLength),
            );
          }
          final dek = (await _unwrapDekWithPasswordGuardedMetaUnlocked(
            username,
            masterPassword,
            serverBase: serverBase,
          ))
              .dek;
        final deviceSecret = _randomBytes(32);
        final salt = _randomBytes(16);
        final nonce = _randomBytes(12);
        final kdf = _kdfParams;
        Uint8List? pinKdfKey;
        Uint8List? wrapKey;
        try {
          pinKdfKey = await _deriveArgon2id(pin, salt, kdf);
          wrapKey = await _hkdfCombine(pinKdfKey, deviceSecret, _pinCombineInfo);
          final aad = _aadFor(username, 'pin', _currentEnvelopeVersion);
          final wrapped = _aesWrap(wrapKey, nonce, dek, aad: aad);

          await _store.write(_pinDeviceKey(username), base64Encode(deviceSecret));
          await _store.write(
            _pinWrappedKey(username),
            jsonEncode({
              'version': _currentEnvelopeVersion,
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
        }),
      );

  Future<void> _disablePinUnlockInternal(String username) async {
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

  /// 关闭 PIN 码快捷解锁并删除相关槽位。
  Future<void> disablePinUnlock(String username) =>
      _withPinLock(username, () => _disablePinUnlockInternal(username));

  /// 使用 PIN 码解锁；仅在明确的密文认证失败（LibSignalException）时递增失败计数，
  /// 连续失败达 5 次时自动删除 pin_wrapped_dek 并强制回退主密码；
  /// JSON 损坏、IO 或 Isolate 异常将独立抛出而不误扣尝试次数。
  Future<VaultSession> unlockWithPin(
    String username,
    String pin, {
    String? serverBase,
  }) =>
      _withPinLock(username, () => _unlockWithPinUnlocked(username, pin, serverBase: serverBase));

  Future<VaultSession> _unlockWithPinUnlocked(
    String username,
    String pin, {
    String? serverBase,
  }) async {
    final metaRaw = await _store.read(_pinWrappedKey(username));
    final devRaw = await _store.read(_pinDeviceKey(username));
    if (metaRaw == null || devRaw == null) {
      throw VaultPinLockedException(appL10n.vaultPinNotEnabled);
    }

    final Map<String, dynamic> meta;
    final Uint8List salt;
    final Uint8List nonce;
    final Uint8List wrapped;
    final KdfParams kdf;
    final Uint8List deviceSecret;
    final int version;
    try {
      final decoded = jsonDecode(metaRaw);
      if (decoded is! Map<String, dynamic>) {
        throw FormatException(appL10n.vaultPinMetaCorrupt);
      }
      meta = decoded;
      version = (meta['version'] as int?) ?? 1;
      salt = Uint8List.fromList(base64Decode(meta['salt'] as String));
      nonce = Uint8List.fromList(base64Decode(meta['nonce'] as String));
      wrapped = Uint8List.fromList(base64Decode(meta['wrapped_dek'] as String));
      kdf = KdfParams.fromJson(meta['kdf_params'] as Map<String, dynamic>);
      deviceSecret = Uint8List.fromList(base64Decode(devRaw));
    } catch (e) {
      debugPrint('PIN 本地元数据读取异常: $e');
      throw FormatException(appL10n.vaultPinDataErrorNoPenalty);
    }

    Uint8List? pinKdfKey;
    Uint8List? wrapKey;
    try {
      pinKdfKey = await _deriveArgon2id(pin, salt, kdf);
      wrapKey = await _hkdfCombine(pinKdfKey, deviceSecret, _pinCombineInfo);
      final aadName = await _resolveVerifiedAadName(
        username,
        meta,
        serverBase: serverBase,
      );
      final aad = _aadFor(aadName, 'pin', version);

      final Uint8List dek;
      try {
        dek = _aesUnwrap(wrapKey, nonce, wrapped, aad: aad);
      } on LibSignalException {
        final currentFails =
            (int.tryParse((await _store.read(_pinFailCountKey(username))) ?? '') ??
                    0) +
                1;
        if (currentFails >= maxPinAttempts) {
          await _disablePinUnlockInternal(username);
          throw const VaultPinLockedException();
        }
        await _store.write(_pinFailCountKey(username), '$currentFails');
        throw VaultWrongPinException(maxPinAttempts - currentFails);
      }

      await _store.delete(_pinFailCountKey(username));
      // 旧版迁移的 PIN 信封成功解包后，立即用当前命名空间重新封装并清除旧 aad_name
      if (aadName != username || version < _currentEnvelopeVersion) {
        try {
          final newNonce = _randomBytes(12);
          final newAad = _aadFor(username, 'pin', _currentEnvelopeVersion);
          final newWrapped = _aesWrap(wrapKey, newNonce, dek, aad: newAad);
          await _store.write(
            _pinWrappedKey(username),
            jsonEncode({
              'version': _currentEnvelopeVersion,
              'kdf': 'argon2id',
              'salt': base64Encode(salt),
              'kdf_params': kdf.toJson(),
              'nonce': base64Encode(newNonce),
              'wrapped_dek': base64Encode(newWrapped),
            }),
          );
          await _cleanupLegacyAadOwnerIfDone(username);
        } catch (e) {
          debugPrint('自动重封装旧版 PIN 信封失败（不影响本次解锁）: $e');
        }
      }
      return await _buildSession(username, dek);
    } finally {
      deviceSecret.fillRange(0, deviceSecret.length, 0);
      pinKdfKey?.fillRange(0, pinKdfKey.length, 0);
      wrapKey?.fillRange(0, wrapKey.length, 0);
    }
  }

  /// 启用硬件绑定生物验证解锁（Android Keystore CryptoObject / iOS Keychain biometryCurrentSet）。
  Future<void> enableBiometricUnlock(
    String username,
    String masterPassword, {
    String? serverBase,
  }) =>
      _withUserLock(_masterLocks, username, () async {
        if (!await _biometrics.isAvailable()) {
          throw VaultBiometricFailedException(
            appL10n.vaultBioUnsupportedPlatform,
          );
        }
        final dek = (await _unwrapDekWithPasswordGuardedMetaUnlocked(
          username,
          masterPassword,
          serverBase: serverBase,
        ))
            .dek;
        try {
          final alias = _bioKeyAlias(username);
          final hwMeta = await _biometrics.wrapDek(
            alias: alias,
            dek: dek,
            reason: appL10n.vaultBioEnableReason,
          );
          await _store.delete(_legacyBioWrapSecretKey(username));
          try {
            await _store.write(
              _bioWrappedKey(username),
              jsonEncode({
                'version': _currentEnvelopeVersion,
                'hardware_bound': true,
                'alias': alias,
                'meta': hwMeta,
              }),
            );
          } catch (_) {
            await _biometrics.deleteKey(alias);
            rethrow;
          }
        } finally {
          dek.fillRange(0, dek.length, 0);
        }
      });

  Future<void> _disableBiometricUnlockInternal(String username) async {
    await _deleteBioHardwareKeys(username);
    await _store.delete(_bioWrappedKey(username));
    await _store.delete(_legacyBioWrapSecretKey(username));
    final prefs = await loadPrefs(username);
    if (prefs.unlockMethod == UnlockMethod.biometric) {
      final fallback = await hasPinUnlock(username)
          ? UnlockMethod.pin
          : UnlockMethod.password;
      await savePrefs(username, prefs.copyWith(unlockMethod: fallback));
    }
  }

  /// 关闭生物验证快捷解锁并删除硬件 Keystore/Keychain 密钥。
  Future<void> disableBiometricUnlock(String username) =>
      _withUserLock(_masterLocks, username, () => _disableBiometricUnlockInternal(username));

  /// 使用硬件绑定生物密钥解锁；系统检测到生物特征变更使密钥失效时自动清除槽位并强制回退主密码。
  /// 全程持有 `_masterLocks` 串行化，防止与改密/禁用生物识别/清库操作并发竞态。
  Future<VaultSession> unlockWithBiometrics(String username) =>
      _withUserLock(_masterLocks, username, () async {
        final metaRaw = await _store.read(_bioWrappedKey(username));
        if (metaRaw == null) {
          throw VaultBiometricFailedException(appL10n.vaultBioNotEnabled);
        }
        if (!await _biometrics.isAvailable()) {
          await _disableBiometricUnlockInternal(username);
          throw VaultBiometricInvalidatedException(
            appL10n.vaultBioUnavailableNow,
          );
        }

        final Map<String, dynamic> meta;
        try {
          final decoded = jsonDecode(metaRaw);
          if (decoded is! Map<String, dynamic> ||
              decoded['hardware_bound'] != true) {
            await _disableBiometricUnlockInternal(username);
            throw VaultBiometricInvalidatedException(
              appL10n.vaultBioLegacyNonHardware,
            );
          }
          meta = decoded;
        } on VaultBiometricInvalidatedException {
          rethrow;
        } catch (_) {
          await _disableBiometricUnlockInternal(username);
          throw VaultBiometricInvalidatedException(
            appL10n.vaultBioMetaCorrupt,
          );
        }

        final alias = (meta['alias'] as String?) ?? _bioKeyAlias(username);
        final hwMeta = (meta['meta'] as Map<String, dynamic>?) ?? const {};
        try {
          final dek = await _biometrics.unwrapDek(
            alias: alias,
            wrappedMeta: hwMeta,
            reason: appL10n.vaultBioUnlockReason,
          );
          try {
            return await _buildSession(username, dek);
          } catch (_) {
            dek.fillRange(0, dek.length, 0);
            rethrow;
          }
        } on VaultBiometricInvalidatedException {
          await _disableBiometricUnlockInternal(username);
          rethrow;
        }
      });

  /// 彻底清除该用户的保险库元数据、硬件生物密钥、快捷解锁槽、偏好与该账号旧版明文密钥。
  /// 统一遵循 `_masterLocks -> _pinLocks` 锁序，杜绝与并发解锁/启停操作交错导致旧槽位残留。
  /// [deleteLegacyGlobalKey] 默认 false，避免多账号场景下误删同设备其他未迁移账号共用的旧版全局 db_key。
  Future<void> wipeVault(
    String username, {
    bool deleteLegacyGlobalKey = false,
  }) =>
      _withUserLock(
        _masterLocks,
        username,
        () => _withPinLock(username, () async {
          _masterFailCount.remove(username);
          _masterLockoutUntil.remove(username);
          _masterFailLoadedUsers.remove(username);
          await _deleteBioHardwareKeys(username);
          await _store.delete(_vaultMetaKey(username));
          await _store.delete(_masterFailStateKey(username));
          await _store.delete(_pinWrappedKey(username));
          await _store.delete(_pinDeviceKey(username));
          await _store.delete(_pinFailCountKey(username));
          await _store.delete(_bioWrappedKey(username));
          await _store.delete(_legacyBioWrapSecretKey(username));
          await _store.delete(_prefsKey(username));
          await _store.delete(_onboardingDoneKey(username));
          await _store.delete(_legacyUserDbKey(username));
          await _store.delete(_legacyAadOwnerKey(username));
          if (deleteLegacyGlobalKey) {
            await _store.delete(_legacyGlobalDbKey);
          }
        }),
      );

  // -------------------------------------------------------------------------
  // 内部密码学原语
  // -------------------------------------------------------------------------

  /// 删除当前命名空间对应及元数据中记录（可能迁移自旧版）的硬件生物密钥。
  Future<void> _deleteBioHardwareKeys(String username) async {
    final aliases = <String>{_bioKeyAlias(username)};
    try {
      final raw = await _store.read(_bioWrappedKey(username));
      if (raw != null) {
        final decoded = jsonDecode(raw);
        final alias = decoded is Map<String, dynamic> ? decoded['alias'] : null;
        if (alias is String && alias.isNotEmpty) aliases.add(alias);
      }
    } catch (_) {}
    for (final a in aliases) {
      await _biometrics.deleteKey(a);
    }
  }

  /// 严格验证旧版迁移的 `aad_name`，拒绝任意跨命名空间伪造覆盖：
  /// 1. 与当前命名空间一致或满足旧格式 `*_rawAadName`；
  /// 2. 提供了 [serverBase] 且密码学哈希 `accountStorageId(serverBase, rawAadName) == username`；
  /// 3. 本机迁移写入的可信锚点 `legacy_aad_owner_<username>` 与 `rawAadName` 精确匹配。
  Future<String> _resolveVerifiedAadName(
    String username,
    Map<String, dynamic> meta, {
    String? serverBase,
  }) async {
    final rawAadName = meta['aad_name'] as String?;
    if (rawAadName == null || rawAadName.isEmpty || rawAadName == username) {
      return username;
    }
    if (!username.startsWith('acct_') && username.endsWith('_$rawAadName')) {
      return rawAadName;
    }
    if (serverBase != null &&
        serverBase.isNotEmpty &&
        accountStorageId(serverBase, rawAadName) == username) {
      return rawAadName;
    }
    final trustedLegacyOwner = await _store.read(_legacyAadOwnerKey(username));
    if (trustedLegacyOwner != null && trustedLegacyOwner == rawAadName) {
      return rawAadName;
    }
    return username;
  }

  Future<void> _cleanupLegacyAadOwnerIfDone(String username) async {
    bool hasLegacyAad(String? raw) {
      if (raw == null || raw.isEmpty) return false;
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) {
          final aad = decoded['aad_name'];
          return aad is String && aad.isNotEmpty && aad != username;
        }
      } catch (_) {}
      return false;
    }

    final vaultRaw = await _store.read(_vaultMetaKey(username));
    final pinRaw = await _store.read(_pinWrappedKey(username));
    if (!hasLegacyAad(vaultRaw) && !hasLegacyAad(pinRaw)) {
      await _store.delete(_legacyAadOwnerKey(username));
    }
  }

  static Uint8List _aadFor(String username, String slot, int version) {
    if (version < 2) return Uint8List(0);
    return Uint8List.fromList(utf8.encode('e2ee/vault/v$version/$username/$slot'));
  }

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
      final aad = _aadFor(username, 'vault', _currentEnvelopeVersion);
      final wrapped = _aesWrap(kek, nonce, dek, aad: aad);
      await _store.write(
        _vaultMetaKey(username),
        jsonEncode({
          'version': _currentEnvelopeVersion,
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

  Future<({Uint8List dek, bool needsRewrap})> _unwrapDekWithPasswordMeta(
    String username,
    String password, {
    String? serverBase,
  }) async {
    final raw = await _store.read(_vaultMetaKey(username));
    if (raw == null) {
      throw VaultWrongPasswordException(appL10n.vaultNotInitialized);
    }
    final Map<String, dynamic> meta;
    final int version;
    final Uint8List salt;
    final Uint8List nonce;
    final Uint8List wrapped;
    final KdfParams kdf;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        throw FormatException(appL10n.vaultMetaCorrupt);
      }
      meta = decoded;
      version = (meta['version'] as int?) ?? 1;
      salt = Uint8List.fromList(base64Decode(meta['salt'] as String));
      nonce = Uint8List.fromList(base64Decode(meta['nonce'] as String));
      wrapped =
          Uint8List.fromList(base64Decode(meta['wrapped_dek'] as String));
      kdf = KdfParams.fromJson(meta['kdf_params'] as Map<String, dynamic>);
    } catch (e) {
      debugPrint('本地保险库元数据读取异常: $e');
      throw FormatException(appL10n.vaultDataCorruptReset);
    }

    final kek = await _deriveArgon2id(password, salt, kdf);
    try {
      final aadName = await _resolveVerifiedAadName(
        username,
        meta,
        serverBase: serverBase,
      );
      final aad = _aadFor(aadName, 'vault', version);
      final dek = _aesUnwrap(kek, nonce, wrapped, aad: aad);
      final needsRewrap =
          aadName != username || version < _currentEnvelopeVersion;
      return (dek: dek, needsRewrap: needsRewrap);
    } on LibSignalException {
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
    try {
      return await Isolate.run(() async {
        try {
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
        } finally {
          secretBytes.fillRange(0, secretBytes.length, 0);
        }
      });
    } finally {
      secretBytes.fillRange(0, secretBytes.length, 0);
    }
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

  static Uint8List _aesWrap(
    Uint8List key,
    Uint8List nonce,
    Uint8List plain, {
    Uint8List? aad,
  }) {
    final cipher = Aes256GcmSiv(key: key);
    return cipher.encrypt(
      plaintext: plain,
      nonce: nonce,
      associatedData: aad ?? Uint8List(0),
    );
  }

  static Uint8List _aesUnwrap(
    Uint8List key,
    Uint8List nonce,
    Uint8List ct, {
    Uint8List? aad,
  }) {
    final cipher = Aes256GcmSiv(key: key);
    return cipher.decrypt(
      ciphertext: ct,
      nonce: nonce,
      associatedData: aad ?? Uint8List(0),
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
