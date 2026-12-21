import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:libsignal/libsignal.dart';

/// 附件端到端加密结果：服务端仅收到 ciphertext，不知晓密钥、文件名与明文。
class EncryptedAttachment {
  const EncryptedAttachment({
    required this.ciphertext,
    required this.keyBase64,
    required this.nonceBase64,
  });

  final Uint8List ciphertext;
  final String keyBase64;
  final String nonceBase64;
}

/// 使用 AES-256-GCM-SIV 加密视频/文件字节，生成随机 32 字节密钥与 12 字节 nonce。
EncryptedAttachment encryptAttachmentBytes(Uint8List plaintext) {
  final r = Random.secure();
  final key = Uint8List.fromList(List.generate(32, (_) => r.nextInt(256)));
  final nonce = Uint8List.fromList(List.generate(12, (_) => r.nextInt(256)));
  final cipher = Aes256GcmSiv(key: key);
  final ct = cipher.encrypt(
    plaintext: plaintext,
    nonce: nonce,
    associatedData: Uint8List(0),
  );
  return EncryptedAttachment(
    ciphertext: ct,
    keyBase64: base64Encode(key),
    nonceBase64: base64Encode(nonce),
  );
}

/// 使用 Signal 通道传来的密钥与 nonce 解密下载回来的附件密文。
Uint8List decryptAttachmentBytes({
  required Uint8List ciphertext,
  required String keyBase64,
  required String nonceBase64,
}) {
  final key = Uint8List.fromList(base64Decode(keyBase64));
  final nonce = Uint8List.fromList(base64Decode(nonceBase64));
  final cipher = Aes256GcmSiv(key: key);
  return cipher.decrypt(
    ciphertext: ciphertext,
    nonce: nonce,
    associatedData: Uint8List(0),
  );
}
