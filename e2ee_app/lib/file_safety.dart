import 'package:path/path.dart' as p;

/// 禁止一键直接执行的高危可执行文件、脚本、快捷方式与磁盘镜像后缀集合。
const Set<String> kDangerousExecutableExtensions = {
  '.exe',
  '.bat',
  '.cmd',
  '.com',
  '.scr',
  '.pif',
  '.msi',
  '.msp',
  '.mst',
  '.ps1',
  '.psm1',
  '.psd1',
  '.vbs',
  '.vbe',
  '.js',
  '.jse',
  '.wsf',
  '.wsh',
  '.hta',
  '.cpl',
  '.msc',
  '.jar',
  '.lnk',
  '.url',
  '.scf',
  '.reg',
  '.inf',
  '.dll',
  '.sys',
  '.drv',
  '.ocx',
  '.iso',
  '.img',
  '.vhd',
  '.vhdx',
  '.app',
  '.command',
  '.sh',
  '.bash',
  '.csh',
  '.ksh',
  '.py',
  '.pyw',
  '.rb',
  '.pl',
  '.svg',
  '.html',
  '.htm',
  '.xhtml',
  '.apk',
  '.dmg',
  '.pkg',
  '.appx',
  '.msix',
  '.appimage',
  '.docm',
  '.xlsm',
  '.pptm',
  '.rtf',
  '.chm',
  '.mht',
  '.mhtml',
  '.xml',
  '.xsl',
  '.xslt',
  '.desktop',
  '.webloc',
  '.plist',
  '.dylib',
  '.so',
};

/// 允许通过系统默认阅读器/播放器安全预览的静态媒体与文档白名单。
const Set<String> kSafeDirectPreviewExtensions = {
  '.mp4',
  '.mov',
  '.m4v',
  '.webm',
  '.mkv',
  '.mp3',
  '.wav',
  '.m4a',
  '.aac',
  '.flac',
  '.ogg',
  '.pdf',
  '.txt',
  '.png',
  '.jpg',
  '.jpeg',
  '.gif',
  '.webp',
};

const Set<String> _windowsReservedBaseNames = {
  'CON',
  'PRN',
  'AUX',
  'NUL',
  'COM1',
  'COM2',
  'COM3',
  'COM4',
  'COM5',
  'COM6',
  'COM7',
  'COM8',
  'COM9',
  'LPT1',
  'LPT2',
  'LPT3',
  'LPT4',
  'LPT5',
  'LPT6',
  'LPT7',
  'LPT8',
  'LPT9',
};

/// 匹配 ASCII 控制字符与 Unicode 双向文本方向覆盖字符（防止 RLO `U+202E` 伪装后缀欺骗）。
final RegExp _controlAndBidiChars = RegExp(
  r'[\u0000-\u001F\u007F-\u009F\u061C\u200E\u200F\u202A-\u202E\u2066-\u2069\uFEFF]',
);

/// 匹配路径分隔符、Windows 非法字符及 `cmd.exe` / POSIX Shell 元字符。
final RegExp _unsafePathAndShellChars = RegExp(r'[\\/:*?"<>|&%^!$;`]');

/// 净化不可信对端发来的附件文件名：
/// 1. 剥离控制字符与 RLO 等双向覆盖欺骗字符；
/// 2. 替换路径穿越与一切 Shell 特殊元字符；
/// 3. 处理 Windows 保留设备名、超长文件名与缺失后缀。
String sanitizeAttachmentFileName(
  String? rawName, {
  required String fallbackExt,
}) {
  final normalizedFallback = fallbackExt.startsWith('.')
      ? fallbackExt.toLowerCase()
      : '.$fallbackExt'.toLowerCase();

  var s = (rawName ?? '')
      .replaceAll(_controlAndBidiChars, '')
      .replaceAll(_unsafePathAndShellChars, '_')
      .trim();

  // 清除末尾连续空格和句点（Windows 文件系统会自动截断并引发后缀绕过）
  s = s.replaceAll(RegExp(r'[.\s]+$'), '').replaceAll(RegExp(r'^[.\s]+'), '');

  if (s.isEmpty) {
    return 'e2ee_${DateTime.now().millisecondsSinceEpoch}$normalizedFallback';
  }

  var ext = p.extension(s);
  var stem = ext.isEmpty ? s : s.substring(0, s.length - ext.length);
  stem = stem.replaceAll(RegExp(r'[.\s]+$'), '').trim();
  if (stem.isEmpty) {
    stem = 'attachment';
  }

  // 规避 Windows 保留设备名（如 CON.txt、NUL.exe）
  final firstSegment = stem.split('.').first.toUpperCase();
  if (_windowsReservedBaseNames.contains(firstSegment)) {
    stem = '_$stem';
  }

  if (ext.isEmpty || ext == '.') {
    ext = normalizedFallback;
  } else {
    ext = ext.replaceAll(RegExp(r'[^.A-Za-z0-9_-]'), '');
    if (ext.isEmpty || ext == '.' || ext.length > 16) {
      ext = normalizedFallback;
    }
  }

  // 限制文件名长度防止超出文件系统 MAX_PATH
  if (stem.length > 120) {
    stem = stem.substring(0, 120);
  }
  return '$stem$ext';
}

/// 判断文件名是否带有可执行程序、脚本或双后缀伪装风险。
bool isDangerousExecutableFileName(String fileName) {
  final cleaned = fileName.trim().replaceAll(RegExp(r'[.\s]+$'), '');
  final ext = p.extension(cleaned).toLowerCase();
  if (kDangerousExecutableExtensions.contains(ext)) {
    return true;
  }
  // 检查多扩展名伪装（例如 invoice.exe.txt、invoice.pdf.lnk、report.docm.zip）
  final parts = cleaned.toLowerCase().split('.');
  if (parts.length >= 3) {
    for (var i = 1; i < parts.length; i++) {
      final seg = parts[i].trim();
      if (seg.isEmpty) continue;
      if (kDangerousExecutableExtensions.contains('.$seg')) {
        return true;
      }
    }
  }
  return false;
}

/// 判断文件是否属于可直接用系统默认查看器安全打开的纯媒体/文档白名单。
bool isSafeDirectPreviewFileName(String fileName) {
  if (isDangerousExecutableFileName(fileName)) return false;
  final cleaned = fileName.trim().replaceAll(RegExp(r'[.\s]+$'), '');
  final ext = p.extension(cleaned).toLowerCase();
  return kSafeDirectPreviewExtensions.contains(ext);
}
