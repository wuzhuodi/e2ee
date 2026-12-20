import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:libsignal/libsignal.dart';

/// 基于 flutter_secure_storage 的加密持久化 store。
///
/// 所有密钥材料（身份钥、会话状态、预钥）都存入平台安全存储：
/// - Android：Keystore 加密（RSA OAEP 包裹 AES-GCM）
/// - iOS：Keychain
///
/// ⚠ 注意：secure_storage 不提供跨条目的原子性，也无法枚举时保证顺序，
/// 这里满足「密钥加密存储」的目标；生产级还需在调用点做 per-address 加解密串行化
/// （见 store 接口文档的 durability 要求）。
class _Secure {
  static const _storage = FlutterSecureStorage();
  static Future<String?> get(String key) => _storage.read(key: key);
  static Future<void> set(String key, String value) =>
      _storage.write(key: key, value: value);
  static Future<void> remove(String key) => _storage.delete(key: key);
  static Future<bool> contains(String key) => _storage.containsKey(key: key);
  static Future<Map<String, String>> readAll() => _storage.readAll();
}

// ---------------------------------------------------------------------------
// SessionStore
// ---------------------------------------------------------------------------
class SecSessionStore implements SessionStore {
  SecSessionStore(this._user);
  final String _user;

  String _key(ProtocolAddress a) => '$_user/session/${a.name()}:${a.deviceId()}';

  @override
  Future<SessionRecord?> loadSession(ProtocolAddress address) async {
    final s = await _Secure.get(_key(address));
    return s == null ? null : SessionRecord.deserialize(bytes: base64Decode(s));
  }

  @override
  Future<void> storeSession(ProtocolAddress address, SessionRecord record) async {
    await _Secure.set(_key(address), base64Encode(record.serialize()));
  }

  @override
  Future<bool> containsSession(ProtocolAddress address) async =>
      _Secure.contains(_key(address));

  @override
  Future<void> deleteSession(ProtocolAddress address) async {
    await _Secure.remove(_key(address));
  }

  @override
  Future<void> deleteAllSessions(String name) async {
    final all = await _Secure.readAll();
    final prefix = '$_user/session/$name:';
    for (final k in all.keys.where((k) => k.startsWith(prefix)).toList()) {
      await _Secure.remove(k);
    }
  }

  @override
  Future<List<int>> getSubDeviceSessions(String name) async {
    final all = await _Secure.readAll();
    final prefix = '$_user/session/$name:';
    return all.keys
        .where((k) => k.startsWith(prefix))
        .map((k) => int.parse(k.substring(prefix.length)))
        .toList();
  }
}

// ---------------------------------------------------------------------------
// IdentityKeyStore
// ---------------------------------------------------------------------------
class SecIdentityKeyStore implements IdentityKeyStore {
  SecIdentityKeyStore(this._user);
  final String _user;

  String get _idKey => '$_user/identity';
  String get _regKey => '$_user/reg_id';
  String get _bundleMetaKey => '$_user/bundle_meta';
  String _remoteKey(ProtocolAddress a) => '$_user/identity_remote/${a.name()}';

  Future<Map<String, dynamic>?> loadBundleMeta() async {
    final s = await _Secure.get(_bundleMetaKey);
    if (s == null) return null;
    try {
      final decoded = jsonDecode(s);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> saveBundleMeta(Map<String, dynamic> meta) async {
    await _Secure.set(_bundleMetaKey, jsonEncode(meta));
  }

  /// 首次生成身份钥后调用。
  Future<void> initIdentity(IdentityKeyPair identity, int regId) async {
    await _Secure.set(_idKey, base64Encode(identity.serialize()));
    await _Secure.set(_regKey, '$regId');
  }

  /// 尝试加载已持久化的身份钥，无则返回 null。
  Future<IdentityKeyPair?> tryLoadIdentity() async {
    final s = await _Secure.get(_idKey);
    return s == null ? null : IdentityKeyPair.deserialize(bytes: base64Decode(s));
  }

  @override
  Future<IdentityKeyPair> getIdentityKeyPair() async {
    final id = await tryLoadIdentity();
    if (id == null) throw StateError('身份密钥未初始化');
    return id;
  }

  @override
  Future<int> getLocalRegistrationId() async {
    final s = await _Secure.get(_regKey);
    return s == null ? 0 : int.parse(s);
  }

  @override
  Future<bool> saveIdentity(ProtocolAddress address, PublicKey identityKey) async {
    final key = _remoteKey(address);
    final enc = base64Encode(identityKey.serialize());
    final existing = await _Secure.get(key);
    if (existing == null || existing != enc) {
      await _Secure.set(key, enc);
      return true;
    }
    return false;
  }

  @override
  Future<PublicKey?> getIdentity(ProtocolAddress address) async {
    final s = await _Secure.get(_remoteKey(address));
    return s == null ? null : PublicKey.deserialize(bytes: base64Decode(s));
  }

  @override
  Future<bool> isTrustedIdentity(
    ProtocolAddress address,
    PublicKey identityKey,
    Direction direction,
  ) async {
    final existing = await getIdentity(address);
    if (existing == null) return true; // 信任首次使用（TOFU）
    return existing.equals(other: identityKey);
  }
}

// ---------------------------------------------------------------------------
// PreKeyStore（一次性预钥）
// ---------------------------------------------------------------------------
class SecPreKeyStore implements PreKeyStore {
  SecPreKeyStore(this._user);
  final String _user;

  String _key(int id) => '$_user/prekey/$id';

  @override
  Future<PreKeyRecord?> loadPreKey(int preKeyId) async {
    final s = await _Secure.get(_key(preKeyId));
    return s == null ? null : PreKeyRecord.deserialize(bytes: base64Decode(s));
  }

  @override
  Future<void> storePreKey(int preKeyId, PreKeyRecord record) async {
    await _Secure.set(_key(preKeyId), base64Encode(record.serialize()));
  }

  @override
  Future<bool> containsPreKey(int preKeyId) async =>
      _Secure.contains(_key(preKeyId));

  @override
  Future<void> removePreKey(int preKeyId) async {
    await _Secure.remove(_key(preKeyId));
  }

  @override
  Future<List<int>> getAllPreKeyIds() async {
    final all = await _Secure.readAll();
    final prefix = '$_user/prekey/';
    return all.keys
        .where((k) => k.startsWith(prefix))
        .map((k) => int.parse(k.substring(prefix.length)))
        .toList();
  }
}

// ---------------------------------------------------------------------------
// SignedPreKeyStore（签名预钥）
// ---------------------------------------------------------------------------
class SecSignedPreKeyStore implements SignedPreKeyStore {
  SecSignedPreKeyStore(this._user);
  final String _user;

  String _key(int id) => '$_user/signed_prekey/$id';

  @override
  Future<SignedPreKeyRecord?> loadSignedPreKey(int signedPreKeyId) async {
    final s = await _Secure.get(_key(signedPreKeyId));
    return s == null
        ? null
        : SignedPreKeyRecord.deserialize(bytes: base64Decode(s));
  }

  @override
  Future<void> storeSignedPreKey(int signedPreKeyId, SignedPreKeyRecord record) async {
    await _Secure.set(_key(signedPreKeyId), base64Encode(record.serialize()));
  }

  @override
  Future<bool> containsSignedPreKey(int signedPreKeyId) async =>
      _Secure.contains(_key(signedPreKeyId));

  @override
  Future<void> removeSignedPreKey(int signedPreKeyId) async {
    await _Secure.remove(_key(signedPreKeyId));
  }

  @override
  Future<List<int>> getAllSignedPreKeyIds() async {
    final all = await _Secure.readAll();
    final prefix = '$_user/signed_prekey/';
    return all.keys
        .where((k) => k.startsWith(prefix))
        .map((k) => int.parse(k.substring(prefix.length)))
        .toList();
  }
}

// ---------------------------------------------------------------------------
// KyberPreKeyStore（后量子预钥）
// ---------------------------------------------------------------------------
class SecKyberPreKeyStore implements KyberPreKeyStore {
  SecKyberPreKeyStore(this._user);
  final String _user;

  String _key(int id) => '$_user/kyber/$id';
  String _usedKey(int kyberId, int signedId, PublicKey baseKey) =>
      '$_user/kyber_used/$kyberId/$signedId/${base64Encode(baseKey.serialize())}';

  @override
  Future<KyberPreKeyRecord?> loadKyberPreKey(int kyberPreKeyId) async {
    final s = await _Secure.get(_key(kyberPreKeyId));
    return s == null
        ? null
        : KyberPreKeyRecord.deserialize(bytes: base64Decode(s));
  }

  @override
  Future<void> storeKyberPreKey(int kyberPreKeyId, KyberPreKeyRecord record) async {
    await _Secure.set(_key(kyberPreKeyId), base64Encode(record.serialize()));
  }

  @override
  Future<bool> containsKyberPreKey(int kyberPreKeyId) async =>
      _Secure.contains(_key(kyberPreKeyId));

  @override
  Future<bool> markKyberPreKeyUsed(
    int kyberPreKeyId,
    int signedPreKeyId,
    PublicKey baseKey,
  ) async {
    final key = _usedKey(kyberPreKeyId, signedPreKeyId, baseKey);
    if (await _Secure.contains(key)) return false;
    await _Secure.set(key, '1');
    return true;
  }

  @override
  Future<void> removeKyberPreKey(int kyberPreKeyId) async {
    await _Secure.remove(_key(kyberPreKeyId));
  }

  @override
  Future<List<int>> getAllKyberPreKeyIds() async {
    final all = await _Secure.readAll();
    final prefix = '$_user/kyber/';
    return all.keys
        .where((k) => k.startsWith(prefix))
        .map((k) => int.parse(k.substring(prefix.length)))
        .toList();
  }
}
