import 'dart:isolate';
import 'dart:typed_data';

import 'package:image/image.dart' as img;

import 'l10n/app_locale.dart';

/// 预处理后准备加密发送的图片数据。
class PreparedImage {
  const PreparedImage({
    required this.bytes,
    required this.mime,
    required this.name,
  });

  final Uint8List bytes;
  final String mime;
  final String name;
}

/// 跨平台图片压缩、方向烘焙与 EXIF/XMP/IPTC 隐私元数据剥离（在后台 Isolate 执行，避免阻塞 UI）。
///
/// - 小体积 GIF（<= 750 KB）保留动画帧，但剥离其中的 Comment / XMP 元数据扩展块；
/// - 非 GIF 静态图片一律不再原样直通：先烘焙旋转方向并清空 EXIF 数据，
///   小尺寸无损 PNG 重新编码为纯净 PNG（保留透明度且体积 <= 400 KB），
///   其余静态图统一缩放（最长边 <= 1600px）并重新编码为纯净 JPEG（<= 750 KB），
///   彻底杜绝拍摄 GPS 经纬度、设备序列号、拍摄时间等隐私信息外泄。
Future<PreparedImage> prepareImageForSending(
  Uint8List rawBytes, {
  String filename = 'image.jpg',
}) {
  final l10n = appL10n;
  final errs = (
    unsupported: l10n.errImageUnsupportedOrCorrupt,
    highResOrCorrupt: l10n.errImageTooHighResOrCorrupt,
    highRes: l10n.errImageTooHighRes,
    empty: l10n.errImageEmpty,
    tooLarge: l10n.errImageTooLargeAfterCompress,
  );
  return Isolate.run(() => _prepareSync(rawBytes, filename, errs));
}

typedef _ImageErrs = ({
  String unsupported,
  String highResOrCorrupt,
  String highRes,
  String empty,
  String tooLarge,
});

const int _cleanPngMaxBytes = 400 * 1024;
const int _targetMaxBytes = 750 * 1024;
const int _hardMaxBytes = 1024 * 1024;
const int _maxDimension = 1600;
const int _maxDecodedPixels = 40 * 1000 * 1000; // 40 MP 像素预算，防止解压炸弹 OOM
const int _maxSingleDimension = 16384;

/// 完整像素解码前先仅解析图片头尺寸，防止极小压缩包展开为超高分辨率位图耗尽内存。
img.Decoder _validateImageHeaderBeforeDecode(
  Uint8List rawBytes,
  _ImageErrs errs,
) {
  final decoder = img.findDecoderForData(rawBytes);
  if (decoder == null) {
    throw FormatException(errs.unsupported);
  }
  final img.DecodeInfo? info;
  try {
    info = decoder.startDecode(rawBytes);
  } on img.ImageException {
    throw FormatException(errs.highResOrCorrupt);
  }
  if (info == null || info.width <= 0 || info.height <= 0) {
    throw FormatException(errs.unsupported);
  }
  if (info.width > _maxSingleDimension ||
      info.height > _maxSingleDimension ||
      info.width * info.height > _maxDecodedPixels) {
    throw FormatException(errs.highRes);
  }
  return decoder;
}

PreparedImage _prepareSync(
  Uint8List rawBytes,
  String filename,
  _ImageErrs errs,
) {
  if (rawBytes.isEmpty) {
    throw FormatException(errs.empty);
  }

  final detectedMime = _detectMime(rawBytes);
  if (detectedMime == 'image/gif' && rawBytes.length <= _targetMaxBytes) {
    final strippedGif = _stripGifMetadataExtensions(rawBytes);
    if (strippedGif != null) {
      return PreparedImage(
        bytes: strippedGif,
        mime: 'image/gif',
        name: _withExtension(filename, '.gif'),
      );
    }
    // GIF 块解析失败时绝不原样透传可能含 Comment/XMP 的字节，转入全量重编码路径（不可解码则抛 FormatException）
  }

  final decoder = _validateImageHeaderBeforeDecode(rawBytes, errs);
  final decoded = decoder.decodeFrame(0) ?? img.decodeImage(rawBytes);
  if (decoded == null) {
    throw FormatException(errs.unsupported);
  }

  // 烘焙方向后立即清空内存图像对象携带的一切 EXIF 元数据段
  final oriented = img.bakeOrientation(decoded)..exif = img.ExifData();
  final needsResize =
      oriented.width > _maxDimension || oriented.height > _maxDimension;

  // 对未超尺寸的 PNG 先尝试重新编码为无元数据的纯净 PNG，兼顾透明图标与截图文字清晰度
  if (detectedMime == 'image/png' && !needsResize) {
    final cleanPng = Uint8List.fromList(img.encodePng(oriented));
    if (cleanPng.length <= _cleanPngMaxBytes) {
      return PreparedImage(
        bytes: cleanPng,
        mime: 'image/png',
        name: _withExtension(filename, '.png'),
      );
    }
  }

  var current = _resizeIfNeeded(oriented, _maxDimension)..exif = img.ExifData();

  var encoded = Uint8List.fromList(img.encodeJpg(current, quality: 82));
  if (encoded.length > _targetMaxBytes) {
    encoded = Uint8List.fromList(img.encodeJpg(current, quality: 65));
  }
  if (encoded.length > _targetMaxBytes) {
    current = _resizeIfNeeded(current, 1024)..exif = img.ExifData();
    encoded = Uint8List.fromList(img.encodeJpg(current, quality: 65));
  }
  if (encoded.length > _hardMaxBytes) {
    throw FormatException(errs.tooLarge);
  }

  return PreparedImage(
    bytes: encoded,
    mime: 'image/jpeg',
    name: _withExtension(filename, '.jpg'),
  );
}

/// 剥离 GIF87a/GIF89a 中的 Comment Extension (0xFE) 与非动画 Application Extension（如 XMP），
/// 保留 NETSCAPE2.0 / ANIMEXTS1.0 循环动画扩展块；若结构异常返回 null 交由上层重编码或拒绝，绝不透传原始字节。
Uint8List? _stripGifMetadataExtensions(Uint8List data) {
  if (data.length < 13) return null;
  try {
    final out = BytesBuilder(copy: false);
    var pos = 6; // Header: GIF87a / GIF89a
    final packed = data[10];
    final hasGct = (packed & 0x80) != 0;
    final gctSize = hasGct ? 3 * (1 << ((packed & 0x07) + 1)) : 0;
    pos = 13 + gctSize;
    if (pos > data.length) return null;
    out.add(data.sublist(0, pos));

    var sawTrailer = false;
    while (pos < data.length) {
      final introducer = data[pos];
      if (introducer == 0x3B) {
        // Trailer
        out.addByte(0x3B);
        sawTrailer = true;
        break;
      } else if (introducer == 0x2C) {
        // Image Descriptor (10 bytes) + optional LCT + LZW min code + sub-blocks
        if (pos + 10 > data.length) return null;
        final imgPacked = data[pos + 9];
        final hasLct = (imgPacked & 0x80) != 0;
        final lctSize = hasLct ? 3 * (1 << ((imgPacked & 0x07) + 1)) : 0;
        var cur = pos + 10 + lctSize;
        if (cur >= data.length) return null;
        cur += 1; // LZW minimum code size
        cur = _skipGifSubBlocks(data, cur);
        if (cur < 0) return null;
        out.add(data.sublist(pos, cur));
        pos = cur;
      } else if (introducer == 0x21) {
        if (pos + 2 > data.length) return null;
        final label = data[pos + 1];
        final end = _skipGifSubBlocks(data, pos + 2);
        if (end < 0) return null;
        var keep = true;
        if (label == 0xFE) {
          // Comment Extension：剥离注释元数据
          keep = false;
        } else if (label == 0xFF && pos + 14 <= end && data[pos + 2] == 0x0B) {
          // Application Extension：仅保留 NETSCAPE2.0 / ANIMEXTS1.0 动画循环块，剥离 XMP 等
          final appId = String.fromCharCodes(data.sublist(pos + 3, pos + 14));
          if (appId != 'NETSCAPE2.0' && appId != 'ANIMEXTS1.0') {
            keep = false;
          }
        }
        if (keep) {
          out.add(data.sublist(pos, end));
        }
        pos = end;
      } else {
        return null;
      }
    }
    return sawTrailer ? out.toBytes() : null;
  } catch (_) {
    return null;
  }
}

int _skipGifSubBlocks(Uint8List data, int offset) {
  var p = offset;
  while (p < data.length) {
    final len = data[p];
    p += 1;
    if (len == 0) return p;
    p += len;
    if (p > data.length) return -1;
  }
  return -1;
}

img.Image _resizeIfNeeded(img.Image src, int maxDim) {
  if (src.width <= maxDim && src.height <= maxDim) return src;
  if (src.width >= src.height) {
    return img.copyResize(
      src,
      width: maxDim,
      interpolation: img.Interpolation.linear,
    );
  }
  return img.copyResize(
    src,
    height: maxDim,
    interpolation: img.Interpolation.linear,
  );
}

String _withExtension(String name, String ext) {
  final dot = name.lastIndexOf('.');
  if (dot <= 0) return '$name$ext';
  return '${name.substring(0, dot)}$ext';
}

String? _detectMime(Uint8List b) {
  if (b.length >= 3 && b[0] == 0xFF && b[1] == 0xD8 && b[2] == 0xFF) {
    return 'image/jpeg';
  }
  if (b.length >= 8 &&
      b[0] == 0x89 &&
      b[1] == 0x50 &&
      b[2] == 0x4E &&
      b[3] == 0x47 &&
      b[4] == 0x0D &&
      b[5] == 0x0A &&
      b[6] == 0x1A &&
      b[7] == 0x0A) {
    return 'image/png';
  }
  if (b.length >= 6 &&
      b[0] == 0x47 &&
      b[1] == 0x49 &&
      b[2] == 0x46 &&
      b[3] == 0x38 &&
      (b[4] == 0x37 || b[4] == 0x39) &&
      b[5] == 0x61) {
    return 'image/gif';
  }
  if (b.length >= 12 &&
      b[0] == 0x52 &&
      b[1] == 0x49 &&
      b[2] == 0x46 &&
      b[3] == 0x46 &&
      b[8] == 0x57 &&
      b[9] == 0x45 &&
      b[10] == 0x42 &&
      b[11] == 0x50) {
    return 'image/webp';
  }
  return null;
}
