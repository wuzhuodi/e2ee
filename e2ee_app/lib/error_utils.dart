import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:libsignal/libsignal.dart';

import 'api.dart';
import 'vault.dart';

/// 将底层异常映射为面向用户的清晰中文提示，避免直接暴露 `Exception:` 或堆栈细节。
String friendlyErrorMessage(
  Object error, {
  String fallback = '操作失败，请稍后重试',
}) {
  if (error is VaultRateLimitedException ||
      error is VaultWrongPasswordException ||
      error is VaultWrongPinException ||
      error is VaultPinLockedException ||
      error is VaultBiometricInvalidatedException ||
      error is VaultBiometricFailedException) {
    return error.toString();
  }

  if (error is ApiException) {
    return switch (error.statusCode) {
      400 => '请求参数有误，请检查后重试',
      401 => '用户名或密码错误，或登录状态已过期',
      403 => '没有权限执行该操作',
      404 => '目标账号或群组不存在',
      409 => '操作冲突，请刷新后重试',
      413 => '文件体积超出服务器限制',
      429 => '请求过于频繁，请稍后再试',
      >= 500 => '服务器内部异常，请稍后再试',
      _ => _stripTechPrefix(error.message, fallback),
    };
  }

  if (error is TimeoutException) {
    final msg = error.message?.trim();
    if (msg != null && msg.isNotEmpty && _containsChinese(msg)) {
      return msg;
    }
    return '连接服务器超时，请检查服务器地址、本地网络权限或防火墙';
  }

  if (error is HandshakeException || error is TlsException) {
    return 'HTTPS 证书校验失败，请检查服务器 TLS 配置';
  }

  if (error is SocketException) {
    return '无法连接到服务器，请检查网络连接、服务器地址或防火墙设置';
  }

  if (error is FormatException) {
    return '输入格式或数据内容异常，请检查后重试';
  }

  if (error is ArgumentError) {
    final msg = error.message?.toString().trim();
    if (msg != null && msg.isNotEmpty && _containsChinese(msg)) {
      return msg;
    }
    return '输入参数不符合要求，请检查后重试';
  }

  if (error is StateError) {
    final msg = error.message.trim();
    if (msg.isNotEmpty && _containsChinese(msg)) {
      return msg;
    }
    return fallback;
  }

  if (error is LibSignalException) {
    return switch (error.code) {
      LibSignalErrorCode.untrustedIdentity => '对方安全码已变更，请先核对安全码',
      LibSignalErrorCode.invalidMessage => '本地密钥或密文校验失败，请确认密码正确或重置本地数据',
      LibSignalErrorCode.sessionNotFound ||
      LibSignalErrorCode.invalidSession =>
        '加密会话已失效，请重新建立连接后重试',
      _ => '加解密处理失败，请稍后重试',
    };
  }

  if (error is PlatformException) {
    final msg = error.message?.trim();
    if (msg != null && msg.isNotEmpty && _containsChinese(msg)) {
      return msg;
    }
    return fallback;
  }

  return _stripTechPrefix(error.toString(), fallback);
}

String _stripTechPrefix(String raw, String fallback) {
  var s = raw.trim();
  for (final prefix in const [
    'Exception: ',
    'StateError: ',
    'Bad state: ',
    'Invalid argument(s): ',
    'FormatException: ',
  ]) {
    if (s.startsWith(prefix)) {
      s = s.substring(prefix.length).trim();
    }
  }
  if (s.isEmpty || !_containsChinese(s)) {
    return fallback;
  }
  return s;
}

bool _containsChinese(String s) => RegExp(r'[\u4e00-\u9fff]').hasMatch(s);
