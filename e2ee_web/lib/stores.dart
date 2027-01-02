import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:cryptography/dart.dart' as crypto_dart;
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:libsignal/libsignal.dart';

import 'l10n/app_locale.dart';

/// Signal 密钥存储层应用级加密钥匙环：仅在 Vault 解锁期间驻留内存，锁定时清零。
class SignalStoreKeyRing {
  SignalStoreKeyRing._();

  static Uint8List? _keyBytes;
  static Aes256GcmSiv? _cipher;

  static bool get isUnlocked => _cipher != null;
  static void setKey(Uint8List signalSubkey) {
    clearKey();
    final copy = Uint8List.fromList(signalSubkey);
    _keyBytes = copy;
    _cipher = Aes256GcmSiv(key: copy);
  }

  /// 锁定并显式清零内存中的 signal_subkey。
  static void clearKey() {
    final k = _keyBytes;
    if (k != null) {
      k.fillRange(0, k.length, 0);
    }
    _keyBytes = null;
    _cipher = null;
  }

  static Aes256GcmSiv _requireCipher() {
    final c = _cipher;
    if (c == null) {
      throw StateError(appL10n.errSignalVaultLocked);
    }
    return c;
  }

  static const String _prefixV2 = 'enc2:';

  static Uint8List _aadForKey(String storageKey) =>
      Uint8List.fromList(utf8.encode('e2ee/signal/v2/$storageKey'));

  static String encryptValue(String plaintext, {String storageKey = ''}) {
    final cipher = _requireCipher();
    final r = Random.secure();
    final nonce = Uint8List.fromList(List.generate(12, (_) => r.nextInt(256)));
    final ct = cipher.encrypt(
      plaintext: Uint8List.fromList(utf8.encode(plaintext)),
      nonce: nonce,
      associatedData: _aadForKey(storageKey),
    );
    final out = Uint8List(12 + ct.length)
      ..setRange(0, 12, nonce)
      ..setRange(12, 12 + ct.length, ct);
    return '$_prefixV2${base64Encode(out)}';
  }

  static String decryptValue(String stored, {String storageKey = ''}) {
    final cipher = _requireCipher();
    if (stored.startsWith(_prefixV2)) {
      final raw = base64Decode(stored.substring(_prefixV2.length));
      if (raw.length < 28) {
        throw FormatException(appL10n.errSignalCiphertextInvalid);
      }
      final nonce = Uint8List.fromList(raw.sublist(0, 12));
      final ct = Uint8List.fromList(raw.sublist(12));
      final pt = cipher.decrypt(
        ciphertext: ct,
        nonce: nonce,
        associatedData: _aadForKey(storageKey),
      );
      return utf8.decode(pt);
    }
    throw FormatException(appL10n.errSignalUnknownFormat);
  }
}

/// 基于 flutter_secure_storage + 应用层 Aes256GcmSiv(signal_subkey, AAD=storageKey) 的双层加密 store。
class _Secure {
  static const _storage = FlutterSecureStorage();

  static Future<String?> get(String key) async {
    SignalStoreKeyRing._requireCipher();
    final raw = await _storage.read(key: key);
    if (raw == null) return null;
    return SignalStoreKeyRing.decryptValue(raw, storageKey: key);
  }

  static Future<void> set(String key, String value) async {
    final encrypted = SignalStoreKeyRing.encryptValue(value, storageKey: key);
    await _storage.write(key: key, value: encrypted);
  }

  static Future<void> remove(String key) => _storage.delete(key: key);

  static Future<bool> contains(String key) => _storage.containsKey(key: key);

  static Future<Map<String, String>> readAllRaw() => _storage.readAll();
}

/// 物理删除指定用户在 FlutterSecureStorage 中的全部 Signal 密钥材料。
Future<void> wipeUserKeys(String username) async {
  final all = await _Secure.readAllRaw();
  final prefix = '$username/';
  for (final k in all.keys.where((k) => k.startsWith(prefix)).toList()) {
    await _Secure.remove(k);
  }
}

// ---------------------------------------------------------------------------
// SessionStore
// ---------------------------------------------------------------------------
class SecSessionStore implements SessionStore {
  SecSessionStore(this._user);
  final String _user;

  String _key(ProtocolAddress a) =>
      '$_user/session/${a.name()}:${a.deviceId()}';

  @override
  Future<SessionRecord?> loadSession(ProtocolAddress address) async {
    final s = await _Secure.get(_key(address));
    return s == null ? null : SessionRecord.deserialize(bytes: base64Decode(s));
  }

  @override
  Future<void> storeSession(
    ProtocolAddress address,
    SessionRecord record,
  ) async {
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
    final all = await _Secure.readAllRaw();
    final prefix = '$_user/session/$name:';
    for (final k in all.keys.where((k) => k.startsWith(prefix)).toList()) {
      await _Secure.remove(k);
    }
  }

  @override
  Future<List<int>> getSubDeviceSessions(String name) async {
    final all = await _Secure.readAllRaw();
    final prefix = '$_user/session/$name:';
    return all.keys
        .where((k) => k.startsWith(prefix))
        .map((k) => int.tryParse(k.substring(prefix.length)))
        .whereType<int>()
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
    return s == null
        ? null
        : IdentityKeyPair.deserialize(bytes: base64Decode(s));
  }

  @override
  Future<IdentityKeyPair> getIdentityKeyPair() async {
    final id = await tryLoadIdentity();
    if (id == null) throw StateError(appL10n.errSignalIdentityNotInit);
    return id;
  }

  @override
  Future<int> getLocalRegistrationId() async {
    final s = await _Secure.get(_regKey);
    return s == null ? 0 : (int.tryParse(s) ?? 0);
  }

  @override
  Future<bool> saveIdentity(
    ProtocolAddress address,
    PublicKey identityKey,
  ) async {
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
    final all = await _Secure.readAllRaw();
    final prefix = '$_user/prekey/';
    return all.keys
        .where((k) => k.startsWith(prefix))
        .map((k) => int.tryParse(k.substring(prefix.length)))
        .whereType<int>()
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
  Future<void> storeSignedPreKey(
    int signedPreKeyId,
    SignedPreKeyRecord record,
  ) async {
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
    final all = await _Secure.readAllRaw();
    final prefix = '$_user/signed_prekey/';
    return all.keys
        .where((k) => k.startsWith(prefix))
        .map((k) => int.tryParse(k.substring(prefix.length)))
        .whereType<int>()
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
  String _oneTimeFlagKey(int id) => '$_user/kyber_ot/$id';
  String _usedKey(int kyberId, int signedId, PublicKey baseKey) {
    final digest = const crypto_dart.DartSha256()
        .hashSync(baseKey.serialize())
        .bytes;
    final hashHex = digest
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return '$_user/kyber_used/$kyberId/$signedId/$hashHex';
  }

  @override
  Future<KyberPreKeyRecord?> loadKyberPreKey(int kyberPreKeyId) async {
    final s = await _Secure.get(_key(kyberPreKeyId));
    return s == null
        ? null
        : KyberPreKeyRecord.deserialize(bytes: base64Decode(s));
  }

  Future<void> _kyberOpTail = Future<void>.value();

  Future<T> _withKyberLock<T>(Future<T> Function() fn) {
    final prev = _kyberOpTail;
    final done = Completer<void>();
    _kyberOpTail = prev.then((_) => done.future);
    return prev.then((_) async {
      try {
        return await fn();
      } finally {
        done.complete();
      }
    });
  }

  @override
  Future<void> storeKyberPreKey(
    int kyberPreKeyId,
    KyberPreKeyRecord record, {
    bool oneTime = false,
  }) => _withKyberLock(() async {
    await _Secure.set(_key(kyberPreKeyId), base64Encode(record.serialize()));
    if (oneTime) {
      await _Secure.set(_oneTimeFlagKey(kyberPreKeyId), '1');
    } else {
      await _Secure.remove(_oneTimeFlagKey(kyberPreKeyId));
    }
  });

  @override
  Future<bool> containsKyberPreKey(int kyberPreKeyId) async =>
      _Secure.contains(_key(kyberPreKeyId));

  @override
  Future<bool> markKyberPreKeyUsed(
    int kyberPreKeyId,
    int signedPreKeyId,
    PublicKey baseKey,
  ) => _withKyberLock(() async {
    // Store 级互斥：即使异常服务端向不同 peer 重复下发同一一次性 Kyber 预钥，仅首次消费成功
    if (!await _Secure.contains(_key(kyberPreKeyId))) {
      return false;
    }
    final isOneTime = await _Secure.contains(_oneTimeFlagKey(kyberPreKeyId));
    if (isOneTime) {
      // 一次性 Kyber 预钥：消费后立即删除私钥与标记，确保不可复用
      await _Secure.remove(_key(kyberPreKeyId));
      await _Secure.remove(_oneTimeFlagKey(kyberPreKeyId));
      return true;
    }
    // Last-Resort Kyber 预钥：保留私钥，按 (kyberId, signedId, baseKey) 三元组防重放
    final key = _usedKey(kyberPreKeyId, signedPreKeyId, baseKey);
    if (await _Secure.contains(key)) return false;
    await _Secure.set(key, '1');
    return true;
  });

  @override
  Future<void> removeKyberPreKey(int kyberPreKeyId) => _withKyberLock(() async {
    await _Secure.remove(_key(kyberPreKeyId));
    await _Secure.remove(_oneTimeFlagKey(kyberPreKeyId));
    await removeKyberUsedRecordsFor(kyberPreKeyId);
  });

  /// 清理已退役 Last-Resort Kyber 预钥关联的防重放记录，防止存储无限增长。
  Future<void> removeKyberUsedRecordsFor(int kyberPreKeyId) async {
    final all = await _Secure.readAllRaw();
    final prefix = '$_user/kyber_used/$kyberPreKeyId/';
    for (final k in all.keys.where((k) => k.startsWith(prefix)).toList()) {
      await _Secure.remove(k);
    }
  }

  @override
  Future<List<int>> getAllKyberPreKeyIds() async {
    final all = await _Secure.readAllRaw();
    final prefix = '$_user/kyber/';
    return all.keys
        .where((k) => k.startsWith(prefix))
        .map((k) => int.tryParse(k.substring(prefix.length)))
        .whereType<int>()
        .toList();
  }
}
