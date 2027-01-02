import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';

import 'l10n/app_locale.dart';

/// 跨平台（Android / iOS / Windows）本地消息通知服务。
class NotificationService {
  NotificationService._();

  static final NotificationService instance = NotificationService._();
  static const MethodChannel _windowChannel =
      MethodChannel('com.example.e2ee_app/window');

  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;
  int _nextId = 100;

  /// 当前正在打开查看的会话 ID（单聊为用户名，群聊为 `group:<id>`），避免重复提醒。
  String? activeConversationId;

  /// App 当前是否处于前台可见状态。
  bool isAppForeground = true;

  /// 是否启用本地通知（同步自用户偏好）。
  bool enabled = true;

  Future<void> init() async {
    if (_initialized || kIsWeb) return;
    try {
      const androidSettings =
          AndroidInitializationSettings('@mipmap/ic_launcher');
      const darwinSettings = DarwinInitializationSettings(
        requestAlertPermission: true,
        requestBadgePermission: true,
        requestSoundPermission: true,
      );
      const windowsSettings = WindowsInitializationSettings(
        appName: 'Qivern',
        appUserModelId: 'com.example.e2ee_app',
        guid: '8f3b2c4e-9d1a-4b67-a52e-7c4d1e2f9a01',
      );
      const settings = InitializationSettings(
        android: androidSettings,
        iOS: darwinSettings,
        macOS: darwinSettings,
        windows: windowsSettings,
      );
      await _plugin.initialize(
        settings: settings,
        onDidReceiveNotificationResponse: (_) {
          if (!kIsWeb && Platform.isWindows) {
            _windowChannel.invokeMethod<void>('showWindow').catchError((_) {});
          }
        },
      );

      if (Platform.isAndroid) {
        final androidImpl = _plugin.resolvePlatformSpecificImplementation<
            AndroidFlutterLocalNotificationsPlugin>();
        await androidImpl?.requestNotificationsPermission();
      } else if (Platform.isIOS) {
        final iosImpl = _plugin.resolvePlatformSpecificImplementation<
            IOSFlutterLocalNotificationsPlugin>();
        await iosImpl?.requestPermissions(
          alert: true,
          badge: true,
          sound: true,
        );
      }
      _initialized = true;
    } catch (e) {
      debugPrint('初始化通知服务失败（将静默降级）: $e');
    }
  }

  /// 收到新消息时弹出隐私保护系统通知（绝不在通知栏暴露发送者与消息内容）：
  /// - 锁定态（[forceShow] == true）：无论前台或后台均弹出通知；
  /// - 解锁态：仅当前台正打开该会话时不打扰，其余情况均弹出通知。
  Future<void> showMessageNotification({
    String? conversationId,
    bool forceShow = false,
  }) async {
    if (!enabled || kIsWeb) return;
    if (!forceShow &&
        isAppForeground &&
        conversationId != null &&
        activeConversationId == conversationId) {
      return;
    }
    if (!_initialized) {
      await init();
      if (!_initialized) return;
    }

    try {
      final l10n = appL10n;
      final androidDetails = AndroidNotificationDetails(
        'e2ee_messages',
        l10n.notifChannelName,
        channelDescription: l10n.notifChannelDesc,
        importance: Importance.high,
        priority: Priority.high,
        visibility: NotificationVisibility.private,
      );
      const darwinDetails = DarwinNotificationDetails(
        presentAlert: true,
        presentBanner: true,
        presentList: true,
        presentBadge: true,
        presentSound: true,
      );
      const windowsDetails = WindowsNotificationDetails();
      final details = NotificationDetails(
        android: androidDetails,
        iOS: darwinDetails,
        macOS: darwinDetails,
        windows: windowsDetails,
      );

      final id = _nextId++;
      if (_nextId > 100000) _nextId = 100;
      await _plugin.show(
        id: id,
        title: l10n.notifTitle,
        body: l10n.notifBody,
        notificationDetails: details,
        payload: null,
      );
    } catch (e) {
      debugPrint('发送本地通知失败: $e');
    }
  }
}
