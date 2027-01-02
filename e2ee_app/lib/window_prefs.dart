import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

/// Windows 端关闭窗口行为偏好（设备级，与账号无关）：
/// - true（默认）：点击关闭按钮最小化到系统托盘，后台继续保持连接并接收通知；
/// - false：点击关闭按钮直接退出应用，退出后无法收到任何新消息通知。
class WindowCloseBehavior {
  WindowCloseBehavior._();

  static const _storage = FlutterSecureStorage();
  static const _key = 'pref_win_close_to_tray';
  static const MethodChannel _channel =
      MethodChannel('com.example.e2ee_app/window');

  static bool get isSupported => !kIsWeb && Platform.isWindows;

  static Future<bool> readCloseToTray() async {
    try {
      final v = await _storage.read(key: _key);
      return v != 'false';
    } catch (_) {
      return true;
    }
  }

  static Future<void> setCloseToTray(bool closeToTray) async {
    await _storage.write(key: _key, value: closeToTray ? 'true' : 'false');
    await _apply(closeToTray);
  }

  /// 启动时将已保存的偏好同步到原生窗口。
  static Future<void> applySaved() async {
    if (!isSupported) return;
    await _apply(await readCloseToTray());
  }

  /// 同步 Windows 系统托盘右键菜单的多语言文案。
  static Future<void> syncTrayLabels({
    required String showLabel,
    required String exitLabel,
  }) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('setTrayLabels', {
        'show': showLabel,
        'exit': exitLabel,
      });
    } catch (e) {
      debugPrint('同步托盘菜单文案失败: $e');
    }
  }

  static Future<void> _apply(bool closeToTray) async {
    if (!isSupported) return;
    try {
      await _channel.invokeMethod<void>('setCloseToTray', closeToTray);
    } catch (e) {
      debugPrint('同步关闭窗口行为失败: $e');
    }
  }
}
