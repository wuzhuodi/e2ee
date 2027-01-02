import 'dart:typed_data';

import 'package:e2ee_app/image_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

void main() {
  group('prepareImageForSending', () {
    test('resizes oversized image and converts to compact JPEG', () async {
      final large = img.Image(width: 2400, height: 1800);
      for (var y = 0; y < large.height; y++) {
        for (var x = 0; x < large.width; x++) {
          large.setPixelRgb(x, y, (x * 7) % 256, (y * 11) % 256, (x + y) % 256);
        }
      }
      final rawPng = Uint8List.fromList(img.encodePng(large));

      final prepared = await prepareImageForSending(rawPng, filename: 'big.png');

      expect(prepared.mime, 'image/jpeg');
      expect(prepared.name, 'big.jpg');
      expect(prepared.bytes.length, lessThanOrEqualTo(750 * 1024));

      final outImg = img.decodeImage(prepared.bytes);
      expect(outImg, isNotNull);
      expect(outImg!.width, 1600);
      expect(outImg.height, 1200);
    });

    test('re-encodes small PNG cleanly while preserving PNG format', () async {
      final small = img.Image(width: 32, height: 32);
      small.setPixelRgba(10, 10, 12, 200, 150, 128);
      final rawPng = Uint8List.fromList(img.encodePng(small));

      final prepared = await prepareImageForSending(rawPng, filename: 'icon.png');

      expect(prepared.mime, 'image/png');
      expect(prepared.name, 'icon.png');
      final outDecoded = img.decodeImage(prepared.bytes);
      expect(outDecoded, isNotNull);
      expect(outDecoded!.width, 32);
      expect(outDecoded.height, 32);
    });

    test('strips EXIF metadata from small JPEG instead of passing raw bytes through',
        () async {
      final photo = img.Image(width: 64, height: 64);
      photo.exif.imageIfd['Software'] = 'SecretCameraDevice-Serial9988';
      photo.exif.imageIfd['Artist'] = 'PrivateAuthorName';
      final rawJpgWithExif = Uint8List.fromList(img.encodeJpg(photo, quality: 90));
      expect(rawJpgWithExif.length, lessThan(400 * 1024));

      // 确认原始小体积 JPEG 内确实带有 EXIF 字段
      final beforeStr = String.fromCharCodes(rawJpgWithExif);
      expect(beforeStr, contains('SecretCameraDevice'));

      final prepared =
          await prepareImageForSending(rawJpgWithExif, filename: 'photo.jpg');
      expect(prepared.mime, 'image/jpeg');

      final afterStr = String.fromCharCodes(prepared.bytes);
      expect(afterStr, isNot(contains('SecretCameraDevice')));
      expect(afterStr, isNot(contains('PrivateAuthorName')));
    });

    test('throws FormatException on empty or invalid bytes', () async {
      await expectLater(
        () => prepareImageForSending(Uint8List(0)),
        throwsFormatException,
      );
      await expectLater(
        () => prepareImageForSending(Uint8List.fromList([1, 2, 3, 4, 5])),
        throwsFormatException,
      );
    });

    test('M-11: rejects decompression bomb PNG header exceeding 40 MP before decoding',
        () async {
      // 1) 10000x10000 = 100 MP（低于 package:image 内置 256 MP 上限，验证本应用 40 MP 预检生效）
      final bomb100mp = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, // PNG signature
        0x00, 0x00, 0x00, 0x0D, // IHDR length = 13
        0x49, 0x48, 0x44, 0x52, // 'IHDR'
        0x00, 0x00, 0x27, 0x10, // width = 10000
        0x00, 0x00, 0x27, 0x10, // height = 10000
        0x08, 0x02, 0x00, 0x00, 0x00, // 8-bit RGB
        0x00, 0x00, 0x00, 0x00, // CRC placeholder
      ]);
      await expectLater(
        () => prepareImageForSending(bomb100mp, filename: 'bomb100.png'),
        throwsFormatException,
      );
      // 2) 20000x20000 = 400 MP（同时覆盖库级 ImageException 转换）
      final bomb400mp = Uint8List.fromList([
        0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
        0x00, 0x00, 0x00, 0x0D,
        0x49, 0x48, 0x44, 0x52,
        0x00, 0x00, 0x4E, 0x20, // width = 20000
        0x00, 0x00, 0x4E, 0x20, // height = 20000
        0x08, 0x02, 0x00, 0x00, 0x00,
        0x00, 0x00, 0x00, 0x00,
      ]);
      await expectLater(
        () => prepareImageForSending(bomb400mp, filename: 'bomb400.png'),
        throwsFormatException,
      );
    });
  });
}
