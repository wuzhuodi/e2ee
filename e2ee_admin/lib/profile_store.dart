import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'models.dart';

/// 管理已保存的服务器连接配置、TOFU 主机指纹与可选记住的凭据（存入 Windows 凭据管理器）。
class ProfileStore {
  static const _profilesKey = 'admin_server_profiles_v1';
  static const _lastProfileIdKey = 'admin_last_profile_id_v1';
  static const _knownHostsKey = 'admin_known_hosts_v1';
  static const _secureStorage = FlutterSecureStorage();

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
      return await _secureStorage.read(key: _secretKey(profileId));
    } catch (_) {
      return null;
    }
  }

  Future<void> writeRememberedSecret(String profileId, String? secret) async {
    try {
      if (secret == null || secret.isEmpty) {
        await _secureStorage.delete(key: _secretKey(profileId));
      } else {
        await _secureStorage.write(key: _secretKey(profileId), value: secret);
      }
    } catch (_) {}
  }

  Future<void> deleteRememberedSecret(String profileId) async {
    try {
      await _secureStorage.delete(key: _secretKey(profileId));
    } catch (_) {}
  }

  Future<Map<String, String>> loadKnownHosts() async {
    // S-18: 优先从 Windows 凭据管理器（FlutterSecureStorage）读取 known_hosts，防低权限进程篡改
    String? raw;
    try {
      raw = await _secureStorage.read(key: _knownHostsKey);
    } catch (_) {}

    if (raw == null || raw.isEmpty) {
      // 平滑迁移旧版 SharedPreferences 中的 known_hosts
      final prefs = await SharedPreferences.getInstance();
      final legacy = prefs.getString(_knownHostsKey);
      if (legacy == null || legacy.isEmpty) return {};
      raw = legacy;
      try {
        await _secureStorage.write(key: _knownHostsKey, value: legacy);
        await prefs.remove(_knownHostsKey);
      } catch (_) {}
    }

    try {
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      return decoded.map((k, v) => MapEntry(k, v.toString()));
    } catch (_) {
      return {};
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
      await _secureStorage.write(key: _knownHostsKey, value: encoded);
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_knownHostsKey);
    } catch (_) {
      // 安全存储不可用时降级持久化（仅测试或受限环境）
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_knownHostsKey, encoded);
    }
  }
}
