import 'app_locale.dart';

/// Translates known Chinese error/status strings emitted by the embedded
/// Python remote agent (`remote_agent_script.dart`) or shell wrapper into the
/// active application locale while keeping the wire protocol 100% compatible
/// with existing servers.
String translateRemoteMessage(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty) return raw;

  final l10n = appL10n;

  if (trimmed == '__E2EE_VENV_NOT_FOUND__' ||
      trimmed == '未找到服务端 Python 虚拟环境，请确认部署路径是否正确') {
    return l10n.sshVenvNotFound;
  }

  if (!AppLocaleController.instance.isEnglish) {
    return raw;
  }

  switch (trimmed) {
    case '用户名格式无效（需为 1~64 位且不能包含空白或控制字符）':
      return l10n.sshRemoteInvalidUsername;
    case '缺少管理请求参数':
      return l10n.sshRemoteMissingParams;
    case '管理请求参数解码失败':
      return l10n.sshRemoteDecodeFailed;
    case '密码长度至少需要 8 位':
      return l10n.sshRemotePasswordTooShort;
    case '新密码长度至少需要 8 位':
      return l10n.sshRemoteNewPasswordTooShort;
    case '该群组不存在或已被解散':
      return l10n.sshRemoteGroupNotFound;
  }

  final appDirMatch =
      RegExp(r'^未在 (.+) 找到服务端程序目录，请检查部署路径$').firstMatch(trimmed);
  if (appDirMatch != null) {
    return l10n.sshRemoteAppDirNotFound(appDirMatch.group(1)!);
  }

  final userExistsMatch = RegExp(r'^用户 (.+) 已存在$').firstMatch(trimmed);
  if (userExistsMatch != null) {
    return l10n.sshRemoteUserExists(userExistsMatch.group(1)!);
  }

  final userNotFoundMatch = RegExp(r'^用户 (.+) 不存在$').firstMatch(trimmed);
  if (userNotFoundMatch != null) {
    return l10n.sshRemoteUserNotFound(userNotFoundMatch.group(1)!);
  }

  final unknownActionMatch =
      RegExp(r'^未知管理操作:\s*(.+)$').firstMatch(trimmed);
  if (unknownActionMatch != null) {
    return l10n.sshRemoteUnknownAction(unknownActionMatch.group(1)!);
  }

  final serverErrorMatch =
      RegExp(r'^服务端执行异常:\s*(.+)$', dotAll: true).firstMatch(trimmed);
  if (serverErrorMatch != null) {
    return l10n.sshRemoteServerError(serverErrorMatch.group(1)!);
  }

  return raw;
}

/// Translates the Chinese uptime format produced by `remote_agent_script.dart`
/// (`3 天 4 小时 10 分钟`, `4 小时 10 分钟`, `10 分钟`) when running in English.
String translateRemoteUptime(String raw) {
  final trimmed = raw.trim();
  if (trimmed.isEmpty || !AppLocaleController.instance.isEnglish) {
    return raw;
  }

  final l10n = appL10n;

  final daysMatch =
      RegExp(r'^(\d+)\s*天\s*(\d+)\s*小时\s*(\d+)\s*分钟$').firstMatch(trimmed);
  if (daysMatch != null) {
    return l10n.sshRemoteUptimeDays(
      daysMatch.group(1)!,
      daysMatch.group(2)!,
      daysMatch.group(3)!,
    );
  }

  final hoursMatch =
      RegExp(r'^(\d+)\s*小时\s*(\d+)\s*分钟$').firstMatch(trimmed);
  if (hoursMatch != null) {
    return l10n.sshRemoteUptimeHours(
      hoursMatch.group(1)!,
      hoursMatch.group(2)!,
    );
  }

  final minsMatch = RegExp(r'^(\d+)\s*分钟$').firstMatch(trimmed);
  if (minsMatch != null) {
    return l10n.sshRemoteUptimeMins(minsMatch.group(1)!);
  }

  return raw;
}
