import 'dart:async';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';

class AdminOperationException implements Exception {
  const AdminOperationException(this.userMessage);

  final String userMessage;

  @override
  String toString() => userMessage;
}

String friendlyAdminError(
  Object error, {
  String fallback = '操作失败，请检查网络连接或服务器配置',
}) {
  if (error is AdminOperationException) {
    return error.userMessage;
  }
  if (error is TimeoutException) {
    return '连接或命令执行超时，请检查服务器 IP、SSH 端口及网络代理设置';
  }
  if (error is SSHAuthFailError) {
    return 'SSH 认证失败，请检查用户名、密码或私钥是否正确';
  }
  if (error is SSHAuthAbortError) {
    return '已取消连接（主机指纹未确认或认证中止）';
  }
  if (error is SSHHostkeyError) {
    return '服务器 SSH 主机密钥校验未通过，连接已中止';
  }
  if (error is SSHChannelOpenError) {
    return '无法打开远程 SSH 会话通道，请稍后重试';
  }
  if (error is SocketException) {
    final msg = error.message.toLowerCase();
    if (msg.contains('refused')) {
      return '连接被拒绝，请确认服务器 SSH 服务已启动且端口号正确';
    }
    if (msg.contains('timed out')) {
      return '连接服务器超时，请检查防火墙或本地代理（如 TUN 模式）是否拦截了 SSH 端口';
    }
    if (msg.contains('failed host lookup')) {
      return '无法解析服务器域名或地址，请检查输入是否正确';
    }
    return '网络连接异常，无法通过 SSH 连接到服务器';
  }
  if (error is FileSystemException) {
    return '本地文件读写失败，请检查文件路径和访问权限';
  }
  if (error is FormatException) {
    final m = error.message.trim();
    if (RegExp(r'[\u4e00-\u9fff]').hasMatch(m)) {
      return m;
    }
    return '密钥或返回数据格式无效，请检查私钥内容或服务端目录';
  }
  final raw = error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '').trim();
  if (raw.isNotEmpty && RegExp(r'[\u4e00-\u9fff]').hasMatch(raw)) {
    return raw;
  }
  return fallback;
}

String formatBytes(int bytes) {
  if (bytes <= 0) return '0 B';
  if (bytes < 1024) return '$bytes B';
  if (bytes < 1024 * 1024) {
    return '${(bytes / 1024).toStringAsFixed(1)} KB';
  }
  if (bytes < 1024 * 1024 * 1024) {
    return '${(bytes / (1024 * 1024)).toStringAsFixed(2)} MB';
  }
  return '${(bytes / (1024 * 1024 * 1024)).toStringAsFixed(2)} GB';
}
