import 'dart:convert';
import 'dart:typed_data';

import 'package:libsignal/libsignal.dart';

/// 端到端加密加密层原型
///
/// 模拟 A(alice) 与 B(bob) 两个用户，跑通完整流程：
///   1. 双方各自生成身份密钥对（IdentityKeyPair）
///   2. B 生成一次性预钥、签名预钥、Kyber(后量子)预钥，上传公钥包
///   3. A 用 B 的公钥包执行 X3DH/PQXDH 建立会话
///   4. A 加密 -> B 解密（首条为 PreKeySignalMessage）
///   5. B 回复 -> A 解密（Double Ratchet 双向）
///   6. 校验双方安全码（Safety Number）对称一致
///
/// 本原型用 InMemory store，仅用于验证加密层能跑通；
/// 真实客户端必须换成持久化 store（见 README 的 durability 要求）。
Future<void> main() async {
  await LibSignal.init();
  try {
    print('===== 端到端加密原型：X3DH + Double Ratchet =====\n');

    // ---------- 1. 协议地址 ----------
    final alice = ProtocolAddress(name: 'alice', deviceId: 1);
    final bob = ProtocolAddress(name: 'bob', deviceId: 1);

    // ---------- 2. Alice 身份与 store ----------
    final aliceIdentity = IdentityKeyPair.generate();
    const aliceRegId = 111;
    final aliceSessionStore = InMemorySessionStore();
    final aliceIdentityStore =
        InMemoryIdentityKeyStore(aliceIdentity, aliceRegId);
    final alicePreKeyStore = InMemoryPreKeyStore();
    final aliceSignedPreKeyStore = InMemorySignedPreKeyStore();
    final aliceKyberPreKeyStore = InMemoryKyberPreKeyStore();

    // ---------- 3. Bob 身份与 store ----------
    final bobIdentity = IdentityKeyPair.generate();
    const bobRegId = 222;
    final bobSessionStore = InMemorySessionStore();
    final bobIdentityStore = InMemoryIdentityKeyStore(bobIdentity, bobRegId);
    final bobPreKeyStore = InMemoryPreKeyStore();
    final bobSignedPreKeyStore = InMemorySignedPreKeyStore();
    final bobKyberPreKeyStore = InMemoryKyberPreKeyStore();

    // ---------- 4. Bob 生成预密钥 ----------
    const preKeyId = 42; // 一次性预钥
    const signedPreKeyId = 7; // 签名预钥
    const kyberPreKeyId = 1; // 后量子预钥

    final preKeyPrivate = PrivateKey.generate();
    final preKeyPublic = preKeyPrivate.getPublicKey();
    final preKeyRecord = PreKeyRecord(
      id: preKeyId,
      publicKey: preKeyPublic,
      privateKey: preKeyPrivate,
    );
    await bobPreKeyStore.storePreKey(preKeyId, preKeyRecord);

    final signedPreKeyPrivate = PrivateKey.generate();
    final signedPreKeyPublic = signedPreKeyPrivate.getPublicKey();
    final signedPreKeySig =
        bobIdentity.sign(message: signedPreKeyPublic.serialize().toList());
    final ts = BigInt.from(DateTime.now().millisecondsSinceEpoch);
    final signedPreKeyRecord = SignedPreKeyRecord(
      id: signedPreKeyId,
      publicKey: signedPreKeyPublic,
      privateKey: signedPreKeyPrivate,
      signature: signedPreKeySig.toList(),
      timestamp: ts,
    );
    await bobSignedPreKeyStore.storeSignedPreKey(signedPreKeyId,
        signedPreKeyRecord);

    final kyberKeyPair = KyberKeyPair.generate();
    final kyberPublic = kyberKeyPair.getPublicKey();
    final kyberSig = bobIdentity.sign(message: kyberPublic.serialize().toList());
    final kyberRecord = KyberPreKeyRecord.create(
      id: kyberPreKeyId,
      keyPair: kyberKeyPair,
      signature: kyberSig.toList(),
      timestamp: ts,
    );
    await bobKyberPreKeyStore.storeKyberPreKey(kyberPreKeyId, kyberRecord);

    print('预密钥生成完成（一次性 #$preKeyId + 签名 #$signedPreKeyId + Kyber #$kyberPreKeyId）');

    // ---------- 5. Bob 的公钥包（上传到服务器的内容） ----------
    final bobBundle = PreKeyBundle(
      registrationId: bobRegId,
      deviceId: bob.deviceId(),
      preKeyId: preKeyId,
      preKeyPublic: preKeyPublic.serialize(),
      signedPreKeyId: signedPreKeyId,
      signedPreKeyPublic: signedPreKeyPublic.serialize().toList(),
      signedPreKeySignature: signedPreKeySig.toList(),
      identityKey: bobIdentity.publicKey.toList(),
      kyberPreKeyId: kyberPreKeyId,
      kyberPreKeyPublic: kyberPublic.serialize().toList(),
      kyberPreKeySignature: kyberSig.toList(),
    );

    // ---------- 6. Alice 处理公钥包，建立会话（X3DH/PQXDH） ----------
    final aliceBuilder = SessionBuilder(
      localAddress: alice,
      sessionStore: aliceSessionStore,
      identityKeyStore: aliceIdentityStore,
    );
    await aliceBuilder.processPreKeyBundle(bob, bobBundle);
    print('Alice 已用 Bob 的公钥包建立会话（X3DH/PQXDH）\n');

    // ---------- 7. 会话加密器 ----------
    final aliceCipher = SessionCipher(
      localAddress: alice,
      sessionStore: aliceSessionStore,
      identityKeyStore: aliceIdentityStore,
      preKeyStore: alicePreKeyStore,
      signedPreKeyStore: aliceSignedPreKeyStore,
      kyberPreKeyStore: aliceKyberPreKeyStore,
    );
    final bobCipher = SessionCipher(
      localAddress: bob,
      sessionStore: bobSessionStore,
      identityKeyStore: bobIdentityStore,
      preKeyStore: bobPreKeyStore,
      signedPreKeyStore: bobSignedPreKeyStore,
      kyberPreKeyStore: bobKyberPreKeyStore,
    );

    // ---------- 8. 收发消息 ----------
    // A -> B 第 1 条（PreKeySignalMessage）
    const m1 = '你好 Bob，这是第一条加密消息！';
    final c1 = await aliceCipher.encrypt(bob, Uint8List.fromList(utf8.encode(m1)));
    print('A 加密 -> B');
    print('  明文: $m1');
    print('  类型: ${c1.isPreKeyMessage ? 'PreKeySignalMessage（含预钥协商）' : 'SignalMessage'}');
    final p1 = await bobCipher.decrypt(alice, c1);
    print('  解密: ${utf8.decode(p1)}');
    print('  一致: ${utf8.decode(p1) == m1}\n');

    // B -> A 回复（Double Ratchet 换向）
    const m2 = '收到！我是 Bob。';
    final c2 = await bobCipher.encrypt(alice, Uint8List.fromList(utf8.encode(m2)));
    print('B 加密 -> A');
    print('  明文: $m2');
    print('  类型: ${c2.isPreKeyMessage ? 'PreKeySignalMessage' : 'SignalMessage'}');
    final p2 = await aliceCipher.decrypt(bob, c2);
    print('  解密: ${utf8.decode(p2)}');
    print('  一致: ${utf8.decode(p2) == m2}\n');

    // A -> B 再发一条，验证 Double Ratchet 多轮推进
    const m3 = '这条验证 Double Ratchet 连续 ratchet。';
    final c3 = await aliceCipher.encrypt(bob, Uint8List.fromList(utf8.encode(m3)));
    final p3 = await bobCipher.decrypt(alice, c3);
    print('A 再加密 -> B');
    print('  明文: $m3');
    print('  解密: ${utf8.decode(p3)}');
    print('  一致: ${utf8.decode(p3) == m3}\n');

    // ---------- 9. 安全码（Safety Number） ----------
    final aliceId = Uint8List.fromList(utf8.encode('alice'));
    final bobId = Uint8List.fromList(utf8.encode('bob'));
    final aliceFp = Fingerprint(
      iterations: 5200,
      version: 2,
      localIdentifier: aliceId,
      localPublicKey: aliceIdentity.publicKey,
      remoteIdentifier: bobId,
      remotePublicKey: bobIdentity.publicKey,
    );
    final bobFp = Fingerprint(
      iterations: 5200,
      version: 2,
      localIdentifier: bobId,
      localPublicKey: bobIdentity.publicKey,
      remoteIdentifier: aliceId,
      remotePublicKey: aliceIdentity.publicKey,
    );
    final aNum = aliceFp.displayString();
    final bNum = bobFp.displayString();
    final format = (String s) {
      final buf = StringBuffer();
      for (var i = 0; i < s.length; i += 5) {
        if (i > 0) buf.write(' ');
        final end = i + 5 > s.length ? s.length : i + 5;
        buf.write(s.substring(i, end));
      }
      return buf.toString();
    };
    print('安全码校验');
    print('  Alice 视角: ${format(aNum)}');
    print('  Bob   视角: ${format(bNum)}');
    print('  双方一致: ${aNum == bNum}');

    print('\n===== 原型验证通过：加密层可跑通 =====');
  } finally {
    LibSignal.cleanup();
  }
}
