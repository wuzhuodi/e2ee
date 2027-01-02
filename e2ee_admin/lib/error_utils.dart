import 'dart:async';
import 'dart:io';

import 'package:dartssh2/dartssh2.dart';

import 'l10n/app_locale.dart';
import 'l10n/remote_messages.dart';

class AdminOperationException implements Exception {
  const AdminOperationException(this.userMessage);

  final String userMessage;

  @override
  String toString() => userMessage;
}

bool _looksLikeLowLevelParseError(String message) {
  final lower = message.toLowerCase();
  return lower.contains('unexpected character') ||
      lower.contains('unexpected end of input') ||
      lower.contains('invalid radix') ||
      lower.contains('invalid base64') ||
      lower.contains('invalid pem') ||
      lower.contains('invalid utf-8') ||
      lower.contains('unexpected extension') ||
      lower.contains('missing extension') ||
      lower.contains('format exception');
}

bool _looksLikeTechnicalError(String raw) {
  if (raw.startsWith('Instance of ')) return true;
  if (raw.contains('\n#0 ')) return true;
  if (raw.contains('Bad state:') || raw.contains('Null check operator')) {
    return true;
  }
  return RegExp(
    r'\b(StateError|RangeError|TypeError|ArgumentError|NoSuchMethodError|'
    r'UnsupportedError|AssertionError|FormatException|StackTrace)\b',
  ).hasMatch(raw);
}

String friendlyAdminError(
  Object error, {
  String? fallback,
}) {
  final l10n = appL10n;
  final fallbackMsg = fallback ?? l10n.errOperationFailed;

  if (error is AdminOperationException) {
    return translateRemoteMessage(error.userMessage);
  }
  if (error is Error) {
    return fallbackMsg;
  }
  if (error is TimeoutException) {
    return l10n.errTimeout;
  }
  if (error is SSHAuthFailError) {
    return l10n.errSshAuthFailed;
  }
  if (error is SSHAuthAbortError) {
    return l10n.errSshAuthAborted;
  }
  if (error is SSHHostkeyError) {
    return l10n.errSshHostKeyFailed;
  }
  if (error is SSHChannelOpenError) {
    return l10n.errSshChannelOpenFailed;
  }
  if (error is SocketException) {
    final msg = error.message.toLowerCase();
    if (msg.contains('refused')) {
      return l10n.errSocketRefused;
    }
    if (msg.contains('timed out')) {
      return l10n.errSocketTimedOut;
    }
    if (msg.contains('failed host lookup')) {
      return l10n.errSocketHostLookup;
    }
    return l10n.errSocketGeneric;
  }
  if (error is FileSystemException) {
    return l10n.errFileSystem;
  }
  if (error is FormatException) {
    final m = error.message.trim();
    if (m.isNotEmpty) {
      if (RegExp(r'[\u4e00-\u9fff]').hasMatch(m)) {
        return translateRemoteMessage(m);
      }
      if (AppLocaleController.instance.isEnglish &&
          !_looksLikeLowLevelParseError(m)) {
        return m;
      }
    }
    return l10n.errInvalidFormat;
  }
  final raw =
      error.toString().replaceFirst(RegExp(r'^Exception:\s*'), '').trim();
  if (raw.isNotEmpty) {
    if (RegExp(r'[\u4e00-\u9fff]').hasMatch(raw)) {
      return translateRemoteMessage(raw);
    }
    if (AppLocaleController.instance.isEnglish &&
        !_looksLikeTechnicalError(raw)) {
      return raw;
    }
  }
  return fallbackMsg;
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
