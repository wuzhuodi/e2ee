import 'dart:async';
import 'dart:io';

import 'package:e2ee_app/chat_client.dart';
import 'package:e2ee_app/pages/home_page.dart';
// Platform interfaces are used here to stand in for the native file dialog.
// ignore: depend_on_referenced_packages
import 'package:file_selector_platform_interface/file_selector_platform_interface.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
// ignore: depend_on_referenced_packages
import 'package:image_picker_platform_interface/image_picker_platform_interface.dart';
// ignore: depend_on_referenced_packages
import 'package:image_picker_windows/image_picker_windows.dart';
import 'package:shared_preferences/shared_preferences.dart';

class _DelayedFileSelector extends FileSelectorPlatform {
  final result = Completer<XFile?>();
  List<XTypeGroup>? requestedTypes;

  @override
  Future<XFile?> openFile({
    List<XTypeGroup>? acceptedTypeGroups,
    String? initialDirectory,
    String? confirmButtonText,
  }) {
    requestedTypes = acceptedTypeGroups;
    return result.future;
  }
}

void main() {
  for (final isVideo in [false, true]) {
    final kind = isVideo ? 'video' : 'image';
    testWidgets('Wide chat adds a selected $kind after losing focus', (
      tester,
    ) async {
      SharedPreferences.setMockInitialValues({});
      tester.view.physicalSize = const Size(1280, 720);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);

      final chooser = _DelayedFileSelector();
      final previousFileSelector = FileSelectorPlatform.instance;
      final previousImagePicker = ImagePickerPlatform.instance;
      final previousImageFileSelector = ImagePickerWindows.fileSelector;
      addTearDown(() {
        FileSelectorPlatform.instance = previousFileSelector;
        ImagePickerPlatform.instance = previousImagePicker;
        ImagePickerWindows.fileSelector = previousImageFileSelector;
      });
      FileSelectorPlatform.instance = chooser;
      ImagePickerWindows.registerWith();
      ImagePickerWindows.fileSelector = chooser;

      final client = ChatClient('https://chat.example.com', 'alice');
      client.addContact('bob');
      addTearDown(client.dispose);
      final fixtures = Directory.systemTemp.createTempSync('qivern-media-');
      addTearDown(() => fixtures.deleteSync(recursive: true));
      final extension = isVideo ? 'mp4' : 'png';
      final name = 'sample.$extension';
      final file = File.fromUri(fixtures.uri.resolve(name));
      // Video preview in the composer reads the name and size, not the codec.
      file.writeAsBytesSync(
        isVideo ? [1, 2, 3] : img.encodePng(img.Image(width: 2, height: 2)),
      );

      await tester.pumpWidget(MaterialApp(home: HomePage(client: client)));
      await tester.pumpAndSettle();
      await tester.tap(find.text('bob'));
      await tester.pumpAndSettle();
      expect(find.byTooltip('关闭会话'), findsOneWidget);
      await tester.tap(find.byTooltip('发送图片/视频/文件'));
      await tester.pumpAndSettle();
      await tester.tap(find.text(isVideo ? '发送视频' : '发送图片'));
      await tester.pumpAndSettle();
      expect(chooser.requestedTypes?.single.extensions, contains(extension));

      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.inactive);
      await tester.pump();
      expect(find.byType(BackdropFilter), findsOneWidget);
      tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
      await tester.pump();
      expect(find.byType(BackdropFilter), findsNothing);

      final preview = find.byTooltip(isVideo ? '取消附件' : '取消图片');
      await tester.runAsync(() async {
        chooser.result.complete(XFile(file.path));
        for (
          var attempt = 0;
          attempt < 100 && preview.evaluate().isEmpty;
          attempt++
        ) {
          await Future<void>.delayed(const Duration(milliseconds: 20));
          await tester.pump();
        }
      });
      expect(preview, findsOneWidget);
      expect(find.text(name), findsOneWidget);
    });
  }
}
