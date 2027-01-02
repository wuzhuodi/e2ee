import 'dart:convert';
import 'dart:math';

import 'package:cryptography/dart.dart' as crypto_dart;
import 'package:flutter/foundation.dart';
import 'package:libsignal/libsignal.dart';

import 'l10n/app_locale.dart';

/// 一条持久化的聊天消息。
class StoredMessage {
  StoredMessage({
    this.id,
    required this.peer,
    required this.outgoing,
    required this.text,
    required this.time,
  });

  final int? id;
  final String peer;
  final bool outgoing;
  final String text;
  final DateTime time;
}

String _bytesToHex(List<int> bytes) {
  final buf = StringBuffer();
  for (final b in bytes) {
    buf.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return buf.toString();
}

/// 从 `db_subkey` 域分离派生专用于联系人盲索引的 256 位 HMAC 密钥。
Uint8List derivePeerIndexKey(Uint8List dbSubkey) {
  final prefix = utf8.encode('e2ee/local-db-peer-hmac/v2\x00');
  final input = Uint8List(prefix.length + dbSubkey.length)
    ..setRange(0, prefix.length, prefix)
    ..setRange(prefix.length, prefix.length + dbSubkey.length, dbSubkey);
  final digest = const crypto_dart.DartSha256().hashSync(input).bytes;
  input.fillRange(0, input.length, 0);
  return Uint8List.fromList(digest);
}

/// 纯同步 RFC 2104 HMAC-SHA256，生成确定性联系人盲索引 `pt2_<64hex>`。
String hmacPeerTag(Uint8List key32, String peer) {
  const blockSize = 64;
  const sha = crypto_dart.DartSha256();
  final kBlock = Uint8List(blockSize);
  kBlock.setRange(0, min(key32.length, blockSize), key32);

  final ipad = Uint8List(blockSize);
  final opad = Uint8List(blockSize);
  for (var i = 0; i < blockSize; i++) {
    ipad[i] = kBlock[i] ^ 0x36;
    opad[i] = kBlock[i] ^ 0x5c;
  }

  final msg = utf8.encode(peer);
  final innerIn = Uint8List(blockSize + msg.length)
    ..setRange(0, blockSize, ipad)
    ..setRange(blockSize, blockSize + msg.length, msg);
  final innerHash = sha.hashSync(innerIn).bytes;

  final outerIn = Uint8List(blockSize + innerHash.length)
    ..setRange(0, blockSize, opad)
    ..setRange(blockSize, blockSize + innerHash.length, innerHash);
  final mac = sha.hashSync(outerIn).bytes;

  kBlock.fillRange(0, blockSize, 0);
  ipad.fillRange(0, blockSize, 0);
  opad.fillRange(0, blockSize, 0);
  return 'pt2_${_bytesToHex(mac)}';
}

const String dbCipherV3Prefix = 'v3:';

Uint8List dbRowAadV3(String peerTag, int direction, int timestamp) =>
    Uint8List.fromList(
      utf8.encode('e2ee/db/v3/body/$peerTag|$direction|$timestamp'),
    );

Uint8List peerFieldAad(String peerTag, int direction, int timestamp) =>
    Uint8List.fromList(
      utf8.encode('e2ee/db/v3/peer/$peerTag|$direction|$timestamp'),
    );

String encryptWith(
  Aes256GcmSiv cipher,
  String plaintext, {
  required Uint8List aad,
}) {
  final r = Random.secure();
  final nonce = Uint8List.fromList(List.generate(12, (_) => r.nextInt(256)));
  final ct = cipher.encrypt(
    plaintext: Uint8List.fromList(utf8.encode(plaintext)),
    nonce: nonce,
    associatedData: aad,
  );
  final out = Uint8List(12 + ct.length);
  out.setRange(0, 12, nonce);
  out.setRange(12, out.length, ct);
  return '$dbCipherV3Prefix${base64Encode(out)}';
}

String decryptWith(
  Aes256GcmSiv cipher,
  String encoded, {
  required Uint8List aad,
}) {
  if (!encoded.startsWith(dbCipherV3Prefix)) {
    throw FormatException(appL10n.errDbUnsupportedFormat);
  }
  final raw = base64Decode(encoded.substring(dbCipherV3Prefix.length));
  if (raw.length < 28) {
    throw FormatException(appL10n.errDbCorruptedCiphertext);
  }
  final nonce = Uint8List.fromList(raw.sublist(0, 12));
  final ct = Uint8List.fromList(raw.sublist(12));
  final pt = cipher.decrypt(ciphertext: ct, nonce: nonce, associatedData: aad);
  return utf8.decode(pt);
}
