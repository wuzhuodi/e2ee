import 'dart:async';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:libsignal/libsignal.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api.dart';
import 'update_checker.dart';
import 'vault.dart';

/// 将底层异常映射为面向普通用户的清晰中文提示，绝不暴露英文堆栈、状态码外壳或技术名词。
String friendlyErrorMessage(Object error, {String fallback = '操作失败，请稍后重试'}) {
  if (error is UpdateCheckException) {
    return error.message;
  }

  if (error is VaultRateLimitedException ||
      error is VaultWrongPasswordException ||
      error is VaultWrongPinException ||
      error is VaultPinLockedException ||
      error is VaultBiometricInvalidatedException ||
      error is VaultBiometricFailedException) {
    return error.toString();
  }

  if (error is ApiException) {
    if (error.statusCode == 426) {
      return '该账号要求系统级屏幕保护，请使用原生客户端登录';
    }
    final detail = error.serverDetail?.trim();
    if (detail != null && _isFriendlyChinese(detail)) {
      return detail;
    }
    return switch (error.statusCode) {
      400 => '输入内容有误，请检查后重试',
      401 => '用户名或密码错误，或登录已过期，请重新登录',
      403 => '当前没有权限执行此操作',
      404 => '未找到目标账号、群聊或文件',
      409 => '操作冲突，请刷新后重试',
      413 => '文件过大，超出服务器允许的上限',
      429 => '操作过于频繁，请稍后再试',
      >= 500 => '服务器暂时不可用，请稍后再试',
      _ => fallback,
    };
  }

  if (error is TimeoutException) {
    final msg = error.message?.trim();
    if (msg != null && _isFriendlyChinese(msg)) {
      return msg;
    }
    return '连接服务器超时，请检查网络、服务器地址或本地网络权限';
  }

  if (error is http.ClientException) {
    return '无法连接，请检查地址、网络和证书，并确认服务器允许此网页跨域访问';
  }

  if (error is WebSocketChannelException) {
    return '与服务器的实时连接已断开，请检查网络后重试';
  }

  if (error is FormatException) {
    final msg = error.message.trim();
    if (_isFriendlyChinese(msg)) {
      return msg;
    }
    return '数据格式异常，无法处理';
  }

  if (error is ArgumentError) {
    final msg = error.message?.toString().trim();
    if (msg != null && _isFriendlyChinese(msg)) {
      return msg;
    }
    return '输入内容不符合要求，请检查后重试';
  }

  if (error is StateError) {
    final msg = error.message.trim();
    if (_isFriendlyChinese(msg)) {
      return msg;
    }
    return fallback;
  }

  if (error is LibSignalException) {
    return switch (error.code) {
      LibSignalErrorCode.untrustedIdentity => '对方安全码已变更，请先核对安全码',
      LibSignalErrorCode.invalidMessage => '本地密钥或数据校验失败，请确认密码正确或重置本地数据',
      LibSignalErrorCode.sessionNotFound ||
      LibSignalErrorCode.invalidSession => '加密会话已失效，请稍后重试或重新建立连接',
      _ => '消息加解密失败，请稍后重试',
    };
  }

  if (error is PlatformException) {
    switch (error.code) {
      case 'camera_access_denied':
        return '未获得相机权限，请在系统设置中允许访问相机';
      case 'photo_access_denied':
        return '未获得相册权限，请在系统设置中允许访问相册';
      case 'AUTH_CANCELED':
        return '已取消生物识别验证';
      case 'AUTH_LOCKOUT':
        return '生物识别失败次数过多已暂时锁定，请稍后再试或使用本地主密码';
      case 'AUTH_FAILED':
        return '生物验证未通过或已取消';
      case 'KEY_INVALIDATED':
        return '检测到设备生物特征已变更，请使用本地主密码解锁';
      case 'UNSUPPORTED':
        return '当前设备不支持硬件生物验证，请使用主密码或 PIN 码';
    }
    final msg = error.message?.trim();
    if (msg != null && _isFriendlyChinese(msg)) {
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
    'ClientException: ',
    'SocketException: ',
    'FileSystemException: ',
    'TimeoutException: ',
  ]) {
    if (s.startsWith(prefix)) {
      s = s.substring(prefix.length).trim();
    }
  }
  if (!_isFriendlyChinese(s)) {
    return fallback;
  }
  return s;
}

/// 判断文案是否为适合直接展示给普通用户的清晰中文（过滤含异常名、HTTP 原始响应、系统错误码与堆栈的文本）。
bool _isFriendlyChinese(String s) {
  if (s.isEmpty || s.length > 160) return false;
  if (!RegExp(r'[\u4e00-\u9fff]').hasMatch(s)) return false;
  if (_techLeakPattern.hasMatch(s)) return false;
  return true;
}

final RegExp _techLeakPattern = RegExp(
  r'(Exception|Error:|OSStatus=|HTTP\s+[45]\d\d|aead::|errno\s*=|stack\s*trace|^\s*#0\b|\{"detail")',
  caseSensitive: false,
);
