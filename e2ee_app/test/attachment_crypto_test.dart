import 'dart:io';
import 'dart:typed_data';

import 'package:e2ee_app/attachment_crypto.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libsignal/libsignal.dart';

void main() {
  setUpAll(() async {
    await LibSignal.init();
  });
  test('v1 single-shot encrypt/decrypt round-trip', () {
    final plain = Uint8List.fromList(List.generate(4096, (i) => i % 251));
    final enc = encryptAttachmentBytes(plain);
    expect(enc.encVersion, 1);
    expect(isChunkedAttachmentHeader(enc.ciphertext), isFalse);

    final dec = decryptAttachmentBytesAuto(
      ciphertext: enc.ciphertext,
      keyBase64: enc.keyBase64,
      nonceBase64: enc.nonceBase64,
    );
    expect(dec, plain);
  });

  test('v2 chunked encrypt/decrypt round-trip and tamper detection', () {
    // 跨越 3 个 chunk（自定义 1024 字节 chunkSize）
    final plain = Uint8List.fromList(List.generate(2500, (i) => (i * 17) & 0xFF));
    final enc = encryptAttachmentChunkedBytes(plain, chunkSize: 1024);
    expect(enc.encVersion, 2);
    expect(isChunkedAttachmentHeader(enc.ciphertext), isTrue);

    final dec = decryptAttachmentBytesAuto(
      ciphertext: enc.ciphertext,
      keyBase64: enc.keyBase64,
      nonceBase64: enc.nonceBase64,
    );
    expect(dec, plain);

    // 篡改密文中的 1 个字节必须抛异常
    final tampered = Uint8List.fromList(enc.ciphertext);
    tampered[tampered.length - 1] ^= 0x01;
    expect(
      () => decryptAttachmentBytesAuto(
        ciphertext: tampered,
        keyBase64: enc.keyBase64,
        nonceBase64: enc.nonceBase64,
      ),
      throwsA(anything),
    );
  });

  test('v2 streaming file encrypt/decrypt in Isolate', () async {
    final dir = await Directory.systemTemp.createTemp('e2ee_att_test_');
    try {
      final inFile = File('${dir.path}/input.bin');
      final encFile = File('${dir.path}/encrypted.bin');
      final outFile = File('${dir.path}/output.bin');

      final data = Uint8List.fromList(List.generate(15000, (i) => (i * 31) & 0xFF));
      await inFile.writeAsBytes(data);

      final meta = await encryptAttachmentFileToTemp(
        inputPath: inFile.path,
        outputPath: encFile.path,
        chunkSize: 4096,
      );
      expect(meta.encVersion, 2);
      expect(await encFile.exists(), isTrue);

      await decryptAttachmentFileToFile(
        encryptedPath: encFile.path,
        outputPath: outFile.path,
        keyBase64: meta.keyBase64,
        nonceBase64: meta.nonceBase64,
      );
      final restored = await outFile.readAsBytes();
      expect(restored, data);
    } finally {
      await dir.delete(recursive: true);
    }
  });

  test('M-10: decryptAttachmentBytesAuto enforces memory ceiling for v1 and v2', () {
    final plain = Uint8List.fromList(List.generate(4096, (i) => i % 251));
    final v1 = encryptAttachmentBytes(plain);
    expect(
      () => decryptAttachmentBytesAuto(
        ciphertext: v1.ciphertext,
        keyBase64: v1.keyBase64,
        nonceBase64: v1.nonceBase64,
        maxOutputBytes: 1024,
      ),
      throwsFormatException,
    );

    final v2 = encryptAttachmentChunkedBytes(plain, chunkSize: 1024);
    expect(
      () => decryptAttachmentBytesAuto(
        ciphertext: v2.ciphertext,
        keyBase64: v2.keyBase64,
        nonceBase64: v2.nonceBase64,
        maxOutputBytes: 2048,
      ),
      throwsFormatException,
    );
  });
}
