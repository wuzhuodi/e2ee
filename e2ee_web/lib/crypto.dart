import 'dart:async';
import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:libsignal/libsignal.dart';

import 'l10n/app_locale.dart';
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
  static Future<CryptoSession> create(
    String username, {
    String? storageId,
  }) async {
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

  static const Duration preKeyRotationInterval = Duration(days: 14);
  static const Duration retiredPreKeyGracePeriod = Duration(days: 14);
  static const int defaultEcOpkBatchSize = 64;
  static const int defaultKyberOpkBatchSize = 32;
  static const int lowEcOpkThreshold = 16;
  static const int lowKyberOpkThreshold = 8;

  static const Map<String, dynamic> localCapabilities = {
    'chunked_attachments': true,
    'opk_pool': true,
  };

  /// 检查对方公钥包是否声明支持流式分块附件加密（v2）。
  static bool peerSupportsChunkedAttachments(Map<String, dynamic> bundle) {
    final caps = bundle['capabilities'];
    if (caps is Map) {
      return caps['chunked_attachments'] == true;
    }
    return false;
  }

  Future<int> _nextUniquePreKeyId() async {
    var id = _randomKeyId();
    while (await preKeyStore.containsPreKey(id)) {
      id = _randomKeyId();
    }
    return id;
  }

  Future<int> _nextUniqueSignedPreKeyId() async {
    var id = _randomKeyId();
    while (await signedPreKeyStore.containsSignedPreKey(id)) {
      id = _randomKeyId();
    }
    return id;
  }

  Future<int> _nextUniqueKyberPreKeyId() async {
    var id = _randomKeyId();
    while (await kyberPreKeyStore.containsKyberPreKey(id)) {
      id = _randomKeyId();
    }
    return id;
  }

  Future<List<Map<String, dynamic>>> _generateEcOpkBatch(int count) async {
    final batch = <Map<String, dynamic>>[];
    for (var i = 0; i < count; i++) {
      final id = await _nextUniquePreKeyId();
      final priv = PrivateKey.generate();
      final pub = priv.getPublicKey();
      await preKeyStore.storePreKey(
        id,
        PreKeyRecord(id: id, publicKey: pub, privateKey: priv),
      );
      batch.add({'prekey_id': id, 'prekey_pub': base64Encode(pub.serialize())});
    }
    return batch;
  }

  Future<List<Map<String, dynamic>>> _generateKyberOpkBatch(int count) async {
    final batch = <Map<String, dynamic>>[];
    final ts = BigInt.from(DateTime.now().millisecondsSinceEpoch);
    for (var i = 0; i < count; i++) {
      final id = await _nextUniqueKyberPreKeyId();
      final pair = KyberKeyPair.generate();
      final pub = pair.getPublicKey();
      final sig = identity.sign(message: pub.serialize().toList());
      await kyberPreKeyStore.storeKyberPreKey(
        id,
        KyberPreKeyRecord.create(
          id: id,
          keyPair: pair,
          signature: sig.toList(),
          timestamp: ts,
        ),
        oneTime: true,
      );
      batch.add({
        'kyber_prekey_id': id,
        'kyber_prekey_pub': base64Encode(pub.serialize()),
        'kyber_prekey_sig': base64Encode(sig),
      });
    }
    return batch;
  }

  /// 返回当前可上传的公钥包 JSON：
  /// - 支持 14 天定期轮换 SignedPreKey 与 Last-Resort Kyber 预钥，旧私钥保留 14 天宽限期后 GC；
  /// - 批量生成一次性 EC OPK（默认 64 个）与一次性 Kyber OPK（默认 32 个）；
  /// - 保留顶层 `prekey_id`/`prekey_pub` 兼容旧版服务端与 v1.2.0 客户端。
  Future<Map<String, dynamic>> generateBundle({
    int ecOpkCount = defaultEcOpkBatchSize,
    int kyberOpkCount = defaultKyberOpkBatchSize,
    DateTime? now,
  }) async {
    final currentTime = now ?? DateTime.now();
    final nowMs = currentTime.millisecondsSinceEpoch;
    final existing = await identityStore.loadBundleMeta();

    var signedPreKeyId = existing?['signed_prekey_id'] as int?;
    var signedPreKeyPub = existing?['signed_prekey_pub'] as String?;
    var signedPreKeySig = existing?['signed_prekey_sig'] as String?;
    var signedCreatedAt = existing?['signed_prekey_created_at'] as int? ?? 0;

    var kyberPreKeyId = existing?['kyber_prekey_id'] as int?;
    var kyberPreKeyPub = existing?['kyber_prekey_pub'] as String?;
    var kyberPreKeySig = existing?['kyber_prekey_sig'] as String?;
    var kyberCreatedAt = existing?['kyber_prekey_created_at'] as int? ?? 0;

    final retiredSigned = <Map<String, dynamic>>[];
    if (existing?['retired_signed_prekeys'] is List) {
      for (final item in existing!['retired_signed_prekeys'] as List) {
        if (item is Map) {
          retiredSigned.add(Map<String, dynamic>.from(item));
        }
      }
    }
    final retiredKyber = <Map<String, dynamic>>[];
    if (existing?['retired_kyber_prekeys'] is List) {
      for (final item in existing!['retired_kyber_prekeys'] as List) {
        if (item is Map) {
          retiredKyber.add(Map<String, dynamic>.from(item));
        }
      }
    }

    // 1. 检查 SignedPreKey 是否需要首次生成或 14 天轮换
    final hasSigned =
        signedPreKeyId != null &&
        signedPreKeyPub != null &&
        signedPreKeySig != null &&
        await signedPreKeyStore.containsSignedPreKey(signedPreKeyId);
    final signedExpired =
        hasSigned &&
        signedCreatedAt > 0 &&
        (nowMs - signedCreatedAt) >= preKeyRotationInterval.inMilliseconds;

    if (!hasSigned || signedExpired) {
      if (hasSigned) {
        retiredSigned.add({'id': signedPreKeyId, 'retired_at': nowMs});
      }
      final newSignedId = await _nextUniqueSignedPreKeyId();
      final signedPrivate = PrivateKey.generate();
      final signedPublic = signedPrivate.getPublicKey();
      final signedSig = identity.sign(
        message: signedPublic.serialize().toList(),
      );
      await signedPreKeyStore.storeSignedPreKey(
        newSignedId,
        SignedPreKeyRecord(
          id: newSignedId,
          publicKey: signedPublic,
          privateKey: signedPrivate,
          signature: signedSig.toList(),
          timestamp: BigInt.from(nowMs),
        ),
      );
      signedPreKeyId = newSignedId;
      signedPreKeyPub = base64Encode(signedPublic.serialize());
      signedPreKeySig = base64Encode(signedSig);
      signedCreatedAt = nowMs;
    } else if (signedCreatedAt == 0) {
      signedCreatedAt = nowMs;
    }

    // 2. 检查 Last-Resort Kyber 预钥是否需要首次生成或 14 天轮换
    var fallbackPreKeyId = existing?['prekey_id'] as int?;
    var fallbackPreKeyPub = existing?['prekey_pub'] as String?;
    final hasFallback =
        fallbackPreKeyId != null &&
        fallbackPreKeyPub != null &&
        await preKeyStore.containsPreKey(fallbackPreKeyId);

    final hasKyber =
        kyberPreKeyId != null &&
        kyberPreKeyPub != null &&
        kyberPreKeySig != null &&
        await kyberPreKeyStore.containsKyberPreKey(kyberPreKeyId);
    final kyberExpired =
        hasKyber &&
        kyberCreatedAt > 0 &&
        (nowMs - kyberCreatedAt) >= preKeyRotationInterval.inMilliseconds;

    if (!hasKyber || kyberExpired) {
      if (hasKyber) {
        retiredKyber.add({'id': kyberPreKeyId, 'retired_at': nowMs});
      }
      final newKyberId = await _nextUniqueKyberPreKeyId();
      final kyberPair = KyberKeyPair.generate();
      final kyberPublic = kyberPair.getPublicKey();
      final kyberSig = identity.sign(message: kyberPublic.serialize().toList());
      await kyberPreKeyStore.storeKyberPreKey(
        newKyberId,
        KyberPreKeyRecord.create(
          id: newKyberId,
          keyPair: kyberPair,
          signature: kyberSig.toList(),
          timestamp: BigInt.from(nowMs),
        ),
        oneTime: false,
      );
      kyberPreKeyId = newKyberId;
      kyberPreKeyPub = base64Encode(kyberPublic.serialize());
      kyberPreKeySig = base64Encode(kyberSig);
      kyberCreatedAt = nowMs;
    } else if (kyberCreatedAt == 0) {
      kyberCreatedAt = nowMs;
    }

    final rotatedOrNew =
        !hasSigned ||
        signedExpired ||
        !hasKyber ||
        kyberExpired ||
        !hasFallback ||
        existing == null;
    final pendingUpload = rotatedOrNew || (existing['pending_upload'] == true);
    final identityUploadPending =
        existing == null || (existing['identity_upload_pending'] == true);

    // 3. 清理超过 14 天宽限期的退役私钥（仅当新预钥已确认上传后才清理，避免长期断网时误删服务端仍在下发的旧预钥）
    final graceMs = retiredPreKeyGracePeriod.inMilliseconds;
    final keptRetiredSigned = <Map<String, dynamic>>[];
    for (final item in retiredSigned) {
      final id = item['id'] as int?;
      final retiredAt = item['retired_at'] as int? ?? 0;
      if (id == null) continue;
      if (!pendingUpload && (nowMs - retiredAt) >= graceMs) {
        await signedPreKeyStore.removeSignedPreKey(id);
      } else {
        keptRetiredSigned.add(item);
      }
    }
    final keptRetiredKyber = <Map<String, dynamic>>[];
    for (final item in retiredKyber) {
      final id = item['id'] as int?;
      final retiredAt = item['retired_at'] as int? ?? 0;
      if (id == null) continue;
      if (!pendingUpload && (nowMs - retiredAt) >= graceMs) {
        await kyberPreKeyStore.removeKyberPreKey(id);
      } else {
        keptRetiredKyber.add(item);
      }
    }

    // 4. 独立兜底单条 prekey（绝不与 one_time_prekeys[0] 复用，避免消费后兜底握手失败）
    if (!hasFallback) {
      final id = await _nextUniquePreKeyId();
      final priv = PrivateKey.generate();
      final pub = priv.getPublicKey();
      await preKeyStore.storePreKey(
        id,
        PreKeyRecord(id: id, publicKey: pub, privateKey: priv),
      );
      fallbackPreKeyId = id;
      fallbackPreKeyPub = base64Encode(pub.serialize());
    }

    final ecBatch = ecOpkCount > 0
        ? await _generateEcOpkBatch(ecOpkCount)
        : <Map<String, dynamic>>[];
    final kyberBatch = kyberOpkCount > 0
        ? await _generateKyberOpkBatch(kyberOpkCount)
        : <Map<String, dynamic>>[];

    final meta = <String, dynamic>{
      'registration_id': registrationId,
      'device_id': 1,
      'identity_pub': base64Encode(identity.publicKey),
      'signed_prekey_id': signedPreKeyId,
      'signed_prekey_pub': signedPreKeyPub,
      'signed_prekey_sig': signedPreKeySig,
      'signed_prekey_created_at': signedCreatedAt,
      'prekey_id': fallbackPreKeyId,
      'prekey_pub': fallbackPreKeyPub,
      'kyber_prekey_id': kyberPreKeyId,
      'kyber_prekey_pub': kyberPreKeyPub,
      'kyber_prekey_sig': kyberPreKeySig,
      'kyber_prekey_created_at': kyberCreatedAt,
      'retired_signed_prekeys': keptRetiredSigned,
      'retired_kyber_prekeys': keptRetiredKyber,
      'pending_upload': pendingUpload,
      'identity_upload_pending': identityUploadPending,
    };
    await identityStore.saveBundleMeta(meta);

    return <String, dynamic>{
      'registration_id': registrationId,
      'device_id': 1,
      'identity_pub': base64Encode(identity.publicKey),
      'signed_prekey_id': signedPreKeyId,
      'signed_prekey_pub': signedPreKeyPub,
      'signed_prekey_sig': signedPreKeySig,
      'prekey_id': fallbackPreKeyId,
      'prekey_pub': fallbackPreKeyPub,
      'kyber_prekey_id': kyberPreKeyId,
      'kyber_prekey_pub': kyberPreKeyPub,
      'kyber_prekey_sig': kyberPreKeySig,
      'one_time_prekeys': ecBatch,
      'one_time_kyber_prekeys': kyberBatch,
      'capabilities': localCapabilities,
    };
  }

  /// 公钥包已确认成功上传至服务端后调用，清除待补传标记（H-1）。
  Future<void> markBundleUploaded() async {
    final existing = await identityStore.loadBundleMeta();
    if (existing == null) return;
    if (existing['pending_upload'] != true &&
        existing['identity_upload_pending'] != true) {
      return;
    }
    final updated = Map<String, dynamic>.from(existing)
      ..['pending_upload'] = false
      ..['identity_upload_pending'] = false;
    await identityStore.saveBundleMeta(updated);
  }

  /// 按服务端当前剩余 OPK 数量决定是否补货；若余量充足、无待补传轮换且无需新轮换则返回 null。
  Future<Map<String, dynamic>?> generateReplenishBundleIfNeeded({
    required int serverEcCount,
    required int serverKyberCount,
    DateTime? now,
  }) async {
    final currentTime = now ?? DateTime.now();
    final existing = await identityStore.loadBundleMeta();
    final nowMs = currentTime.millisecondsSinceEpoch;
    final signedCreatedAt = existing?['signed_prekey_created_at'] as int? ?? 0;
    final kyberCreatedAt = existing?['kyber_prekey_created_at'] as int? ?? 0;
    final hasPendingUpload = existing?['pending_upload'] == true;
    final isFreshIdentity =
        existing == null || existing['identity_upload_pending'] == true;
    final needsRotation =
        isFreshIdentity ||
        hasPendingUpload ||
        signedCreatedAt <= 0 ||
        (nowMs - signedCreatedAt) >= preKeyRotationInterval.inMilliseconds ||
        kyberCreatedAt <= 0 ||
        (nowMs - kyberCreatedAt) >= preKeyRotationInterval.inMilliseconds;

    // 新设备/重置身份首次上传时，服务端会因 identity_pub 变化清空旧设备预钥池，
    // 不能沿用服务端返回的旧设备预钥余量跳过 OPK 生成。
    final ecNeeded = isFreshIdentity
        ? defaultEcOpkBatchSize
        : (serverEcCount < lowEcOpkThreshold
              ? (defaultEcOpkBatchSize - serverEcCount).clamp(
                  1,
                  defaultEcOpkBatchSize,
                )
              : 0);
    final kyberNeeded = isFreshIdentity
        ? defaultKyberOpkBatchSize
        : (serverKyberCount < lowKyberOpkThreshold
              ? (defaultKyberOpkBatchSize - serverKyberCount).clamp(
                  1,
                  defaultKyberOpkBatchSize,
                )
              : 0);

    if (!needsRotation && ecNeeded == 0 && kyberNeeded == 0) {
      return null;
    }
    return generateBundle(
      ecOpkCount: ecNeeded,
      kyberOpkCount: kyberNeeded,
      now: currentTime,
    );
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
        await builder.processPreKeyBundle(
          ProtocolAddress(name: peer, deviceId: 1),
          pb,
        );
      } on LibSignalException catch (e) {
        if (e.code == LibSignalErrorCode.untrustedIdentity) {
          throw IdentityChangedException(peer, bundle);
        }
        rethrow;
      }
    });
  }

  PreKeyBundle _buildBundle(Map<String, dynamic> bundle) {
    final preKeyId = bundle['prekey_id'] as int?;
    final preKeyPubStr = bundle['prekey_pub'] as String?;
    return PreKeyBundle(
      registrationId: bundle['registration_id'] as int,
      deviceId: bundle['device_id'] as int,
      preKeyId: preKeyId,
      preKeyPublic:
          (preKeyId != null && preKeyPubStr != null && preKeyPubStr.isNotEmpty)
          ? base64Decode(preKeyPubStr)
          : null,
      signedPreKeyId: bundle['signed_prekey_id'] as int,
      signedPreKeyPublic: base64Decode(bundle['signed_prekey_pub'] as String),
      signedPreKeySignature: base64Decode(
        bundle['signed_prekey_sig'] as String,
      ),
      identityKey: base64Decode(bundle['identity_pub'] as String),
      kyberPreKeyId: bundle['kyber_prekey_id'] as int,
      kyberPreKeyPublic: base64Decode(bundle['kyber_prekey_pub'] as String),
      kyberPreKeySignature: base64Decode(bundle['kyber_prekey_sig'] as String),
    );
  }

  /// 用户核对安全码后，接受对方新身份钥并重建会话。
  Future<void> acceptIdentityChange(String peer, Map<String, dynamic> bundle) {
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
  Future<String> safetyNumberWithKey(
    String peer,
    PublicKey peerIdentity,
  ) async {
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
        throw FormatException(appL10n.errCiphertextLengthInvalid);
      }
      final msgType = bytes[0];
      final ct = Uint8List.fromList(bytes.sublist(1));
      final cm = CiphertextMessage.fromRaw(
        messageType: msgType,
        ciphertext: ct,
      );
      final plaintext = await cipher.decrypt(
        ProtocolAddress(name: peer, deviceId: 1),
        cm,
      );
      return utf8.decode(plaintext);
    });
  }
}
