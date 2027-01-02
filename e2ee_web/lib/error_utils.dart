import 'dart:async';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:libsignal/libsignal.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api.dart';
import 'l10n/app_locale.dart';
import 'l10n/server_messages.dart';
import 'update_checker.dart';
import 'vault.dart';

/// Maps low-level exceptions to user-friendly localized messages without leaking
/// raw stack traces, HTTP wrappers, technical terms, or untranslated strings.
String friendlyErrorMessage(Object error, {String? fallback}) {
  final l10n = appL10n;
  final lang = AppLocaleController.instance.language;
  final fb = fallback ?? l10n.errGenericFallback;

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
      return l10n.errScreenPolicyWebUnsupported;
    }
    final detail = error.serverDetail?.trim();
    if (detail != null && detail.isNotEmpty) {
      final translated = translateServerMessage(detail, language: lang);
      if (translated != null && _isFriendlyMessage(translated, lang)) {
        return translated;
      }
    }
    return switch (error.statusCode) {
      400 => l10n.errHttp400,
      401 => l10n.errHttp401,
      403 => l10n.errHttp403,
      404 => l10n.errHttp404,
      409 => l10n.errHttp409,
      413 => l10n.errHttp413,
      429 => l10n.errHttp429,
      >= 500 => l10n.errHttp5xx,
      _ => fb,
    };
  }

  if (error is TimeoutException) {
    final msg = _tryLocalizedUserMessage(error.message, lang);
    if (msg != null) return msg;
    return l10n.errTimeout;
  }

  if (error is http.ClientException) {
    return l10n.errHttpClientWeb;
  }

  if (error is WebSocketChannelException) {
    return l10n.errWebSocketDisconnected;
  }

  if (error is FormatException) {
    final msg = _tryLocalizedUserMessage(error.message, lang);
    if (msg != null) return msg;
    return l10n.errInvalidFormat;
  }

  if (error is ArgumentError) {
    final msg = _tryLocalizedUserMessage(error.message?.toString(), lang);
    if (msg != null) return msg;
    return l10n.errInvalidArgument;
  }

  if (error is StateError) {
    final msg = _tryLocalizedUserMessage(error.message, lang);
    if (msg != null) return msg;
    return fb;
  }

  if (error is LibSignalException) {
    return switch (error.code) {
      LibSignalErrorCode.untrustedIdentity => l10n.errSignalUntrustedIdentity,
      LibSignalErrorCode.invalidMessage => l10n.errSignalInvalidMessage,
      LibSignalErrorCode.sessionNotFound ||
      LibSignalErrorCode.invalidSession => l10n.errSignalInvalidSession,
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
        return l10n.errBioCanceled;
      case 'AUTH_LOCKOUT':
        return l10n.errBioLockout;
      case 'AUTH_FAILED':
        return l10n.errBioAuthFailed;
      case 'KEY_INVALIDATED':
        return l10n.errBioKeyInvalidated;
      case 'UNSUPPORTED':
        return l10n.errBioUnsupported;
    }
    final msg = _tryLocalizedUserMessage(error.message, lang);
    if (msg != null) return msg;
    return fb;
  }

  return _stripTechPrefix(error.toString(), fb, lang);
}

String _stripTechPrefix(String raw, String fallback, AppLanguage lang) {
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
  return _tryLocalizedUserMessage(s, lang) ?? fallback;
}

String? _tryLocalizedUserMessage(String? raw, AppLanguage lang) {
  final msg = raw?.trim();
  if (msg == null || msg.isEmpty) return null;
  if (lang == AppLanguage.en && _cjkPattern.hasMatch(msg)) {
    final translated = translateServerMessage(msg, language: lang);
    if (translated != null && _isFriendlyMessage(translated, lang)) {
      return translated;
    }
    return null;
  }
  return _isFriendlyMessage(msg, lang) ? msg : null;
}

/// Checks whether [s] is safe and appropriate to show directly to end users
/// in [lang] (filtering raw exceptions, HTTP dumps, stack traces, and wrong-locale leaks).
bool _isFriendlyMessage(String s, AppLanguage lang) {
  if (s.isEmpty || s.length > 160) return false;
  if (_techLeakPattern.hasMatch(s)) return false;
  if (lang == AppLanguage.zh) {
    return _cjkPattern.hasMatch(s);
  }
  if (_cjkPattern.hasMatch(s)) return false;
  if (_enTechLeakPattern.hasMatch(s)) return false;
  return _asciiLetterPattern.hasMatch(s);
}

final RegExp _cjkPattern = RegExp(r'[\u4e00-\u9fff]');
final RegExp _asciiLetterPattern = RegExp(r'[A-Za-z]');

final RegExp _techLeakPattern = RegExp(
  r'(Exception|Error:|OSStatus=|HTTP\s+[45]\d\d|aead::|errno\s*=|stack\s*trace|^\s*#0\b|\{"detail")',
  caseSensitive: false,
);

final RegExp _enTechLeakPattern = RegExp(
  r'(Instance of\b|Null check operator|RangeError|TypeError|NoSuchMethodError|UnsupportedError|Unexpected character|Invalid radix|XMLHttpRequest|Failed to fetch|Bad state|dart:|package:|0x[0-9a-f]{4,})',
  caseSensitive: false,
);
