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

  static String legacySignalOwnerKey(String username) =>
      'legacy_signal_owner_$username';

  /// 解锁前调用（幂等）：原样搬迁无需密钥即可移动的条目，Signal 密钥待解锁后再重加密迁移。
  static Future<void> adoptLegacyIfNeeded({
    required String username,
    required String storageId,
  }) async {
    if (username.isEmpty || username == storageId) return;
    try {
      if (await _storage.containsKey(key: 'vault_meta_$storageId') ||
          await _storage.containsKey(key: 'db_key_$storageId')) {
        return;
      }
      final all = await _storage.readAll();
      final hasLegacyVault = all.containsKey('vault_meta_$username');
      final hasLegacyDbKey = all.containsKey('db_key_$username');
      final signalPrefix = '$username/';
      final hasLegacySignal = all.keys.any((k) => k.startsWith(signalPrefix));
      final hasLegacyDbFile = await ChatDatabase.databaseExists(username);
      if (!hasLegacyVault &&
          !hasLegacyDbKey &&
          !hasLegacySignal &&
          !hasLegacyDbFile) {
        return;
      }

      // 保险库与 PIN 信封的 AAD 绑定了旧用户名，记录 aad_name 以便继续正常解包；
      // 下次修改主密码 / 重设 PIN 时会以新的存储 ID 重新封装。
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
        await _storage.write(key: newKey, value: value);
        await _storage.delete(key: oldKey);
      }

      Future<void> moveRaw(String oldKey, String newKey) async {
        final raw = all[oldKey];
        if (raw == null) return;
        await _storage.write(key: newKey, value: raw);
        await _storage.delete(key: oldKey);
      }

      await moveEnvelope('vault_meta_$username', 'vault_meta_$storageId');
      await moveEnvelope('pin_wrapped_dek_$username', 'pin_wrapped_dek_$storageId');
      await moveRaw('pin_device_key_$username', 'pin_device_key_$storageId');
      await moveRaw('pin_fail_count_$username', 'pin_fail_count_$storageId');
      await moveRaw('master_fail_state_$username', 'master_fail_state_$storageId');
      // 生物解锁元数据内已记录硬件密钥别名，可直接搬迁
      await moveRaw('bio_wrapped_dek_$username', 'bio_wrapped_dek_$storageId');
      await _storage.delete(key: 'bio_wrap_secret_$username');
      await moveRaw('vault_prefs_$username', 'vault_prefs_$storageId');
      await moveRaw('onboarding_done_$username', 'onboarding_done_$storageId');
      await moveRaw('db_key_$username', 'db_key_$storageId');

      if (hasLegacyDbFile) {
        await ChatDatabase.renameDatabaseFiles(username, storageId);
      }
      if (hasLegacySignal &&
          !all.containsKey(legacySignalOwnerKey(username))) {
        await _storage.write(
          key: legacySignalOwnerKey(username),
          value: storageId,
        );
      }
    } catch (e) {
      debugPrint('迁移旧版本地账号数据失败: $e');
    }
  }
}
