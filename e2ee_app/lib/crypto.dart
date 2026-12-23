import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:libsignal/libsignal.dart';

import 'stores.dart';

/// 身份钥变化异常：携带对方新公钥包，供上层弹安全码核对后决定接受。
class IdentityChangedException implements Exception {
  IdentityChangedException(this.peer, this.bundle);

  final String peer;
  final Map<String, dynamic> bundle;

  @override
  String toString() => 'IdentityChangedException($peer)';
}

/// 单用户加密会话管理：身份钥持久化、预钥生成、建会话、加解密。
class CryptoSession {
  CryptoSession._(
    this.username,
    this.localAddress,
    this.registrationId,
    this.identity,
    this.sessionStore,
    this.identityStore,
    this.preKeyStore,
    this.signedPreKeyStore,
    this.kyberPreKeyStore,
  );

  final String username;
  final ProtocolAddress localAddress;
  final int registrationId;
  final IdentityKeyPair identity;
  final SecSessionStore sessionStore;
  final SecIdentityKeyStore identityStore;
  final SecPreKeyStore preKeyStore;
  final SecSignedPreKeyStore signedPreKeyStore;
  final SecKyberPreKeyStore kyberPreKeyStore;

  final Map<String, SessionCipher> _ciphers = {};
  final Map<String, Future<void>> _peerLocks = {};

  /// 按联系人串行执行加密/解密/建会话操作，防止并发读写 SessionRecord 破坏棘轮状态。
  Future<T> _withPeerLock<T>(String peer, Future<T> Function() action) {
    final prev = _peerLocks[peer] ?? Future<void>.value();
    final completer = Completer<void>();
    final next = prev.then((_) => completer.future);
    _peerLocks[peer] = next;

    return prev.then((_) async {
      try {
        return await action();
      } finally {
        completer.complete();
        if (identical(_peerLocks[peer], next)) {
          _peerLocks.remove(peer);
        }
      }
    });
  }

  static int _randomKeyId() => 1 + Random.secure().nextInt(0x7FFFFF);

  /// 加载已持久化的身份钥，或首次生成。
  ///
  /// [username] 用于 Signal 协议地址与安全码；[storageId] 用于本地密钥存储命名空间
  /// （按「服务器 + 用户名」隔离，缺省时与用户名相同）。
  static Future<CryptoSession> create(String username, {String? storageId}) async {
    final ns = storageId ?? username;
    final identityStore = SecIdentityKeyStore(ns);
    final sessionStore = SecSessionStore(ns);
    final preKeyStore = SecPreKeyStore(ns);
    final signedPreKeyStore = SecSignedPreKeyStore(ns);
    final kyberPreKeyStore = SecKyberPreKeyStore(ns);

    var identity = await identityStore.tryLoadIdentity();
    var registrationId = await identityStore.getLocalRegistrationId();
    if (identity == null) {
      identity = IdentityKeyPair.generate();
      registrationId = 1 + Random.secure().nextInt(16383);
      await identityStore.initIdentity(identity, registrationId);
    }

    return CryptoSession._(
      username,
      ProtocolAddress(name: username, deviceId: 1),
      registrationId,
      identity,
      sessionStore,
      identityStore,
      preKeyStore,
      signedPreKeyStore,
      kyberPreKeyStore,
    );
  }

  /// 返回当前可上传的公钥包 JSON：
  /// - 优先复用本地已持久化且未被消费的预钥，避免每次重启覆盖旧私钥导致离线首条消息无法解密；
  /// - 若一次性预钥已被消费，则仅补充生成新的不重复 ID 预钥，保留签名预钥与 Kyber 预钥。
  Future<Map<String, dynamic>> generateBundle() async {
    final existing = await identityStore.loadBundleMeta();
    if (existing != null) {
      final preKeyId = existing['prekey_id'] as int?;
      final signedId = existing['signed_prekey_id'] as int?;
      final kyberId = existing['kyber_prekey_id'] as int?;
      final hasSigned =
          signedId != null && await signedPreKeyStore.containsSignedPreKey(signedId);
      final hasKyber =
          kyberId != null && await kyberPreKeyStore.containsKyberPreKey(kyberId);

      if (hasSigned && hasKyber) {
        if (preKeyId != null && await preKeyStore.containsPreKey(preKeyId)) {
          return Map<String, dynamic>.from(existing);
        }
        // 仅补充新的一次性预钥，不覆盖已有的签名预钥与 Kyber 预钥
        var newPreKeyId = _randomKeyId();
        while (await preKeyStore.containsPreKey(newPreKeyId)) {
          newPreKeyId = _randomKeyId();
        }
        final preKeyPrivate = PrivateKey.generate();
        final preKeyPublic = preKeyPrivate.getPublicKey();
        await preKeyStore.storePreKey(
          newPreKeyId,
          PreKeyRecord(
            id: newPreKeyId,
            publicKey: preKeyPublic,
            privateKey: preKeyPrivate,
          ),
        );
        final updated = Map<String, dynamic>.from(existing)
          ..['prekey_id'] = newPreKeyId
          ..['prekey_pub'] = base64Encode(preKeyPublic.serialize());
        await identityStore.saveBundleMeta(updated);
        return updated;
      }
    }

    var preKeyId = _randomKeyId();
    while (await preKeyStore.containsPreKey(preKeyId)) {
      preKeyId = _randomKeyId();
    }
    var signedPreKeyId = _randomKeyId();
    while (await signedPreKeyStore.containsSignedPreKey(signedPreKeyId)) {
      signedPreKeyId = _randomKeyId();
    }
    var kyberPreKeyId = _randomKeyId();
    while (await kyberPreKeyStore.containsKyberPreKey(kyberPreKeyId)) {
      kyberPreKeyId = _randomKeyId();
    }

    final preKeyPrivate = PrivateKey.generate();
    final preKeyPublic = preKeyPrivate.getPublicKey();
    await preKeyStore.storePreKey(
      preKeyId,
      PreKeyRecord(id: preKeyId, publicKey: preKeyPublic, privateKey: preKeyPrivate),
    );

    final signedPrivate = PrivateKey.generate();
    final signedPublic = signedPrivate.getPublicKey();
    final signedSig = identity.sign(message: signedPublic.serialize().toList());
    final ts = BigInt.from(DateTime.now().millisecondsSinceEpoch);
    await signedPreKeyStore.storeSignedPreKey(
      signedPreKeyId,
      SignedPreKeyRecord(
        id: signedPreKeyId,
        publicKey: signedPublic,
        privateKey: signedPrivate,
        signature: signedSig.toList(),
        timestamp: ts,
      ),
    );

    final kyberPair = KyberKeyPair.generate();
    final kyberPublic = kyberPair.getPublicKey();
    final kyberSig = identity.sign(message: kyberPublic.serialize().toList());
    await kyberPreKeyStore.storeKyberPreKey(
      kyberPreKeyId,
      KyberPreKeyRecord.create(
        id: kyberPreKeyId,
        keyPair: kyberPair,
        signature: kyberSig.toList(),
        timestamp: ts,
      ),
    );

    final bundle = {
      'registration_id': registrationId,
      'device_id': 1,
      'identity_pub': base64Encode(identity.publicKey),
      'signed_prekey_id': signedPreKeyId,
      'signed_prekey_pub': base64Encode(signedPublic.serialize()),
      'signed_prekey_sig': base64Encode(signedSig),
      'prekey_id': preKeyId,
      'prekey_pub': base64Encode(preKeyPublic.serialize()),
      'kyber_prekey_id': kyberPreKeyId,
      'kyber_prekey_pub': base64Encode(kyberPublic.serialize()),
      'kyber_prekey_sig': base64Encode(kyberSig),
    };
    await identityStore.saveBundleMeta(bundle);
    return bundle;
  }

  SessionCipher _cipherFor(String peer) {
    return _ciphers.putIfAbsent(
      peer,
      () => SessionCipher(
        localAddress: localAddress,
        sessionStore: sessionStore,
        identityKeyStore: identityStore,
        preKeyStore: preKeyStore,
        signedPreKeyStore: signedPreKeyStore,
        kyberPreKeyStore: kyberPreKeyStore,
      ),
    );
  }

  /// 是否已与 peer 建立会话（基于持久化状态）。
  Future<bool> hasSession(String peer) async =>
      sessionStore.containsSession(ProtocolAddress(name: peer, deviceId: 1));

  /// 校验对方公钥包中的身份钥是否与已存的一致。
  ///
  /// 返回 true（一致）或 false（变化，需核对安全码）。
  Future<bool> verifyIdentity(String peer, Map<String, dynamic> bundle) async {
    final address = ProtocolAddress(name: peer, deviceId: 1);
    final existing = await identityStore.getIdentity(address);
    if (existing == null) return true; // 首次，无旧钥
    final incoming = PublicKey.deserialize(
      bytes: base64Decode(bundle['identity_pub'] as String),
    );
    return existing.equals(other: incoming);
  }

  /// 用对方公钥包建立会话（X3DH/PQXDH）。
  ///
  /// 若对方身份钥与已存的不同，抛 [IdentityChangedException]（此时不写入任何状态）。
  Future<void> establishSession(String peer, Map<String, dynamic> bundle) {
    return _withPeerLock(peer, () async {
      final pb = _buildBundle(bundle);
      final builder = SessionBuilder(
        localAddress: localAddress,
        sessionStore: sessionStore,
        identityKeyStore: identityStore,
      );
      try {
        await builder.processPreKeyBundle(ProtocolAddress(name: peer, deviceId: 1), pb);
      } on LibSignalException catch (e) {
        if (e.code == LibSignalErrorCode.untrustedIdentity) {
          throw IdentityChangedException(peer, bundle);
        }
        rethrow;
      }
    });
  }

  PreKeyBundle _buildBundle(Map<String, dynamic> bundle) {
    return PreKeyBundle(
      registrationId: bundle['registration_id'] as int,
      deviceId: bundle['device_id'] as int,
      preKeyId: bundle['prekey_id'] as int,
      preKeyPublic: base64Decode(bundle['prekey_pub'] as String),
      signedPreKeyId: bundle['signed_prekey_id'] as int,
      signedPreKeyPublic: base64Decode(bundle['signed_prekey_pub'] as String),
      signedPreKeySignature: base64Decode(bundle['signed_prekey_sig'] as String),
      identityKey: base64Decode(bundle['identity_pub'] as String),
      kyberPreKeyId: bundle['kyber_prekey_id'] as int,
      kyberPreKeyPublic: base64Decode(bundle['kyber_prekey_pub'] as String),
      kyberPreKeySignature: base64Decode(bundle['kyber_prekey_sig'] as String),
    );
  }

  /// 用户核对安全码后，接受对方新身份钥并重建会话。
  Future<void> acceptIdentityChange(
    String peer,
    Map<String, dynamic> bundle,
  ) {
    return _withPeerLock(peer, () async {
      final address = ProtocolAddress(name: peer, deviceId: 1);
      // 1. 删除旧会话（旧钥的 ratchet 状态已无意义）
      await sessionStore.deleteSession(address);
      _ciphers.remove(peer);
      // 2. 用新公钥覆盖保存身份钥
      final newIdentity = PublicKey.deserialize(
        bytes: base64Decode(bundle['identity_pub'] as String),
      );
      await identityStore.saveIdentity(address, newIdentity);
      // 3. 重建会话
      final builder = SessionBuilder(
        localAddress: localAddress,
        sessionStore: sessionStore,
        identityKeyStore: identityStore,
      );
      await builder.processPreKeyBundle(address, _buildBundle(bundle));
    });
  }

  /// 重置与 [peer] 的会话状态（串行执行）。
  Future<void> resetSession(String peer) {
    return _withPeerLock(peer, () async {
      await sessionStore.deleteAllSessions(peer);
      _ciphers.remove(peer);
    });
  }

  /// 计算与 [peer] 新身份钥的安全码（用于变化时展示给用户核对）。
  Future<String> safetyNumberWithKey(String peer, PublicKey peerIdentity) async {
    final fp = Fingerprint(
      iterations: 5200,
      version: 2,
      localIdentifier: Uint8List.fromList(utf8.encode(username)),
      localPublicKey: identity.publicKey,
      remoteIdentifier: Uint8List.fromList(utf8.encode(peer)),
      remotePublicKey: peerIdentity.serialize(),
    );
    return fp.displayString();
  }

  /// 加密，返回 base64([消息类型 1 字节][密文])。
  Future<String> encrypt(String peer, String plaintext) {
    return _withPeerLock(peer, () async {
      final cipher = _cipherFor(peer);
      final msg = await cipher.encrypt(
        ProtocolAddress(name: peer, deviceId: 1),
        Uint8List.fromList(utf8.encode(plaintext)),
      );
      final full = Uint8List(msg.ciphertext.length + 1);
      full[0] = msg.type.value;
      full.setRange(1, full.length, msg.ciphertext);
      return base64Encode(full);
    });
  }

  /// 解密 base64 编码的密文。
  Future<String> decrypt(String peer, String encoded) {
    return _withPeerLock(peer, () async {
      final cipher = _cipherFor(peer);
      final bytes = base64Decode(encoded);
      if (bytes.length < 2) {
        throw const FormatException('密文长度无效');
      }
      final msgType = bytes[0];
      final ct = Uint8List.fromList(bytes.sublist(1));
      final cm = CiphertextMessage.fromRaw(messageType: msgType, ciphertext: ct);
      final plaintext = await cipher.decrypt(
        ProtocolAddress(name: peer, deviceId: 1),
        cm,
      );
      return utf8.decode(plaintext);
    });
  }
}
