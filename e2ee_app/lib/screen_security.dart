import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 跨平台（Android / iOS / Windows）防截屏与防录屏自主开关及防失效状态管理。
class ScreenSecurity {
  ScreenSecurity._();

  static const MethodChannel _channel =
      MethodChannel('io.github.wuzhuodi.e2ee/screen_security');

  static const String _keyPreventScreenshot = 'prevent_screenshot';
  static const String _keyPreventScreenRecording = 'prevent_screen_recording';

  /// 当系统检测到正在录屏（Android 15+ / iOS）且用户开启了「禁止录屏」时置为 true，
  /// 供顶层 UI 立即叠加不透明隐私遮罩作为双重兜底。
  static final ValueNotifier<bool> showRecordingPrivacyOverlay =
      ValueNotifier<bool>(false);

  static bool _handlerRegistered = false;
  static bool _preventScreenshot = true;
  static bool _preventScreenRecording = true;

  static bool get isSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isWindows);

  /// Android（FLAG_SECURE）与 Windows（SetWindowDisplayAffinity）在系统层统一管辖截屏与录屏，
  /// 开启任意一项即激活系统级防捕获保护；iOS 支持硬件层防截屏与录屏遮罩独立生效。
  static bool get isSystemCoupled =>
      !kIsWeb && (Platform.isAndroid || Platform.isWindows);

  static void _ensureMethodCallHandler() {
    if (_handlerRegistered || kIsWeb) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onScreenRecordingChanged') {
        final active = call.arguments == true;
        showRecordingPrivacyOverlay.value = active && _preventScreenRecording;
      }
    });
  }

  static Future<({bool preventScreenshot, bool preventScreenRecording})>
      readPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final ss = prefs.getBool(_keyPreventScreenshot) ?? true;
    final sr = prefs.getBool(_keyPreventScreenRecording) ?? true;
    _preventScreenshot = ss;
    _preventScreenRecording = sr;
    return (preventScreenshot: ss, preventScreenRecording: sr);
  }

  /// 应用启动时读取已保存的偏好并立即同步给原生层。
  static Future<bool> applySaved() async {
    _ensureMethodCallHandler();
    final saved = await readPreferences();
    return _applyNative(
      preventScreenshot: saved.preventScreenshot,
      preventScreenRecording: saved.preventScreenRecording,
    );
  }

  /// 更新「禁止截屏」或「禁止录屏」开关并立即通知原生层生效，返回原生是否应用成功。
  static Future<bool> update({
    bool? preventScreenshot,
    bool? preventScreenRecording,
  }) async {
    _ensureMethodCallHandler();
    final prefs = await SharedPreferences.getInstance();
    final nextSs = preventScreenshot ??
        prefs.getBool(_keyPreventScreenshot) ??
        _preventScreenshot;
    final nextSr = preventScreenRecording ??
        prefs.getBool(_keyPreventScreenRecording) ??
        _preventScreenRecording;
    await prefs.setBool(_keyPreventScreenshot, nextSs);
    await prefs.setBool(_keyPreventScreenRecording, nextSr);
    _preventScreenshot = nextSs;
    _preventScreenRecording = nextSr;
    if (!nextSr) {
      showRecordingPrivacyOverlay.value = false;
    }
    return _applyNative(
      preventScreenshot: nextSs,
      preventScreenRecording: nextSr,
    );
  }

  static Future<bool> _applyNative({
    required bool preventScreenshot,
    required bool preventScreenRecording,
  }) async {
    if (!isSupported) return true;
    try {
      final ok = await _channel.invokeMethod<bool>('applyScreenSecurity', {
        'preventScreenshot': preventScreenshot,
        'preventScreenRecording': preventScreenRecording,
      });
      return ok ?? true;
    } catch (e) {
      debugPrint('应用屏幕防截屏/防录屏设置失败: $e');
      return false;
    }
  }
}
