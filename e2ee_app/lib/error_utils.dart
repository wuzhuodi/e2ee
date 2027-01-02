import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:gal/gal.dart';
import 'package:http/http.dart' as http;
import 'package:libsignal/libsignal.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api.dart';
import 'l10n/app_locale.dart';
import 'l10n/server_messages.dart';
import 'update_checker.dart';
import 'vault.dart';

/// 将底层异常映射为面向普通用户的清晰多语言提示，绝不暴露堆栈、状态码外壳或技术名词。
String friendlyErrorMessage(
  Object error, {
  String? fallback,
}) {
  final l10n = appL10n;
  final resolvedFallback = fallback ?? l10n.errGenericFallback;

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
    final detail = error.serverDetail?.trim();
    if (detail != null && detail.isNotEmpty) {
      if (AppLocaleController.instance.isChinese) {
        if (_isFriendlyMessage(detail)) {
          return detail;
        }
      } else {
        final translated = translateServerMessage(detail);
        if (translated != null) {
          return translated;
        }
      }
    }
    return switch (error.statusCode) {
      400 => l10n.errHttp400,
      401 => l10n.errHttp401,
      403 => l10n.errHttp403,
      404 => l10n.errHttp404,
      409 => l10n.errHttp409,
      413 => l10n.errHttp413,
      426 => l10n.errHttp426,
      429 => l10n.errHttp429,
      >= 500 => l10n.errHttp5xx,
      _ => resolvedFallback,
    };
  }

  if (error is TimeoutException) {
    final msg = error.message?.trim();
    if (msg != null && _isFriendlyMessage(msg)) {
      return msg;
    }
    return l10n.errTimeout;
  }

  if (error is HandshakeException || error is TlsException) {
    return l10n.errTls;
  }

  if (error is SocketException || error is http.ClientException) {
    return l10n.errNetwork;
  }

  if (error is WebSocketChannelException) {
    return l10n.errWebSocket;
  }

  if (error is FileSystemException) {
    return l10n.errFileSystem;
  }

  if (error is GalException) {
    return switch (error.type) {
      GalExceptionType.accessDenied => l10n.errGalDenied,
      GalExceptionType.notEnoughSpace => l10n.errGalNoSpace,
      GalExceptionType.notSupportedFormat => l10n.errGalUnsupported,
      _ => l10n.errGalGeneric,
    };
  }

  if (error is FormatException) {
    final msg = error.message.trim();
    if (_isFriendlyMessage(msg)) {
      return msg;
    }
    return l10n.errFormat;
  }

  if (error is ArgumentError) {
    final msg = error.message?.toString().trim();
    if (msg != null && _isFriendlyMessage(msg)) {
      return msg;
    }
    return l10n.errArgument;
  }

  if (error is StateError) {
    final msg = error.message.trim();
    if (_isFriendlyMessage(msg)) {
      return msg;
    }
    return resolvedFallback;
  }

  if (error is LibSignalException) {
    return switch (error.code) {
      LibSignalErrorCode.untrustedIdentity => l10n.errSignalUntrustedIdentity,
      LibSignalErrorCode.invalidMessage => l10n.errSignalInvalidMessage,
      LibSignalErrorCode.sessionNotFound ||
      LibSignalErrorCode.invalidSession =>
        l10n.errSignalSessionInvalid,
      _ => l10n.errSignalGeneric,
    };
  }

  if (error is PlatformException) {
    switch (error.code) {
      case 'camera_access_denied':
        return l10n.errCameraDenied;
      case 'photo_access_denied':
        return l10n.errPhotoDenied;
      case 'AUTH_CANCELED':
        return l10n.errAuthCanceled;
      case 'AUTH_LOCKOUT':
        return l10n.errAuthLockout;
      case 'AUTH_FAILED':
        return l10n.errAuthFailed;
      case 'KEY_INVALIDATED':
        return l10n.errKeyInvalidated;
      case 'UNSUPPORTED':
        return l10n.errBiometricUnsupported;
    }
    final msg = error.message?.trim();
    if (msg != null && _isFriendlyMessage(msg)) {
      return msg;
    }
    return resolvedFallback;
  }

  return _stripTechPrefix(error.toString(), resolvedFallback);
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
  if (!AppLocaleController.instance.isChinese) {
    final translated = translateServerMessage(s);
    if (translated != null) return translated;
  }
  if (!_isFriendlyMessage(s)) {
    return fallback;
  }
  return s;
}

/// 判断文案是否为适合直接展示给普通用户的清晰提示：
/// - 中文模式下保持原有策略（要求包含中文且无技术泄漏）；
/// - 英文模式下拒绝残留中文及技术堆栈/底层异常信息，放行可读英文提示。
bool _isFriendlyMessage(String s) {
  if (s.isEmpty || s.length > 180) return false;
  if (_techLeakPattern.hasMatch(s)) return false;
  if (AppLocaleController.instance.isChinese) {
    if (s.length > 160) return false;
    return _cjkPattern.hasMatch(s);
  }
  if (_cjkPattern.hasMatch(s)) return false;
  if (_englishTechLeakPattern.hasMatch(s)) return false;
  return RegExp(r'[A-Za-z]').hasMatch(s) && s.contains(' ');
}

final RegExp _cjkPattern = RegExp(r'[\u4e00-\u9fff]');

final RegExp _techLeakPattern = RegExp(
  r'(Exception|Error:|OSStatus=|HTTP\s+[45]\d\d|aead::|errno\s*=|stack\s*trace|^\s*#0\b|\{"detail")',
  caseSensitive: false,
);

final RegExp _englishTechLeakPattern = RegExp(
  r'(Future not completed|Unexpected character|Unexpected end of input|Null check operator|NoSuchMethodError|RangeError|is not a subtype of|Instance of |dart:|package:|XMLHttpRequest|ECONNREFUSED|ETIMEDOUT|0x[0-9a-f]{4,})',
  caseSensitive: false,
);
