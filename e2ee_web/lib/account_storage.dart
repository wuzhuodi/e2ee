import 'dart:convert';

import 'package:cryptography/dart.dart' as crypto_dart;

/// 规范化服务器地址：协议与主机名小写、补全默认端口、去掉末尾斜杠，
/// 保证 `HTTP://Host:80/`、`http://host` 等写法映射到同一服务器。
String normalizeServerBase(String base) {
  final raw = base.trim();
  final uri = Uri.tryParse(raw);
  if (uri == null || uri.host.isEmpty) {
    return raw.toLowerCase().replaceAll(RegExp(r'/+$'), '');
  }
  final scheme = uri.scheme.toLowerCase();
  final host = uri.host.toLowerCase();
  final path = uri.path.replaceAll(RegExp(r'/+$'), '');
  return '$scheme://$host:${uri.port}$path';
}

/// 计算「服务器 + 用户名」维度的本地存储命名空间 ID。
///
/// 本地保险库元数据、PIN/生物解锁槽、Signal 身份钥与会话、聊天数据库文件全部以此 ID 隔离，
/// 不同服务器上的同名账号会得到完全独立的 DEK、Signal 身份钥与数据库，互不覆盖、互不可解。
String accountStorageId(String base, String username) {
  final input = utf8.encode(
    'e2ee/account-storage/v1\n${normalizeServerBase(base)}\n$username',
  );
  final digest = const crypto_dart.DartSha256().hashSync(input).bytes;
  final buf = StringBuffer('acct_');
  for (final b in digest.take(16)) {
    buf.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return buf.toString();
}
