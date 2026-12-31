import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:libsignal/libsignal.dart';

/// 单个用户的加密会话管理：生成密钥、上传公钥包（含 OPK 池）、建会话、加解密。
///
/// 用 InMemory store —— 命令行验证够用；真实客户端请使用持久化加密 store（见 e2ee_app）。
class CryptoSession {
  CryptoSession(String username, {this.deviceId = 1}) {
    localAddress = ProtocolAddress(name: username, deviceId: deviceId);
    registrationId = 1 + _rng.nextInt(16383);
    identity = IdentityKeyPair.generate();
    sessionStore = InMemorySessionStore();
    preKeyStore = InMemoryPreKeyStore();
    signedPreKeyStore = InMemorySignedPreKeyStore();
    kyberPreKeyStore = InMemoryKyberPreKeyStore();
    identityStore = InMemoryIdentityKeyStore(identity, registrationId);
  }

  final int deviceId;
  final Random _rng = Random.secure();
  int _nextKeyId = 1;

  late final ProtocolAddress localAddress;
  late final int registrationId;
  late final IdentityKeyPair identity;
  late final InMemorySessionStore sessionStore;
  late final InMemoryIdentityKeyStore identityStore;
  late final InMemoryPreKeyStore preKeyStore;
  late final InMemorySignedPreKeyStore signedPreKeyStore;
  late final InMemoryKyberPreKeyStore kyberPreKeyStore;

  final Map<String, SessionCipher> _ciphers = {};
  final Map<String, int> _peerDeviceIds = {};

  int _allocKeyId() {
    // 使用安全随机起点 + 单调递增，避免硬编码 ID=1 冲突
    if (_nextKeyId == 1) {
      _nextKeyId = 1 + _rng.nextInt(0x00FFFFFF);
    }
    final id = _nextKeyId;
    _nextKeyId = (_nextKeyId >= 0x7FFFFFF0) ? 2 : (_nextKeyId + 1);
    return id;
  }

  /// 生成身份钥 + 签名预钥 + Last-Resort Kyber 预钥 + 批量一次性 EC/Kyber 预钥池。
  Future<Map<String, dynamic>> generateBundle({
    int ecOpkCount = 16,
    int kyberOpkCount = 8,
  }) async {
    final signedPreKeyId = _allocKeyId();
    final lastResortKyberId = _allocKeyId();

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
      lastResortKyberId,
      KyberPreKeyRecord.create(
        id: lastResortKyberId,
        keyPair: kyberPair,
        signature: kyberSig.toList(),
        timestamp: ts,
      ),
    );

    final ecOpks = <Map<String, dynamic>>[];
    for (var i = 0; i < ecOpkCount; i++) {
      final pid = _allocKeyId();
      final priv = PrivateKey.generate();
      final pub = priv.getPublicKey();
      await preKeyStore.storePreKey(
        pid,
        PreKeyRecord(id: pid, publicKey: pub, privateKey: priv),
      );
      ecOpks.add({
        'prekey_id': pid,
        'prekey_pub': base64Encode(pub.serialize()),
      });
    }

    final kyberOpks = <Map<String, dynamic>>[];
    for (var i = 0; i < kyberOpkCount; i++) {
      final kid = _allocKeyId();
      final kp = KyberKeyPair.generate();
      final kpub = kp.getPublicKey();
      final ksig = identity.sign(message: kpub.serialize().toList());
      await kyberPreKeyStore.storeKyberPreKey(
        kid,
        KyberPreKeyRecord.create(
          id: kid,
          keyPair: kp,
          signature: ksig.toList(),
          timestamp: ts,
        ),
      );
      kyberOpks.add({
        'kyber_prekey_id': kid,
        'kyber_prekey_pub': base64Encode(kpub.serialize()),
        'kyber_prekey_sig': base64Encode(ksig.toList()),
      });
    }

    return {
      'registration_id': registrationId,
      'device_id': deviceId,
      'identity_pub': base64Encode(identity.publicKey),
      'signed_prekey_id': signedPreKeyId,
      'signed_prekey_pub': base64Encode(signedPublic.serialize()),
      'signed_prekey_sig': base64Encode(signedSig.toList()),
      'kyber_prekey_id': lastResortKyberId,
      'kyber_prekey_pub': base64Encode(kyberPublic.serialize()),
      'kyber_prekey_sig': base64Encode(kyberSig.toList()),
      'one_time_prekeys': ecOpks,
      'one_time_kyber_prekeys': kyberOpks,
    };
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

  /// 直接以底层 sessionStore 为单一事实来源，消除被动建链/重置后的状态漂移。
  Future<bool> hasSession(String peer, {int? peerDeviceId}) async {
    final devId = peerDeviceId ?? _peerDeviceIds[peer] ?? 1;
    final rec = await sessionStore.loadSession(
      ProtocolAddress(name: peer, deviceId: devId),
    );
    return rec != null;
  }

  /// 同步清理底层会话与内存缓存（用于身份钥变更后重建会话）。
  Future<void> resetSession(String peer) async {
    await sessionStore.deleteAllSessions(peer);
    _ciphers.remove(peer);
    _peerDeviceIds.remove(peer);
  }

  /// 用对方公钥包建立会话（X3DH/PQXDH），兼容 OPK 池耗尽时 `prekey_id`/`prekey_pub` 为 null 的情况。
  Future<void> establishSession(String peer, Map<String, dynamic> bundle) async {
    final preKeyId = bundle['prekey_id'] as int?;
    final preKeyPubRaw = bundle['prekey_pub'] as String?;
    final targetDeviceId = (bundle['device_id'] as int?) ?? 1;
    final pb = PreKeyBundle(
      registrationId: bundle['registration_id'] as int,
      deviceId: targetDeviceId,
      preKeyId: (preKeyId != null && preKeyPubRaw != null) ? preKeyId : null,
      preKeyPublic: (preKeyId != null && preKeyPubRaw != null)
          ? base64Decode(preKeyPubRaw)
          : null,
      signedPreKeyId: bundle['signed_prekey_id'] as int,
      signedPreKeyPublic: base64Decode(bundle['signed_prekey_pub'] as String),
      signedPreKeySignature: base64Decode(bundle['signed_prekey_sig'] as String),
      identityKey: base64Decode(bundle['identity_pub'] as String),
      kyberPreKeyId: bundle['kyber_prekey_id'] as int,
      kyberPreKeyPublic: base64Decode(bundle['kyber_prekey_pub'] as String),
      kyberPreKeySignature: base64Decode(bundle['kyber_prekey_sig'] as String),
    );
    final builder = SessionBuilder(
      localAddress: localAddress,
      sessionStore: sessionStore,
      identityKeyStore: identityStore,
    );
    await builder.processPreKeyBundle(
      ProtocolAddress(name: peer, deviceId: targetDeviceId),
      pb,
    );
    _peerDeviceIds[peer] = targetDeviceId;
  }

  /// 加密，返回 base64([消息类型 1 字节][密文])。
  Future<String> encrypt(
    String peer,
    String plaintext, {
    int? peerDeviceId,
  }) async {
    final devId = peerDeviceId ?? _peerDeviceIds[peer] ?? 1;
    final cipher = _cipherFor(peer);
    final msg = await cipher.encrypt(
      ProtocolAddress(name: peer, deviceId: devId),
      Uint8List.fromList(utf8.encode(plaintext)),
    );
    final full = Uint8List(msg.ciphertext.length + 1);
    full[0] = msg.type.value;
    full.setRange(1, full.length, msg.ciphertext);
    return base64Encode(full);
  }

  /// 解密 base64 编码的密文。
  Future<String> decrypt(
    String peer,
    String encoded, {
    int? peerDeviceId,
  }) async {
    final devId = peerDeviceId ?? _peerDeviceIds[peer] ?? 1;
    final cipher = _cipherFor(peer);
    final bytes = base64Decode(encoded);
    if (bytes.length < 2) {
      throw const FormatException('密文负载为空或长度不足');
    }
    final msgType = bytes[0];
    final ct = Uint8List.fromList(bytes.sublist(1));
    final cm = CiphertextMessage.fromRaw(messageType: msgType, ciphertext: ct);
    final plaintext = await cipher.decrypt(
      ProtocolAddress(name: peer, deviceId: devId),
      cm,
    );
    return utf8.decode(plaintext);
  }
}
