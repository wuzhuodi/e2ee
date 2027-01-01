import 'package:flutter/foundation.dart';

import 'browser.dart' as browser;

class NotificationService {
  NotificationService._();
  static final instance = NotificationService._();
  String? activeConversationId;
  bool isAppForeground = true;
  bool enabled = true;

  Future<void> showMessageNotification({
    String? conversationId,
    bool forceShow = false,
  }) async {
    if (!enabled ||
        (!forceShow &&
            isAppForeground &&
            conversationId != null &&
            activeConversationId == conversationId)) {
      return;
    }
    try {
      browser.notify();
    } catch (e) {
      debugPrint('浏览器无法显示通知: $e');
    }
  }
}
