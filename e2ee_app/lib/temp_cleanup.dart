import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import 'file_safety.dart';

/// 统一管理视频播放与附件安全预览产生的临时明文文件生命周期：
/// - 所有临时预览文件集中存放在 `<system_temp>/e2ee_preview/` 隔离目录；
/// - 退出视频播放页时立即删除对应单文件；
/// - 冷启动、应用锁定（`lock()`）、登出（`logout()`）与清除本地数据（`wipeLocalData()`）时全量清空。
class TempPreviewCleaner {
  TempPreviewCleaner._();

  static const String previewSubdirName = 'e2ee_preview';

  /// 获取（并按需创建）应用专属的临时预览目录。
  static Future<Directory> ensurePreviewDirectory({
    Directory? baseTempDir,
  }) async {
    final root = baseTempDir ?? await getTemporaryDirectory();
    final dir = Directory(p.join(root.path, previewSubdirName));
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  /// 在专属预览目录下生成不冲突的净化临时文件路径。
  static Future<File> allocatePreviewFile({
    required String tag,
    required String fileName,
    String fallbackExt = '.bin',
    Directory? baseTempDir,
  }) async {
    final dir = await ensurePreviewDirectory(baseTempDir: baseTempDir);
    final safeName =
        sanitizeAttachmentFileName(fileName, fallbackExt: fallbackExt);
    final safeTag = tag.replaceAll(RegExp(r'[^A-Za-z0-9]'), '');
    final shortTag = safeTag.length > 8 ? safeTag.substring(0, 8) : safeTag;
    final nonce = Random.secure().nextInt(0xFFFFFF).toRadixString(16);
    return File(p.join(dir.path, '${shortTag}_${nonce}_$safeName'));
  }

  /// 安静删除单个临时明文文件（忽略不存在或占用异常）。
  static Future<void> deleteQuietly(File? file) async {
    if (file == null) return;
    try {
      try {
        await _activeSaves[file.path];
      } catch (_) {}
      if (await file.exists()) {
        await file.delete();
      }
    } catch (e) {
      debugPrint('清理单个临时预览文件失败: $e');
    }
  }

  /// 便捷别名：在专属预览目录下创建临时文件。
  static Future<File> createTempFile(
    String fileName, {
    String tag = 'tmp',
    String fallbackExt = '.bin',
    Directory? baseTempDir,
  }) =>
      allocatePreviewFile(
        tag: tag,
        fileName: fileName,
        fallbackExt: fallbackExt,
        baseTempDir: baseTempDir,
      );

  /// 便捷别名：安静删除单个临时文件。
  static Future<void> deleteFileQuietly(File? file) => deleteQuietly(file);

  static final _activeSaves = <String, Future<void>>{};

  static Future<void> savePreview(File file, Future<void> Function() save) async {
    final pending = save();
    _activeSaves[file.path] = pending;
    try {
      await pending;
    } finally {
      if (identical(_activeSaves[file.path], pending)) {
        _activeSaves.remove(file.path);
      }
    }
  }

  /// 清空 `<temp>/e2ee_preview/` 目录，并顺带清理旧版本遗留在根临时目录下的 `e2ee_*` 明文文件。
  static Future<void> purgeAll({Directory? baseTempDir}) async {
    if (kIsWeb) return;
    try {
      final root = baseTempDir ?? await getTemporaryDirectory();
      final previewDir = Directory(p.join(root.path, previewSubdirName));
      if (await previewDir.exists()) {
        await for (final entity
            in previewDir.list(followLinks: false)) {
          try {
            if (entity is File) {
              await deleteQuietly(entity);
            } else {
              await entity.delete(recursive: true);
            }
          } catch (_) {}
        }
      }

      // 清理旧版本可能遗留在临时根目录的 e2ee_<8hex>_* 文件
      if (await root.exists()) {
        await for (final entity in root.list(followLinks: false)) {
          if (entity is File) {
            final base = p.basename(entity.path);
            if (base.startsWith('e2ee_')) {
              try {
                await entity.delete();
              } catch (_) {}
            }
          }
        }
      }
    } catch (e) {
      debugPrint('批量清理临时明文预览目录失败: $e');
    }
  }
}
