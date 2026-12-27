import 'dart:collection';
import 'dart:typed_data';

/// 按总字节数限制的 LRU 内存缓存，防止附件/媒体解密缓存无限增长导致 OOM。
class LruAttachmentCache {
  LruAttachmentCache({this.maxTotalBytes = 32 * 1024 * 1024});

  final int maxTotalBytes;
  final LinkedHashMap<String, Uint8List> _entries = LinkedHashMap();
  int _totalBytes = 0;

  int get totalBytes => _totalBytes;
  int get length => _entries.length;

  Uint8List? get(String key) {
    final value = _entries.remove(key);
    if (value == null) return null;
    _entries[key] = value; // 刷新为最近使用
    return value;
  }

  void put(String key, Uint8List bytes) {
    final existing = _entries.remove(key);
    if (existing != null) {
      _totalBytes -= existing.lengthInBytes;
    }
    if (bytes.lengthInBytes > maxTotalBytes) {
      // 超过上限的大文件不常驻内存缓存，直接跳过
      return;
    }
    _entries[key] = bytes;
    _totalBytes += bytes.lengthInBytes;
    _evictIfNeeded();
  }

  void _evictIfNeeded() {
    while (_totalBytes > maxTotalBytes && _entries.isNotEmpty) {
      final oldestKey = _entries.keys.first;
      final removed = _entries.remove(oldestKey);
      if (removed != null) {
        _totalBytes -= removed.lengthInBytes;
      }
    }
  }

  void clear() {
    _entries.clear();
    _totalBytes = 0;
  }
}
