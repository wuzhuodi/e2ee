import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 跨平台（Android / iOS / Windows）防截屏与防录屏自主开关、服务器强制策略及防失效状态管理。
///
/// 存储键约定：
/// - `user_prevent_screenshot` / `user_prevent_screen_recording`：用户自主偏好；
/// - `server_force_screen_security` / `server_force_screen_security_base`：当前服务器强制策略；
/// - `prevent_screenshot` / `prevent_screen_recording`：最终生效值（`forced || userPref`），
///   供 Android `MainActivity.kt` 与 iOS `SceneDelegate.swift` 冷启动第一毫秒直接读取，杜绝断网重开绕过。
class ScreenSecurity {
  ScreenSecurity._();

  static const MethodChannel _channel =
      MethodChannel('io.github.wuzhuodi.e2ee/screen_security');

  static const String _keyEffectiveScreenshot = 'prevent_screenshot';
  static const String _keyEffectiveRecording = 'prevent_screen_recording';
  static const String _keyUserScreenshot = 'user_prevent_screenshot';
  static const String _keyUserRecording = 'user_prevent_screen_recording';
  static const String _keyServerForced = 'server_force_screen_security';
  static const String _keyServerForcedBase = 'server_force_screen_security_base';

  /// 当系统检测到正在录屏（Android 15+ / iOS）且当前生效策略禁止录屏时置为 true，
  /// 供顶层 UI 立即叠加不透明隐私遮罩作为双重兜底。
  static final ValueNotifier<bool> showRecordingPrivacyOverlay =
      ValueNotifier<bool>(false);

  /// 当前服务器是否强制开启禁止截屏与录屏（供设置页实时响应锁定/解锁开关）。
  static final ValueNotifier<bool> serverForcedNotifier =
      ValueNotifier<bool>(false);

  static bool _handlerRegistered = false;
  static bool _userPreventScreenshot = true;
  static bool _userPreventScreenRecording = true;
  static bool _serverForced = false;

  static bool get isServerForced => _serverForced;

  static bool get isSupported =>
      !kIsWeb && (Platform.isAndroid || Platform.isIOS || Platform.isWindows);

  /// Android（FLAG_SECURE）与 Windows（SetWindowDisplayAffinity）在系统层统一管辖截屏与录屏，
  /// 开启任意一项即激活系统级防捕获保护；iOS 支持硬件层防截屏与录屏遮罩独立生效。
  static bool get isSystemCoupled =>
      !kIsWeb && (Platform.isAndroid || Platform.isWindows);

  static String _normalizeBase(String base) {
    var b = base.trim().toLowerCase();
    while (b.endsWith('/')) {
      b = b.substring(0, b.length - 1);
    }
    return b;
  }

  static void _ensureMethodCallHandler() {
    if (_handlerRegistered || kIsWeb) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onScreenRecordingChanged') {
        final active = call.arguments == true;
        final effectiveSr = _serverForced || _userPreventScreenRecording;
        showRecordingPrivacyOverlay.value = active && effectiveSr;
      }
    });
  }

  /// 读取当前配置（返回用户偏好、服务器强制状态及最终生效值）。
  static Future<
      ({
        bool preventScreenshot,
        bool preventScreenRecording,
        bool serverForced,
        bool userPreventScreenshot,
        bool userPreventScreenRecording,
      })> readPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    final forced = prefs.getBool(_keyServerForced) ?? false;
    final userSs = prefs.getBool(_keyUserScreenshot) ??
        prefs.getBool(_keyEffectiveScreenshot) ??
        true;
    final userSr = prefs.getBool(_keyUserRecording) ??
        prefs.getBool(_keyEffectiveRecording) ??
        true;

    _serverForced = forced;
    _userPreventScreenshot = userSs;
    _userPreventScreenRecording = userSr;
    serverForcedNotifier.value = forced;

    return (
      preventScreenshot: forced || userSs,
      preventScreenRecording: forced || userSr,
      serverForced: forced,
      userPreventScreenshot: userSs,
      userPreventScreenRecording: userSr,
    );
  }

  /// 应用启动时读取已保存的偏好（含当前服务器强制策略）并立即同步给原生层。
  static Future<bool> applySaved() async {
    _ensureMethodCallHandler();
    final saved = await readPreferences();
    return _applyNative(
      preventScreenshot: saved.preventScreenshot,
      preventScreenRecording: saved.preventScreenRecording,
    );
  }

  /// 应用当前登录服务器下发的强制策略，并持久化绑定到该服务器地址（防断网冷启动绕过）。
  static Future<bool> applyServerPolicy({
    required String serverBase,
    required bool forced,
  }) async {
    _ensureMethodCallHandler();
    final prefs = await SharedPreferences.getInstance();
    final normBase = _normalizeBase(serverBase);
    final userSs = prefs.getBool(_keyUserScreenshot) ??
        prefs.getBool(_keyEffectiveScreenshot) ??
        _userPreventScreenshot;
    final userSr = prefs.getBool(_keyUserRecording) ??
        prefs.getBool(_keyEffectiveRecording) ??
        _userPreventScreenRecording;

    await prefs.setBool(_keyUserScreenshot, userSs);
    await prefs.setBool(_keyUserRecording, userSr);
    await prefs.setBool(_keyServerForced, forced);
    if (forced) {
      await prefs.setString(_keyServerForcedBase, normBase);
    } else {
      await prefs.remove(_keyServerForcedBase);
    }

    final effSs = forced || userSs;
    final effSr = forced || userSr;
    await prefs.setBool(_keyEffectiveScreenshot, effSs);
    await prefs.setBool(_keyEffectiveRecording, effSr);

    _serverForced = forced;
    _userPreventScreenshot = userSs;
    _userPreventScreenRecording = userSr;
    serverForcedNotifier.value = forced;
    if (!effSr) {
      showRecordingPrivacyOverlay.value = false;
    }

    return _applyNative(
      preventScreenshot: effSs,
      preventScreenRecording: effSr,
    );
  }

  /// 当用户切换到另一台服务器时，立即解除原服务器的强制锁定，恢复用户自主设置。
  static Future<bool> clearServerPolicyIfDifferentServer(String newServerBase) async {
    final prefs = await SharedPreferences.getInstance();
    final forced = prefs.getBool(_keyServerForced) ?? false;
    if (!forced) return true;
    final savedBase = prefs.getString(_keyServerForcedBase);
    final normNew = _normalizeBase(newServerBase);
    if (savedBase != null && savedBase == normNew) {
      return true;
    }
    return clearServerPolicy();
  }

  /// 登出或切换账号/服务器时清除服务器强制策略，恢复用户自主设置。
  static Future<bool> clearServerPolicy() async {
    _ensureMethodCallHandler();
    final prefs = await SharedPreferences.getInstance();
    final userSs = prefs.getBool(_keyUserScreenshot) ?? _userPreventScreenshot;
    final userSr = prefs.getBool(_keyUserRecording) ?? _userPreventScreenRecording;

    await prefs.setBool(_keyServerForced, false);
    await prefs.remove(_keyServerForcedBase);
    await prefs.setBool(_keyEffectiveScreenshot, userSs);
    await prefs.setBool(_keyEffectiveRecording, userSr);

    _serverForced = false;
    _userPreventScreenshot = userSs;
    _userPreventScreenRecording = userSr;
    serverForcedNotifier.value = false;
    if (!userSr) {
      showRecordingPrivacyOverlay.value = false;
    }

    return _applyNative(
      preventScreenshot: userSs,
      preventScreenRecording: userSr,
    );
  }

  /// 更新用户自主的「禁止截屏」或「禁止录屏」开关并同步到原生层。
  /// 若当前服务器已强制开启，则拒绝用户关闭并继续保持强制开启状态（返回 false）。
  static Future<bool> update({
    bool? preventScreenshot,
    bool? preventScreenRecording,
  }) async {
    _ensureMethodCallHandler();
    final prefs = await SharedPreferences.getInstance();
    final forced = prefs.getBool(_keyServerForced) ?? _serverForced;
    _serverForced = forced;
    serverForcedNotifier.value = forced;
    if (forced) {
      // 服务器强制开启期间不允许用户关闭，立即重申强制保护
      await prefs.setBool(_keyEffectiveScreenshot, true);
      await prefs.setBool(_keyEffectiveRecording, true);
      await _applyNative(preventScreenshot: true, preventScreenRecording: true);
      return false;
    }

    final nextSs = preventScreenshot ??
        prefs.getBool(_keyUserScreenshot) ??
        _userPreventScreenshot;
    final nextSr = preventScreenRecording ??
        prefs.getBool(_keyUserRecording) ??
        _userPreventScreenRecording;

    await prefs.setBool(_keyUserScreenshot, nextSs);
    await prefs.setBool(_keyUserRecording, nextSr);
    await prefs.setBool(_keyEffectiveScreenshot, nextSs);
    await prefs.setBool(_keyEffectiveRecording, nextSr);

    _userPreventScreenshot = nextSs;
    _userPreventScreenRecording = nextSr;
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
