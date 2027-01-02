import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math';
import 'dart:typed_data';

import 'package:libsignal/libsignal.dart';

import 'l10n/app_locale.dart';

/// 分块流式附件加密（v2）魔数头："E2EECHK1"。
final Uint8List kChunkedAttachmentMagic =
    Uint8List.fromList(utf8.encode('E2EECHK1'));

/// 默认单块明文大小：512 KiB。
const int kDefaultAttachmentChunkSize = 512 * 1024;

/// 合法分块明文大小边界：1 KiB ~ 4 MiB（防止畸形文件头触发 OOM 或异常分配）。
const int kMinAttachmentChunkSize = 1024;
const int kMaxAttachmentChunkSize = 4 * 1024 * 1024;

/// v1 整块模式内存解密体积上限：20 MiB（超出请使用 v2 分块流式加密，避免移动端 OOM）。
const int kMaxV1InMemoryDecryptBytes = 20 * 1024 * 1024;

void _validateChunkSize(int chunkSize) {
  if (chunkSize < kMinAttachmentChunkSize ||
      chunkSize > kMaxAttachmentChunkSize) {
    throw RangeError.range(
      chunkSize,
      kMinAttachmentChunkSize,
      kMaxAttachmentChunkSize,
      'chunkSize',
    );
  }
}

/// 附件端到端加密结果（内存态 v1，或流式 v2 仅返回元数据）。
class EncryptedAttachment {
  const EncryptedAttachment({
    required this.ciphertext,
    required this.keyBase64,
    required this.nonceBase64,
    this.encVersion = 1,
  });

  final Uint8List ciphertext;
  final String keyBase64;
  final String nonceBase64;
  final int encVersion;
}

/// 流式文件加密结果（v2：密文已直接写入 [encryptedFile]）。
class EncryptedAttachmentFile {
  const EncryptedAttachmentFile({
    required this.encryptedFile,
    required this.keyBase64,
    required this.nonceBase64,
    required this.encVersion,
    required this.ciphertextSize,
  });

  final File encryptedFile;
  final String keyBase64;
  final String nonceBase64;
  final int encVersion;
  final int ciphertextSize;
}

/// 判断字节头是否为 v2 分块格式。
bool isChunkedAttachmentHeader(Uint8List bytes) {
  if (bytes.length < kChunkedAttachmentMagic.length + 4) return false;
  for (var i = 0; i < kChunkedAttachmentMagic.length; i++) {
    if (bytes[i] != kChunkedAttachmentMagic[i]) return false;
  }
  return true;
}

/// v2 分块格式 AAD 中的 32 位块序号上限（保持与已发布 v2 线缆格式兼容；后续 v3 升级再扩为 64 位）。
const int _kMaxV2ChunkIndex = 0xFFFFFFFF;

Uint8List _deriveChunkNonce(Uint8List baseNonce, int chunkIndex) {
  if (chunkIndex < 0 || chunkIndex > _kMaxV2ChunkIndex) {
    throw RangeError.range(chunkIndex, 0, _kMaxV2ChunkIndex, 'chunkIndex');
  }
  final out = Uint8List.fromList(baseNonce);
  // 将 chunkIndex 以大端序 XOR 到 12 字节 nonce 的后 8 字节（使用整数整除避免 JS 32 位有符号位移截断）
  var idx = chunkIndex;
  for (var i = 11; i >= 4; i--) {
    out[i] ^= (idx & 0xFF);
    idx = idx ~/ 256;
  }
  return out;
}

Uint8List _chunkAad(int chunkIndex, bool isFinal) {
  if (chunkIndex < 0 || chunkIndex > _kMaxV2ChunkIndex) {
    throw RangeError.range(chunkIndex, 0, _kMaxV2ChunkIndex, 'chunkIndex');
  }
  final prefix = utf8.encode('e2ee/att/v2/');
  final bd = ByteData(prefix.length + 5);
  for (var i = 0; i < prefix.length; i++) {
    bd.setUint8(i, prefix[i]);
  }
  // v2 协议固定 32 位无符号大端序块号（最大支持约 2 PiB 单文件），下一次协议大版本升级时统一扩为 64 位
  bd.setUint32(prefix.length, chunkIndex, Endian.big);
  bd.setUint8(prefix.length + 4, isFinal ? 1 : 0);
  return bd.buffer.asUint8List();
}

/// 使用 AES-256-GCM-SIV 加密视频/文件字节（v1 整块模式，兼容 v1.2.0 客户端）。
EncryptedAttachment encryptAttachmentBytes(Uint8List plaintext) {
  final r = Random.secure();
  final key = Uint8List.fromList(List.generate(32, (_) => r.nextInt(256)));
  final nonce = Uint8List.fromList(List.generate(12, (_) => r.nextInt(256)));
  try {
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
      encVersion: 1,
    );
  } finally {
    key.fillRange(0, key.length, 0);
    nonce.fillRange(0, nonce.length, 0);
  }
}

/// 在后台 Isolate 中执行 v1 整块加密，避免大附件阻塞 UI 线程。
Future<EncryptedAttachment> encryptAttachmentBytesAsync(Uint8List plaintext) {
  return Isolate.run(() async {
    await LibSignal.init();
    return encryptAttachmentBytes(plaintext);
  });
}

/// 使用 Signal 通道传来的密钥与 nonce 解密下载回来的 v1 附件密文（内置内存体积上限保护）。
Uint8List decryptAttachmentBytes({
  required Uint8List ciphertext,
  required String keyBase64,
  required String nonceBase64,
  int maxPlaintextBytes = kMaxV1InMemoryDecryptBytes,
}) {
  if (ciphertext.length > maxPlaintextBytes + 16) {
    throw FormatException(appL10n.errAttachmentExceedsMemoryDecrypt);
  }
  final key = Uint8List.fromList(base64Decode(keyBase64));
  final nonce = Uint8List.fromList(base64Decode(nonceBase64));
  try {
    final cipher = Aes256GcmSiv(key: key);
    return cipher.decrypt(
      ciphertext: ciphertext,
      nonce: nonce,
      associatedData: Uint8List(0),
    );
  } finally {
    key.fillRange(0, key.length, 0);
    nonce.fillRange(0, nonce.length, 0);
  }
}

/// v2 流式分块加密（内存态字节版本，供测试与中小附件使用）。
EncryptedAttachment encryptAttachmentChunkedBytes(
  Uint8List plaintext, {
  int chunkSize = kDefaultAttachmentChunkSize,
}) {
  _validateChunkSize(chunkSize);
  final r = Random.secure();
  final key = Uint8List.fromList(List.generate(32, (_) => r.nextInt(256)));
  final baseNonce = Uint8List.fromList(List.generate(12, (_) => r.nextInt(256)));
  try {
    final cipher = Aes256GcmSiv(key: key);

    final out = BytesBuilder(copy: false);
    out.add(kChunkedAttachmentMagic);
    final headerMeta = ByteData(4)..setUint32(0, chunkSize, Endian.big);
    out.add(headerMeta.buffer.asUint8List());

    var offset = 0;
    var chunkIndex = 0;
    while (true) {
      final end = (offset + chunkSize) > plaintext.length
          ? plaintext.length
          : (offset + chunkSize);
      final isFinal = end >= plaintext.length;
      final slice = Uint8List.sublistView(plaintext, offset, end);
      final ct = cipher.encrypt(
        plaintext: slice,
        nonce: _deriveChunkNonce(baseNonce, chunkIndex),
        associatedData: _chunkAad(chunkIndex, isFinal),
      );
      final lenBytes = ByteData(4)..setUint32(0, ct.length, Endian.big);
      out.add(lenBytes.buffer.asUint8List());
      out.add(ct);

      if (isFinal) break;
      offset = end;
      chunkIndex++;
    }

    return EncryptedAttachment(
      ciphertext: out.takeBytes(),
      keyBase64: base64Encode(key),
      nonceBase64: base64Encode(baseNonce),
      encVersion: 2,
    );
  } finally {
    key.fillRange(0, key.length, 0);
    baseNonce.fillRange(0, baseNonce.length, 0);
  }
}

/// 自动识别 v2（E2EECHK1）或 v1 整块密文并解密（内存态，严格限制输出体积防止 OOM；大文件请使用 `decryptAttachmentFileToFile`）。
Uint8List decryptAttachmentBytesAuto({
  required Uint8List ciphertext,
  required String keyBase64,
  required String nonceBase64,
  int maxOutputBytes = kMaxV1InMemoryDecryptBytes,
}) {
  if (!isChunkedAttachmentHeader(ciphertext)) {
    return decryptAttachmentBytes(
      ciphertext: ciphertext,
      keyBase64: keyBase64,
      nonceBase64: nonceBase64,
      maxPlaintextBytes: maxOutputBytes,
    );
  }
  final chunkSize = ByteData.sublistView(
    ciphertext,
    kChunkedAttachmentMagic.length,
    kChunkedAttachmentMagic.length + 4,
  ).getUint32(0, Endian.big);
  if (chunkSize < kMinAttachmentChunkSize ||
      chunkSize > kMaxAttachmentChunkSize) {
    throw FormatException(appL10n.errAttachmentInvalidChunkHeader);
  }

  final key = Uint8List.fromList(base64Decode(keyBase64));
  final baseNonce = Uint8List.fromList(base64Decode(nonceBase64));
  try {
    final cipher = Aes256GcmSiv(key: key);

    final out = BytesBuilder(copy: false);
    var totalPlainBytes = 0;
    var offset = kChunkedAttachmentMagic.length + 4;
    var chunkIndex = 0;
    var sawFinal = false;

    while (offset < ciphertext.length) {
      if (offset + 4 > ciphertext.length) {
        throw FormatException(appL10n.errAttachmentTruncatedLength);
      }
      final ctLen = ByteData.sublistView(ciphertext, offset, offset + 4)
          .getUint32(0, Endian.big);
      offset += 4;
      if (ctLen < 16 ||
          ctLen > chunkSize + 16 ||
          offset + ctLen > ciphertext.length) {
        throw FormatException(appL10n.errAttachmentInvalidChunkCiphertext);
      }
      final expectedPlainLen = ctLen - 16;
      if (expectedPlainLen > maxOutputBytes - totalPlainBytes) {
        throw FormatException(appL10n.errAttachmentExceedsMemoryDecrypt);
      }
      final ctSlice = Uint8List.sublistView(ciphertext, offset, offset + ctLen);
      offset += ctLen;
      final isFinal = offset >= ciphertext.length;
      final pt = cipher.decrypt(
        ciphertext: ctSlice,
        nonce: _deriveChunkNonce(baseNonce, chunkIndex),
        associatedData: _chunkAad(chunkIndex, isFinal),
      );
      totalPlainBytes += pt.length;
      out.add(pt);
      if (isFinal) {
        sawFinal = true;
        break;
      }
      chunkIndex++;
    }
    if (!sawFinal) {
      throw FormatException(appL10n.errAttachmentMissingFinalChunk);
    }
    return out.takeBytes();
  } finally {
    key.fillRange(0, key.length, 0);
    baseNonce.fillRange(0, baseNonce.length, 0);
  }
}

/// 在后台 Isolate 中执行自动识别版本的内存态解密。
Future<Uint8List> decryptAttachmentBytesAutoAsync({
  required Uint8List ciphertext,
  required String keyBase64,
  required String nonceBase64,
}) {
  final lang = AppLocaleController.instance.language;
  return Isolate.run(() async {
    AppLocaleController.instance.previewLanguage(lang);
    await LibSignal.init();
    return decryptAttachmentBytesAuto(
      ciphertext: ciphertext,
      keyBase64: keyBase64,
      nonceBase64: nonceBase64,
    );
  });
}

/// 流式将磁盘明文文件按 512 KiB 分块加密到 [outputPath]（在后台 Isolate 中执行，内存占用 O(chunkSize)）。
Future<EncryptedAttachmentFile> encryptAttachmentFileToTemp({
  required String inputPath,
  required String outputPath,
  int chunkSize = kDefaultAttachmentChunkSize,
}) async {
  _validateChunkSize(chunkSize);
  final res = await Isolate.run(() async {
    await LibSignal.init();
    final r = Random.secure();
    final key = Uint8List.fromList(List.generate(32, (_) => r.nextInt(256)));
    final baseNonce =
        Uint8List.fromList(List.generate(12, (_) => r.nextInt(256)));
    final cipher = Aes256GcmSiv(key: key);

    RandomAccessFile? inFile;
    RandomAccessFile? outFile;
    var totalWritten = 0;
    var succeeded = false;
    try {
      inFile = File(inputPath).openSync(mode: FileMode.read);
      outFile = File(outputPath).openSync(mode: FileMode.write);
      final totalLen = inFile.lengthSync();
      outFile.writeFromSync(kChunkedAttachmentMagic);
      final headerMeta = ByteData(4)..setUint32(0, chunkSize, Endian.big);
      outFile.writeFromSync(headerMeta.buffer.asUint8List());
      totalWritten += kChunkedAttachmentMagic.length + 4;

      var readTotal = 0;
      var chunkIndex = 0;
      while (true) {
        final buf = inFile.readSync(chunkSize);
        readTotal += buf.length;
        final isFinal = readTotal >= totalLen || buf.isEmpty;
        final ct = cipher.encrypt(
          plaintext: buf,
          nonce: _deriveChunkNonce(baseNonce, chunkIndex),
          associatedData: _chunkAad(chunkIndex, isFinal),
        );
        final lenBytes = ByteData(4)..setUint32(0, ct.length, Endian.big);
        outFile.writeFromSync(lenBytes.buffer.asUint8List());
        outFile.writeFromSync(ct);
        totalWritten += 4 + ct.length;
        if (isFinal) break;
        chunkIndex++;
      }
      outFile.flushSync();
      succeeded = true;
      return (
        keyBase64: base64Encode(key),
        nonceBase64: base64Encode(baseNonce),
        size: totalWritten,
      );
    } finally {
      key.fillRange(0, key.length, 0);
      baseNonce.fillRange(0, baseNonce.length, 0);
      try {
        inFile?.closeSync();
      } catch (_) {}
      try {
        outFile?.closeSync();
      } catch (_) {}
      if (!succeeded) {
        try {
          final out = File(outputPath);
          if (out.existsSync()) out.deleteSync();
        } catch (_) {}
      }
    }
  });

  return EncryptedAttachmentFile(
    encryptedFile: File(outputPath),
    keyBase64: res.keyBase64,
    nonceBase64: res.nonceBase64,
    encVersion: 2,
    ciphertextSize: res.size,
  );
}

/// 流式解密磁盘密文文件到 [outputPath]（自动兼容 v2 分块与 v1 整块，在后台 Isolate 中执行）。
Future<void> decryptAttachmentFileToFile({
  required String encryptedPath,
  required String outputPath,
  required String keyBase64,
  required String nonceBase64,
}) async {
  final l10n = appL10n;
  final errLegacyTooLarge = l10n.errLegacyAttachmentExceedsMemory;
  final errBadChunkHeader = l10n.errAttachmentInvalidChunkHeader;
  final errTruncatedLen = l10n.errAttachmentTruncatedLength;
  final errBadChunkCt = l10n.errAttachmentInvalidChunkCiphertext;
  final errMissingFinal = l10n.errAttachmentMissingFinalChunk;
  final errExceedsMem = l10n.errAttachmentExceedsMemoryDecrypt;
  await Isolate.run(() async {
    await LibSignal.init();
    RandomAccessFile? inFile;
    RandomAccessFile? outFile;
    var succeeded = false;
    try {
      inFile = File(encryptedPath).openSync(mode: FileMode.read);
      outFile = File(outputPath).openSync(mode: FileMode.write);
      final totalLen = inFile.lengthSync();
      final headerProbe = inFile.readSync(kChunkedAttachmentMagic.length + 4);
      if (!isChunkedAttachmentHeader(headerProbe)) {
        // v1 整块兼容：严格限制单次整文件入内存体积（含 16 字节 GCM-SIV 认证标签），避免 OOM
        if (totalLen > kMaxV1InMemoryDecryptBytes + 16) {
          throw FormatException(errLegacyTooLarge);
        }
        inFile.setPositionSync(0);
        final allCt = inFile.readSync(totalLen);
        if (allCt.length > kMaxV1InMemoryDecryptBytes + 16) {
          throw FormatException(errExceedsMem);
        }
        final pt = decryptAttachmentBytes(
          ciphertext: allCt,
          keyBase64: keyBase64,
          nonceBase64: nonceBase64,
        );
        outFile.writeFromSync(pt);
        outFile.flushSync();
        succeeded = true;
        return;
      }

      final chunkSize = ByteData.sublistView(
        headerProbe,
        kChunkedAttachmentMagic.length,
        kChunkedAttachmentMagic.length + 4,
      ).getUint32(0, Endian.big);
      if (chunkSize < kMinAttachmentChunkSize ||
          chunkSize > kMaxAttachmentChunkSize) {
        throw FormatException(errBadChunkHeader);
      }

      final key = Uint8List.fromList(base64Decode(keyBase64));
      final baseNonce = Uint8List.fromList(base64Decode(nonceBase64));
      try {
        final cipher = Aes256GcmSiv(key: key);

        var offset = headerProbe.length;
        var chunkIndex = 0;
        var sawFinal = false;

        while (offset < totalLen) {
          final lenBuf = inFile.readSync(4);
          if (lenBuf.length < 4) {
            throw FormatException(errTruncatedLen);
          }
          offset += 4;
          final ctLen = ByteData.sublistView(lenBuf).getUint32(0, Endian.big);
          if (ctLen < 16 || ctLen > chunkSize + 16 || offset + ctLen > totalLen) {
            throw FormatException(errBadChunkCt);
          }
          final ct = inFile.readSync(ctLen);
          if (ct.length != ctLen) {
            throw FormatException(errBadChunkCt);
          }
          offset += ct.length;
          final isFinal = offset >= totalLen;
          final pt = cipher.decrypt(
            ciphertext: ct,
            nonce: _deriveChunkNonce(baseNonce, chunkIndex),
            associatedData: _chunkAad(chunkIndex, isFinal),
          );
          outFile.writeFromSync(pt);
          if (isFinal) {
            sawFinal = true;
            break;
          }
          chunkIndex++;
        }
        if (!sawFinal) {
          throw FormatException(errMissingFinal);
        }
        outFile.flushSync();
        succeeded = true;
      } finally {
        key.fillRange(0, key.length, 0);
        baseNonce.fillRange(0, baseNonce.length, 0);
      }
    } finally {
      try {
        inFile?.closeSync();
      } catch (_) {}
      try {
        outFile?.closeSync();
      } catch (_) {}
      if (!succeeded) {
        try {
          final out = File(outputPath);
          if (out.existsSync()) out.deleteSync();
        } catch (_) {}
      }
    }
  });
}
