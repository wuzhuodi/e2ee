import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'error_utils.dart';
import 'l10n/app_locale.dart';
import 'models.dart';

/// 可注入的安全键值存储抽象（生产环境使用 Windows 凭据管理器，单元测试可注入内存桩或故障桩）。
abstract class AdminSecretStorage {
  Future<String?> read(String key);
  Future<void> write(String key, String value);
  Future<void> delete(String key);
}

class SecureAdminSecretStorage implements AdminSecretStorage {
  const SecureAdminSecretStorage();

  static const _storage = FlutterSecureStorage();

  @override
  Future<String?> read(String key) => _storage.read(key: key);

  @override
  Future<void> write(String key, String value) =>
      _storage.write(key: key, value: value);

  @override
  Future<void> delete(String key) => _storage.delete(key: key);
}

/// 管理已保存的服务器连接配置、TOFU 主机指纹与可选记住的凭据（存入 Windows 凭据管理器）。
class ProfileStore {
  ProfileStore({AdminSecretStorage? secretStorage})
      : _secureStorage = secretStorage ?? const SecureAdminSecretStorage();

  static const _profilesKey = 'admin_server_profiles_v1';
  static const _lastProfileIdKey = 'admin_last_profile_id_v1';
  static const _knownHostsKey = 'admin_known_hosts_v1';

  final AdminSecretStorage _secureStorage;

  static String _secretKey(String profileId) => 'admin_ssh_secret_$profileId';

  Future<List<ServerProfile>> loadProfiles() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_profilesKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .map((e) => ServerProfile.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveProfiles(List<ServerProfile> profiles) async {
    final prefs = await SharedPreferences.getInstance();
    final encoded = jsonEncode(profiles.map((p) => p.toJson()).toList());
    await prefs.setString(_profilesKey, encoded);
  }

  Future<String?> loadLastProfileId() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_lastProfileIdKey);
  }

  Future<void> saveLastProfileId(String? id) async {
    final prefs = await SharedPreferences.getInstance();
    if (id == null || id.isEmpty) {
      await prefs.remove(_lastProfileIdKey);
    } else {
      await prefs.setString(_lastProfileIdKey, id);
    }
  }

  Future<String?> readRememberedSecret(String profileId) async {
    try {
      return await _secureStorage.read(_secretKey(profileId));
    } catch (e) {
      throw AdminOperationException(appL10n.errReadSecretFailed('$e'));
    }
  }

  Future<void> writeRememberedSecret(String profileId, String? secret) async {
    try {
      if (secret == null || secret.isEmpty) {
        await _secureStorage.delete(_secretKey(profileId));
      } else {
        await _secureStorage.write(_secretKey(profileId), secret);
      }
    } catch (e) {
      throw AdminOperationException(appL10n.errWriteSecretFailed('$e'));
    }
  }

  Future<void> deleteRememberedSecret(String profileId) async {
    try {
      await _secureStorage.delete(_secretKey(profileId));
    } catch (e) {
      throw AdminOperationException(appL10n.errDeleteSecretFailed('$e'));
    }
  }

  Future<Map<String, String>> loadKnownHosts() async {
    // S-18: 仅从 Windows 凭据管理器（FlutterSecureStorage）读取 known_hosts，防低权限进程篡改
    String? raw;
    try {
      raw = await _secureStorage.read(_knownHostsKey);
    } catch (e) {
      throw AdminOperationException(appL10n.errLoadKnownHostsFailed('$e'));
    }

    if (raw == null || raw.isEmpty) {
      // 平滑迁移旧版 SharedPreferences 中的 known_hosts 到安全存储
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString(_knownHostsKey);
      if (legacy == null || legacy.isEmpty) return {};
      raw = legacy;
      try {
        await _secureStorage.write(_knownHostsKey, legacy);
        await prefs.remove(_knownHostsKey);
      } catch (e) {
        throw AdminOperationException(
          appL10n.errMigrateKnownHostsFailed('$e'),
        );
      }
    }

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        throw FormatException(appL10n.errKnownHostsNotObject);
      }
      return decoded.map((k, v) => MapEntry(k, v.toString()));
    } catch (e) {
      // 严禁在指纹列表损坏时静默降级返回空表（避免回退首次 TOFU 信任），明确提示管理员排查
      throw AdminOperationException(
        appL10n.errKnownHostsCorrupted('$e'),
      );
    }
  }

  Future<void> trustHostKey({
    required String hostPortKey,
    required String keyType,
    required String fingerprint,
  }) async {
    final map = await loadKnownHosts();
    map[hostPortKey] = '$keyType|$fingerprint';
    final encoded = jsonEncode(map);
    try {
      await _secureStorage.write(_knownHostsKey, encoded);
    } catch (e) {
      // 严禁静默降级写入明文 SharedPreferences，避免 SSH 主机指纹锚点被低权限进程篡改
      throw AdminOperationException(
        appL10n.errSaveKnownHostsFailed('$e'),
      );
    }
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_knownHostsKey);
  }
}
