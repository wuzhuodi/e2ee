import 'dart:async';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:web/web.dart' as web;

String _url(Uint8List bytes, String mime) => web.URL.createObjectURL(
  web.Blob([bytes.toJS].toJS, web.BlobPropertyBag(type: mime)),
);

String videoUrl(Uint8List bytes, String? mime) => _url(
  bytes,
  const {'video/webm', 'video/quicktime', 'video/mp4'}.contains(mime)
      ? mime!
      : 'video/mp4',
);
void releaseUrl(String url) => web.URL.revokeObjectURL(url);

void download(Uint8List bytes, String name) {
  final url = _url(bytes, 'application/octet-stream');
  web.HTMLAnchorElement()
    ..href = url
    ..download = name
    ..click();
  Timer(const Duration(seconds: 30), () => releaseUrl(url));
}

Future<void> requestNotifications() async {
  try {
    if (web.Notification.permission == 'default') {
      await web.Notification.requestPermission().toDart;
    }
  } catch (_) {
    // Browser may not implement desktop notifications.
  }
}

void notify() {
  if (web.Notification.permission == 'granted') {
    web.Notification('E2EE App', web.NotificationOptions(body: '收到新的加密消息'));
  }
}
