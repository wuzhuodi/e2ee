import 'dart:convert';

import 'package:cryptography/dart.dart' as crypto_dart;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import 'db.dart';

/// 规范化服务器地址：协议与主机名小写、补全默认端口、去掉末尾斜杠，
/// 保证 `HTTP://Host:80/`、`http://host` 等写法映射到同一服务器。
String normalizeServerBase(String base) {
  final raw = base.trim();
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.host.isEmpty) {
    return raw.toLowerCase().replaceAll(RegExp(r'/+$'), '');
  }
  final scheme = uri.scheme.toLowerCase();
  final host = uri.host.toLowerCase();
  final path = uri.path.replaceAll(RegExp(r'/+$'), '');
  return '$scheme://$host:${uri.port}$path';
}

/// 计算「服务器 + 用户名」维度的本地存储命名空间 ID。
///
/// 本地保险库元数据、PIN/生物解锁槽、Signal 身份钥与会话、聊天数据库文件全部以此 ID 隔离，
/// 不同服务器上的同名账号会得到完全独立的 DEK、Signal 身份钥与数据库，互不覆盖、互不可解。
String accountStorageId(String base, String username) {
  final input = utf8.encode(
    'e2ee/account-storage/v1\n${normalizeServerBase(base)}\n$username',
  );
  final digest = const crypto_dart.DartSha256().hashSync(input).bytes;
  final buf = StringBuffer('acct_');
  for (final b in digest.take(16)) {
    buf.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return buf.toString();
}

/// 旧版（仅以用户名作为本地命名空间）数据的一次性迁移。
///
/// 旧版本不区分服务器，同一用户名的本地数据只可能属于一个服务器；
/// 首个以该用户名登录的「服务器 + 用户名」账号会接管旧数据，此后旧键被删除，
/// 其他服务器上的同名账号将生成全新的独立密钥。
class AccountStorageMigrator {
  AccountStorageMigrator._();

  static const _storage = FlutterSecureStorage();
  static final Map<String, Future<void>> _inFlight = {};

  static String legacySignalOwnerKey(String username) =>
      'legacy_signal_owner_$username';

  /// 记录由本机旧版迁移明确授权给 [storageId] 的原明文用户名，作为 AAD 兼容校验的可信本地锚点。
  static String legacyAadOwnerKey(String storageId) =>
      'legacy_aad_owner_$storageId';

  /// 独立迁移完成标记：仅当所有旧键、数据库文件与 Signal 归属均迁移完成后才写入。
  static String legacyMigrationDoneKey(String storageId) =>
      'legacy_migration_done_$storageId';

  /// 解锁前调用（幂等且并发串行）：原样搬迁无需密钥即可移动的条目，Signal 密钥待解锁后再重加密迁移。
  static Future<void> adoptLegacyIfNeeded({
    required String username,
    required String storageId,
    @visibleForTesting Map<String, String>? debugMemoryStore,
    @visibleForTesting bool? debugHasLegacyDbFile,
    @visibleForTesting
    Future<void> Function(String fromId, String toId)? debugRenameDb,
  }) {
    if (username.isEmpty || username == storageId) {
      return Future<void>.value();
    }
    final existing = _inFlight[storageId];
    if (existing != null && debugMemoryStore == null) {
      return existing;
    }
    final fut = _adoptLegacyImpl(
      username: username,
      storageId: storageId,
      debugMemoryStore: debugMemoryStore,
      debugHasLegacyDbFile: debugHasLegacyDbFile,
      debugRenameDb: debugRenameDb,
    );
    if (debugMemoryStore == null) {
      _inFlight[storageId] = fut;
      fut.whenComplete(() {
        if (identical(_inFlight[storageId], fut)) {
          _inFlight.remove(storageId);
        }
      });
    }
    return fut;
  }

  static Future<void> _adoptLegacyImpl({
    required String username,
    required String storageId,
    Map<String, String>? debugMemoryStore,
    bool? debugHasLegacyDbFile,
    Future<void> Function(String fromId, String toId)? debugRenameDb,
  }) async {
    Future<bool> containsKey(String key) async {
      if (debugMemoryStore != null) return debugMemoryStore.containsKey(key);
      return _storage.containsKey(key: key);
    }

    Future<Map<String, String>> readAll() async {
      if (debugMemoryStore != null) return Map<String, String>.from(debugMemoryStore);
      return _storage.readAll();
    }

    Future<void> writeKey(String key, String value) async {
      if (debugMemoryStore != null) {
        debugMemoryStore[key] = value;
        return;
      }
      await _storage.write(key: key, value: value);
    }

    Future<void> deleteKey(String key) async {
      if (debugMemoryStore != null) {
        debugMemoryStore.remove(key);
        return;
      }
      await _storage.delete(key: key);
    }

    try {
      if (await containsKey(legacyMigrationDoneKey(storageId))) {
        return;
      }
      final all = await readAll();
      final hasLegacyVault = all.containsKey('vault_meta_$username');
      final hasLegacyDbKey = all.containsKey('db_key_$username');
      final hasLegacyAuxKeys = all.containsKey('pin_wrapped_dek_$username') ||
          all.containsKey('pin_device_key_$username') ||
          all.containsKey('pin_fail_count_$username') ||
          all.containsKey('master_fail_state_$username') ||
          all.containsKey('bio_wrapped_dek_$username') ||
          all.containsKey('bio_wrap_secret_$username') ||
          all.containsKey('vault_prefs_$username') ||
          all.containsKey('onboarding_done_$username');
      final signalPrefix = '$username/';
      final hasLegacySignal = all.keys.any((k) => k.startsWith(signalPrefix)) &&
          !all.containsKey(legacySignalOwnerKey(username));
      final hasLegacyDbFile = debugHasLegacyDbFile ??
          await ChatDatabase.databaseExists(username);
      final hasAnyLegacy = hasLegacyVault ||
          hasLegacyDbKey ||
          hasLegacyAuxKeys ||
          hasLegacySignal ||
          hasLegacyDbFile;
      final alreadyHasTargetVault = all.containsKey('vault_meta_$storageId') ||
          all.containsKey('db_key_$storageId');
      if (!hasAnyLegacy) {
        if (alreadyHasTargetVault) {
          await writeKey(legacyMigrationDoneKey(storageId), '1');
        }
        return;
      }
      // 若新槽位已存在且旧 vault_meta 仍健在，说明是另一台服务器上的同名新账号，不得覆盖已有新槽位
      if (alreadyHasTargetVault && hasLegacyVault) {
        return;
      }

      // 先落盘可信的本地 AAD 归属锚点，确保即便迁移中途中断，已搬迁的保险库/PIN 信封仍可完成安全解包。
      if (hasLegacyVault || all.containsKey('pin_wrapped_dek_$username')) {
        await writeKey(legacyAadOwnerKey(storageId), username);
      }

      // 保险库与 PIN 信封的 AAD 绑定了旧用户名，记录 aad_name 以便继续正常解包；
      // 首次成功解锁后将立即以新的存储 ID 重新封装并移除该旧字段。
      Future<void> moveEnvelope(String oldKey, String newKey) async {
        final raw = all[oldKey];
        if (raw == null) return;
        var value = raw;
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            decoded['aad_name'] = decoded['aad_name'] ?? username;
            value = jsonEncode(decoded);
          }
        } catch (_) {}
        await writeKey(newKey, value);
        await deleteKey(oldKey);
      }

      Future<void> moveRaw(String oldKey, String newKey) async {
        final raw = all[oldKey];
        if (raw == null) return;
        await writeKey(newKey, raw);
        await deleteKey(oldKey);
      }

      // 先迁移所有附属槽位、数据库文件与 Signal 归属，最后再提交 vault_meta_ / db_key_ 与完成标记，
      // 保证中途崩溃重启时能够无损续迁而不永久跳过数据库重命名与快捷解锁配置。
      await moveEnvelope('pin_wrapped_dek_$username', 'pin_wrapped_dek_$storageId');
      await moveRaw('pin_device_key_$username', 'pin_device_key_$storageId');
      await moveRaw('pin_fail_count_$username', 'pin_fail_count_$storageId');
      await moveRaw('master_fail_state_$username', 'master_fail_state_$storageId');
      // 生物解锁元数据内已记录硬件密钥别名，可直接搬迁
      await moveRaw('bio_wrapped_dek_$username', 'bio_wrapped_dek_$storageId');
      if (all.containsKey('bio_wrap_secret_$username')) {
        await deleteKey('bio_wrap_secret_$username');
      }
      await moveRaw('vault_prefs_$username', 'vault_prefs_$storageId');
      await moveRaw('onboarding_done_$username', 'onboarding_done_$storageId');

      if (hasLegacyDbFile) {
        if (debugRenameDb != null) {
          await debugRenameDb(username, storageId);
        } else {
          await ChatDatabase.renameDatabaseFiles(username, storageId);
        }
      }
      if (hasLegacySignal) {
        await writeKey(legacySignalOwnerKey(username), storageId);
      }

      await moveEnvelope('vault_meta_$username', 'vault_meta_$storageId');
      await moveRaw('db_key_$username', 'db_key_$storageId');
      await writeKey(legacyMigrationDoneKey(storageId), '1');
    } catch (e) {
      debugPrint('迁移旧版本地账号数据失败: $e');
    }
  }
}
