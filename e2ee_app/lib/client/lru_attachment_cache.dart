import 'dart:collection';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show visibleForTesting;

/// 按总字节数限制的 LRU 内存缓存，防止附件/媒体解密缓存无限增长导致 OOM；
/// 驱逐、覆盖或清空时主动清零明文字节，防止明文残留在堆内存中。
class LruAttachmentCache {
  LruAttachmentCache({this.maxTotalBytes = 32 * 1024 * 1024});

  final int maxTotalBytes;
  final LinkedHashMap<String, Uint8List> _entries = LinkedHashMap();
  int _totalBytes = 0;

  int get totalBytes => _totalBytes;
  int get length => _entries.length;

  static void _zeroBytes(Uint8List bytes) {
    if (bytes.isNotEmpty) {
      bytes.fillRange(0, bytes.length, 0);
    }
  }

  Uint8List? get(String key) {
    final value = _entries.remove(key);
    if (value == null) return null;
    _entries[key] = value; // 刷新为最近使用
    // H-3: 返回独立拷贝，避免缓存驱逐/清零原地覆盖调用方持有的字节引用
    return Uint8List.fromList(value);
  }

  /// 仅供单元测试核验内部缓冲在驱逐/清空时确实被原地清零（S-12）。
  @visibleForTesting
  Uint8List? debugPeekInternalBuffer(String key) => _entries[key];

  void put(String key, Uint8List bytes) {
    final existing = _entries.remove(key);
    if (existing != null) {
      _totalBytes -= existing.lengthInBytes;
      if (!identical(existing, bytes)) {
        _zeroBytes(existing);
      }
    }
    if (bytes.lengthInBytes > maxTotalBytes) {
      // 超过上限的大文件不常驻内存缓存，直接跳过
      return;
    }
    _entries[key] = Uint8List.fromList(bytes);
    _totalBytes += bytes.lengthInBytes;
    _evictIfNeeded();
  }

  void _evictIfNeeded() {
    while (_totalBytes > maxTotalBytes && _entries.isNotEmpty) {
      final oldestKey = _entries.keys.first;
      final removed = _entries.remove(oldestKey);
      if (removed != null) {
        _totalBytes -= removed.lengthInBytes;
        _zeroBytes(removed);
      }
    }
  }

  void clear() {
    for (final bytes in _entries.values) {
      _zeroBytes(bytes);
    }
    _entries.clear();
    _totalBytes = 0;
  }
}
