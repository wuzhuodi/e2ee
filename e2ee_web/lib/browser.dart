import 'dart:async';
import 'dart:js_interop';
import 'dart:js_interop_unsafe';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

import 'l10n/app_locale.dart';

final Map<String, Timer> _activeDownloadUrls = <String, Timer>{};
final Set<String> _activeVideoUrls = <String>{};

String _url(Uint8List bytes, String mime) => web.URL.createObjectURL(
  web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime)),
);

String videoUrl(Uint8List bytes, String? mime) {
  final url = _url(
    bytes,
    const {'video/webm', 'video/quicktime', 'video/mp4'}.contains(mime)
        ? mime!
        : 'video/mp4',
  );
  _activeVideoUrls.add(url);
  return url;
}

void releaseUrl(String url) {
  _activeDownloadUrls.remove(url)?.cancel();
  _activeVideoUrls.remove(url);
  web.URL.revokeObjectURL(url);
}

/// 锁屏或销毁客户端时立即撤销所有尚未过期的下载与视频预览 blob: URL，防止明文驻留浏览器内存。
void revokeAllDownloadUrls() {
  final entries = _activeDownloadUrls.entries.toList();
  _activeDownloadUrls.clear();
  for (final entry in entries) {
    entry.value.cancel();
    try {
      web.URL.revokeObjectURL(entry.key);
    } catch (_) {}
  }
  final videos = _activeVideoUrls.toList();
  _activeVideoUrls.clear();
  for (final url in videos) {
    try {
      web.URL.revokeObjectURL(url);
    } catch (_) {}
  }
}

void download(Uint8List bytes, String name) {
  final url = _url(bytes, 'application/octet-stream');
  web.HTMLAnchorElement()
    ..href = url
    ..download = name
    ..click();
  _activeDownloadUrls[url] = Timer(
    const Duration(seconds: 30),
    () => releaseUrl(url),
  );
}

bool _supportsNotifications() {
  try {
    return globalContext.has('Notification');
  } catch (_) {
    return false;
  }
}

Future<void> requestNotifications() async {
  if (!_supportsNotifications()) return;
  try {
    if (web.Notification.permission == 'default') {
      await web.Notification.requestPermission().toDart;
    }
  } catch (_) {
    // Browser may not implement desktop notifications.
  }
}

void notify() {
  if (!_supportsNotifications()) return;
  try {
    if (web.Notification.permission == 'granted') {
      web.Notification(
        'Qivern',
        web.NotificationOptions(body: appL10n.notifNewEncryptedMessage),
      );
    }
  } catch (_) {
    // Browser may block notifications in restricted contexts.
  }
}
