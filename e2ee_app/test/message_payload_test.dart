import 'dart:convert';
import 'dart:typed_data';

import 'package:e2ee_app/attachment_crypto.dart';
import 'package:e2ee_app/message_payload.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libsignal/libsignal.dart';

void main() {
  group('MessagePayload', () {
    test('plain text roundtrip preserves text', () {
      final p = MessagePayload.decode('你好，世界');
      expect(p.isImage, isFalse);
      expect(p.text, '你好，世界');
      expect(p.imageBytes, isNull);
    });

    test('arbitrary user JSON without envelope stays plain text', () {
      const raw = '{"type":"image","text":"not an envelope"}';
      final p = MessagePayload.decode(raw);
      expect(p.isImage, isFalse);
      expect(p.text, raw);
    });

    test('image encode and decode roundtrip preserves bytes and metadata', () {
      final bytes = Uint8List.fromList([0xFF, 0xD8, 0xFF, 0xE0, 1, 2, 3, 4]);
      final wire = MessagePayload.encodeImage(
        bytes: bytes,
        mime: 'image/jpeg',
        name: 'photo.jpg',
      );
      final decoded = MessagePayload.decode(wire);

      expect(decoded.isImage, isTrue);
      expect(decoded.text, '[图片]');
      expect(decoded.imageBytes, bytes);
      expect(decoded.imageMime, 'image/jpeg');
      expect(decoded.imageName, 'photo.jpg');
    });

    test('rejects invalid or empty image payload cleanly', () {
      final emptyData = jsonEncode({
        MessagePayload.envelopeKey: MessagePayload.version,
        'type': 'image',
        'data': '',
      });
      final decoded = MessagePayload.decode(emptyData);
      expect(decoded.isImage, isFalse);
      expect(decoded.text, '[图片消息无效]');

      // M-7: 超大 Base64 载荷应在 base64Decode 前直接拦截，不会触发解码开销
      final hugeInvalid = jsonEncode({
        MessagePayload.envelopeKey: MessagePayload.version,
        'type': 'image',
        'data': '!' * (MessagePayload.maxImageBytes * 2),
      });
      final decodedHuge = MessagePayload.decode(hugeInvalid);
      expect(decodedHuge.isImage, isFalse);
      expect(decodedHuge.text, '[图片消息损坏或过大]');
    });

    test('group text encode/decode and attachSender roundtrip', () {
      final wire = MessagePayload.encodeText(
        '群里好',
        groupId: 'g123',
        groupName: '测试群',
      );
      final withSender = MessagePayload.attachSender(wire, '2');
      final decoded = MessagePayload.decode(withSender);

      expect(decoded.kind, MessageKind.text);
      expect(decoded.text, '群里好');
      expect(decoded.isGroup, isTrue);
      expect(decoded.groupId, 'g123');
      expect(decoded.groupName, '测试群');
      expect(decoded.sender, '2');
    });

    test('video and file attachment encode/decode roundtrip', () {
      final videoWire = MessagePayload.encodeAttachment(
        isVideo: true,
        attachmentId: 'a1b2c3d4',
        key: 'k123',
        nonce: 'n123',
        name: 'clip.mp4',
        mime: 'video/mp4',
        size: 123456,
        groupId: 'g1',
        groupName: '群A',
      );
      final v = MessagePayload.decode(videoWire);
      expect(v.isVideo, isTrue);
      expect(v.isAttachment, isTrue);
      expect(v.attachmentId, 'a1b2c3d4');
      expect(v.imageName, 'clip.mp4');
      expect(v.fileSize, 123456);
      expect(v.groupId, 'g1');

      final fileWire = MessagePayload.encodeAttachment(
        isVideo: false,
        attachmentId: 'f9e8d7c6',
        key: 'k999',
        nonce: 'n999',
        name: 'report.pdf',
        mime: 'application/pdf',
        size: 4096,
      );
      final f = MessagePayload.decode(fileWire);
      expect(f.isFile, isTrue);
      expect(f.isVideo, isFalse);
      expect(f.isGroup, isFalse);
      expect(f.attachmentId, 'f9e8d7c6');
      expect(f.imageName, 'report.pdf');
      expect(f.fileSize, 4096);
    });

    test('attachment AES-256-GCM-SIV encrypt and decrypt roundtrip', () async {
      await LibSignal.init();
      final plain = Uint8List.fromList(List.generate(4096, (i) => i % 251));
      final enc = encryptAttachmentBytes(plain);
      expect(enc.ciphertext, isNot(equals(plain)));
      final dec = decryptAttachmentBytes(
        ciphertext: enc.ciphertext,
        keyBase64: enc.keyBase64,
        nonceBase64: enc.nonceBase64,
      );
      expect(dec, plain);
    });
  });
}
