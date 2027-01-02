import 'dart:async';
import 'dart:io';

import 'package:e2ee_app/file_safety.dart';
import 'package:e2ee_app/temp_cleanup.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('sanitizeAttachmentFileName strips RLO, shell metacharacters, and path traversal',
      () {
    // RLO (U+202E) 伪装后缀 + Shell 元字符注入测试
    const malicious = 'report\u202Efdp.exe&calc&&%TEMP%!^;..\x00/evil.pdf';
    final safe =
        sanitizeAttachmentFileName(malicious, fallbackExt: '.bin');

    expect(safe.contains('\u202E'), isFalse);
    expect(safe.contains('&'), isFalse);
    expect(safe.contains('%'), isFalse);
    expect(safe.contains('!'), isFalse);
    expect(safe.contains('^'), isFalse);
    expect(safe.contains('/'), isFalse);
    expect(safe.contains('\\'), isFalse);
    expect(safe.contains('\x00'), isFalse);
    expect(safe.endsWith('.pdf'), isTrue);

    // Windows 保留设备名规避
    final reserved = sanitizeAttachmentFileName('CON.txt', fallbackExt: '.txt');
    expect(reserved, '_CON.txt');
  });

  test('isDangerousExecutableFileName & isSafeDirectPreviewFileName classify extensions strictly',
      () {
    for (final bad in [
      'payload.exe',
      'run.BAT',
      'script.ps1',
      'shortcut.lnk',
      'invoice.pdf.exe',
      'dropper.js',
      'installer.msi',
    ]) {
      expect(isDangerousExecutableFileName(bad), isTrue, reason: bad);
      expect(isSafeDirectPreviewFileName(bad), isFalse, reason: bad);
    }

    for (final good in ['movie.mp4', 'doc.pdf', 'notes.txt', 'pic.png']) {
      expect(isDangerousExecutableFileName(good), isFalse, reason: good);
      expect(isSafeDirectPreviewFileName(good), isTrue, reason: good);
    }

    // 未知归档格式既非一键高危执行也非直接预览白名单（桌面端走另存为）
    expect(isSafeDirectPreviewFileName('archive.7z'), isFalse);
  });

  test('TempPreviewCleaner isolates and purges preview files cleanly', () async {
    final fakeTmpRoot =
        await Directory.systemTemp.createTemp('e2ee_cleaner_test_');
    addTearDown(() async {
      if (await fakeTmpRoot.exists()) {
        await fakeTmpRoot.delete(recursive: true);
      }
    });

    final previewFile = await TempPreviewCleaner.allocatePreviewFile(
      tag: 'abcdef123456',
      fileName: 'secret_video.mp4',
      fallbackExt: '.mp4',
      baseTempDir: fakeTmpRoot,
    );
    await previewFile.writeAsString('decrypted video bytes');
    final legacyRootFile = File('${fakeTmpRoot.path}/e2ee_12345678_old.mp4');
    await legacyRootFile.writeAsString('legacy plaintext');

    expect(await previewFile.exists(), isTrue);
    expect(await legacyRootFile.exists(), isTrue);

    final saved = Completer<void>();
    final saving = TempPreviewCleaner.savePreview(previewFile, () => saved.future);
    final deleting = TempPreviewCleaner.deleteQuietly(previewFile);
    await Future<void>.delayed(Duration.zero);
    expect(await previewFile.exists(), isTrue);
    saved.complete();
    await Future.wait([saving, deleting]);
    expect(await previewFile.exists(), isFalse);
    await TempPreviewCleaner.purgeAll(baseTempDir: fakeTmpRoot);
    expect(await previewFile.exists(), isFalse);
    expect(await legacyRootFile.exists(), isFalse);
  });
}
