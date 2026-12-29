import 'dart:async';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 跨平台（Android / iOS / Windows）防截屏与防录屏自主开关、服务器独立强制策略及防失效状态管理。
///
/// 存储键约定：
/// - `user_prevent_screenshot` / `user_prevent_screen_recording`：用户自主偏好；
/// - `server_force_prevent_screenshot` / `server_force_prevent_screen_recording` /
///   `server_force_screen_security_base`：当前服务器独立强制策略（兼容旧键 `server_force_screen_security`）；
/// - `prevent_screenshot` / `prevent_screen_recording`：最终生效值（`forced || userPref`），
///   供 Android `MainActivity.kt` 与 iOS `SceneDelegate.swift` 冷启动第一毫秒直接读取，杜绝断网重开绕过。
class ScreenSecurity {
  ScreenSecurity._();

  static const MethodChannel _channel =
      MethodChannel('io.github.wuzhuodi.e2ee/screen_security');

  static const bool _defaultPrevent = true;

  static const String _keyEffectiveScreenshot = 'prevent_screenshot';
  static const String _keyEffectiveRecording = 'prevent_screen_recording';
  static const String _keyUserScreenshot = 'user_prevent_screenshot';
  static const String _keyUserRecording = 'user_prevent_screen_recording';
  static const String _keyServerForcedLegacy = 'server_force_screen_security';
  static const String _keyServerForcedScreenshot =
      'server_force_prevent_screenshot';
  static const String _keyServerForcedRecording =
      'server_force_prevent_screen_recording';
  static const String _keyServerForcedBase = 'server_force_screen_security_base';

  /// 当系统检测到正在录屏（Android 15+ / iOS）且当前生效策略禁止录屏时置为 true，
  /// 供顶层 UI 立即叠加不透明隐私遮罩作为双重兜底。
  static final ValueNotifier<bool> showRecordingPrivacyOverlay =
      ValueNotifier<bool>(false);

  /// 当前服务器是否强制开启禁止截屏（供设置页实时响应锁定/解锁开关）。
  static final ValueNotifier<bool> serverForcedScreenshotNotifier =
      ValueNotifier<bool>(false);

  /// 当前服务器是否强制开启禁止录屏（供设置页实时响应锁定/解锁开关）。
  static final ValueNotifier<bool> serverForcedScreenRecordingNotifier =
      ValueNotifier<bool>(false);

  /// 兼容旧监听器：任一项被服务器强制开启时为 true。
  static final ValueNotifier<bool> serverForcedNotifier =
      ValueNotifier<bool>(false);

  static bool _handlerRegistered = false;
  static bool _userPreventScreenRecording = _defaultPrevent;
  static bool _serverForcedScreenshot = false;
  static bool _serverForcedScreenRecording = false;

  /// 串行化所有策略与开关的异步读写，避免切服清理与 WS 下发并发竞态。
  static Future<void> _opQueue = Future<void>.value();

  static Future<T> _serialized<T>(Future<T> Function() action) {
    final completer = Completer<T>();
    _opQueue = _opQueue.then((_) async {
      try {
        final res = await action();
        completer.complete(res);
      } catch (e, st) {
        completer.completeError(e, st);
      }
    });
    return completer.future;
  }

  static bool get isServerForcedScreenshot => _serverForcedScreenshot;
  static bool get isServerForcedScreenRecording => _serverForcedScreenRecording;
  static bool get isServerForced =>
      _serverForcedScreenshot || _serverForcedScreenRecording;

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

  static void _syncNotifiers(bool forceSs, bool forceSr) {
    _serverForcedScreenshot = forceSs;
    _serverForcedScreenRecording = forceSr;
    serverForcedScreenshotNotifier.value = forceSs;
    serverForcedScreenRecordingNotifier.value = forceSr;
    serverForcedNotifier.value = forceSs || forceSr;
  }

  static ({bool forceSs, bool forceSr}) _readForcedFromPrefs(
    SharedPreferences prefs,
  ) {
    final legacy = prefs.getBool(_keyServerForcedLegacy) ?? false;
    final forceSs = prefs.getBool(_keyServerForcedScreenshot) ?? legacy;
    final forceSr = prefs.getBool(_keyServerForcedRecording) ?? legacy;
    return (forceSs: forceSs, forceSr: forceSr);
  }

  static void _ensureMethodCallHandler() {
    if (_handlerRegistered || kIsWeb) return;
    _handlerRegistered = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onScreenRecordingChanged') {
        final active = call.arguments == true;
        final effectiveSr =
            _serverForcedScreenRecording || _userPreventScreenRecording;
        showRecordingPrivacyOverlay.value = active && effectiveSr;
      }
    });
  }

  /// 读取当前配置（返回用户偏好、服务器独立强制状态及最终生效值）。
  static Future<
      ({
        bool preventScreenshot,
        bool preventScreenRecording,
        bool serverForced,
        bool serverForcedScreenshot,
        bool serverForcedScreenRecording,
        bool userPreventScreenshot,
        bool userPreventScreenRecording,
      })> readPreferences() {
    return _serialized(() async {
      final prefs = await SharedPreferences.getInstance();
      final forced = _readForcedFromPrefs(prefs);
      final userSs = prefs.getBool(_keyUserScreenshot) ??
          prefs.getBool(_keyEffectiveScreenshot) ??
          _defaultPrevent;
      final userSr = prefs.getBool(_keyUserRecording) ??
          prefs.getBool(_keyEffectiveRecording) ??
          _defaultPrevent;

      _userPreventScreenRecording = userSr;
      _syncNotifiers(forced.forceSs, forced.forceSr);

      return (
        preventScreenshot: forced.forceSs || userSs,
        preventScreenRecording: forced.forceSr || userSr,
        serverForced: forced.forceSs || forced.forceSr,
        serverForcedScreenshot: forced.forceSs,
        serverForcedScreenRecording: forced.forceSr,
        userPreventScreenshot: userSs,
        userPreventScreenRecording: userSr,
      );
    });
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

  /// 应用当前登录服务器下发的独立强制策略，并持久化绑定到该服务器地址（防断网冷启动绕过）。
  static Future<bool> applyServerPolicy({
    required String serverBase,
    bool? forceScreenshot,
    bool? forceScreenRecording,
    bool? forced,
  }) {
    return _serialized(() async {
      _ensureMethodCallHandler();
      final prefs = await SharedPreferences.getInstance();
      final normBase = _normalizeBase(serverBase);
      final nextForceSs = forceScreenshot ?? forced ?? false;
      final nextForceSr = forceScreenRecording ?? forced ?? false;

      final userSs = prefs.getBool(_keyUserScreenshot) ??
          prefs.getBool(_keyEffectiveScreenshot) ??
          _defaultPrevent;
      final userSr = prefs.getBool(_keyUserRecording) ??
          prefs.getBool(_keyEffectiveRecording) ??
          _defaultPrevent;

      await prefs.setBool(_keyUserScreenshot, userSs);
      await prefs.setBool(_keyUserRecording, userSr);
      await prefs.setBool(_keyServerForcedScreenshot, nextForceSs);
      await prefs.setBool(_keyServerForcedRecording, nextForceSr);
      await prefs.setBool(_keyServerForcedLegacy, nextForceSs && nextForceSr);
      if (nextForceSs || nextForceSr) {
        await prefs.setString(_keyServerForcedBase, normBase);
      } else {
        await prefs.remove(_keyServerForcedBase);
      }

      final effSs = nextForceSs || userSs;
      final effSr = nextForceSr || userSr;
      await prefs.setBool(_keyEffectiveScreenshot, effSs);
      await prefs.setBool(_keyEffectiveRecording, effSr);

      _userPreventScreenRecording = userSr;
      _syncNotifiers(nextForceSs, nextForceSr);
      if (!effSr) {
        showRecordingPrivacyOverlay.value = false;
      }

      return _applyNative(
        preventScreenshot: effSs,
        preventScreenRecording: effSr,
      );
    });
  }

  /// 当用户切换到另一台服务器时，立即解除原服务器的强制锁定，恢复用户自主设置。
  static Future<bool> clearServerPolicyIfDifferentServer(
    String newServerBase,
  ) {
    return _serialized(() async {
      final prefs = await SharedPreferences.getInstance();
      final forced = _readForcedFromPrefs(prefs);
      if (!forced.forceSs && !forced.forceSr) return true;
      final savedBase = prefs.getString(_keyServerForcedBase);
      final normNew = _normalizeBase(newServerBase);
      if (savedBase != null && savedBase == normNew) {
        return true;
      }
      return _clearServerPolicyLocked(prefs);
    });
  }

  /// 登出、清除数据或切换账号/服务器时清除服务器强制策略，恢复用户自主设置。
  static Future<bool> clearServerPolicy() {
    return _serialized(() async {
      final prefs = await SharedPreferences.getInstance();
      return _clearServerPolicyLocked(prefs);
    });
  }

  static Future<bool> _clearServerPolicyLocked(SharedPreferences prefs) async {
    _ensureMethodCallHandler();
    final userSs = prefs.getBool(_keyUserScreenshot) ?? _defaultPrevent;
    final userSr = prefs.getBool(_keyUserRecording) ?? _defaultPrevent;

    await prefs.setBool(_keyServerForcedScreenshot, false);
    await prefs.setBool(_keyServerForcedRecording, false);
    await prefs.setBool(_keyServerForcedLegacy, false);
    await prefs.remove(_keyServerForcedBase);
    await prefs.setBool(_keyEffectiveScreenshot, userSs);
    await prefs.setBool(_keyEffectiveRecording, userSr);

    _userPreventScreenRecording = userSr;
    _syncNotifiers(false, false);
    if (!userSr) {
      showRecordingPrivacyOverlay.value = false;
    }

    return _applyNative(
      preventScreenshot: userSs,
      preventScreenRecording: userSr,
    );
  }

  /// 更新用户自主的「禁止截屏」或「禁止录屏」开关并同步到原生层。
  /// 若对应单项已被当前服务器强制开启，则拒绝用户关闭并继续保持强制开启状态（返回 false）。
  static Future<bool> update({
    bool? preventScreenshot,
    bool? preventScreenRecording,
  }) {
    return _serialized(() async {
      _ensureMethodCallHandler();
      final prefs = await SharedPreferences.getInstance();
      final forced = _readForcedFromPrefs(prefs);
      _syncNotifiers(forced.forceSs, forced.forceSr);

      final blockedSs = preventScreenshot == false && forced.forceSs;
      final blockedSr = preventScreenRecording == false && forced.forceSr;

      final curUserSs = prefs.getBool(_keyUserScreenshot) ?? _defaultPrevent;
      final curUserSr = prefs.getBool(_keyUserRecording) ?? _defaultPrevent;

      final nextUserSs = blockedSs
          ? curUserSs
          : (preventScreenshot ?? curUserSs);
      final nextUserSr = blockedSr
          ? curUserSr
          : (preventScreenRecording ?? curUserSr);

      final effSs = forced.forceSs || nextUserSs;
      final effSr = forced.forceSr || nextUserSr;

      await prefs.setBool(_keyUserScreenshot, nextUserSs);
      await prefs.setBool(_keyUserRecording, nextUserSr);
      await prefs.setBool(_keyEffectiveScreenshot, effSs);
      await prefs.setBool(_keyEffectiveRecording, effSr);

      _userPreventScreenRecording = nextUserSr;
      if (!effSr) {
        showRecordingPrivacyOverlay.value = false;
      }

      final nativeOk = await _applyNative(
        preventScreenshot: effSs,
        preventScreenRecording: effSr,
      );
      if (blockedSs || blockedSr) {
        return false;
      }
      return nativeOk;
    });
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
