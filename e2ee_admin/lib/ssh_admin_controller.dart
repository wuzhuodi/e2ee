import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:dartssh2/dartssh2.dart';
import 'package:flutter/foundation.dart';

import 'error_utils.dart';
import 'l10n/app_locale.dart';
import 'l10n/remote_messages.dart';
import 'models.dart';
import 'profile_store.dart';
import 'remote_agent_script.dart';

typedef HostKeyVerifyCallback = Future<bool> Function(HostKeyPromptInfo info);

/// 管理 SSH 长连接、主机指纹校验（TOFU）、远程 Python 管理脚本调用、服务日志与 SFTP 在线备份下载。
class SshAdminController extends ChangeNotifier {
  SshAdminController({ProfileStore? profileStore})
      : _profileStore = profileStore ?? ProfileStore();

  final ProfileStore _profileStore;

  List<ServerProfile> _profiles = const [];
  ServerProfile? _activeProfile;
  SSHClient? _ssh;
  DashboardSnapshot? _snapshot;
  String _serviceLogs = '';
  bool _connecting = false;
  bool _ready = false;
  int _busyCount = 0;
  int _logsSeq = 0;
  int _preferredLogLines = 120;
  bool _loadingLogs = false;
  String? _statusMessage;
  Timer? _autoRefreshTimer;
  bool _autoRefreshEnabled = true;
  bool _disposed = false;
  int _snapshotSeq = 0;
  Future<void> _mutationQueue = Future<void>.value();

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  List<ServerProfile> get profiles => List.unmodifiable(_profiles);
  ServerProfile? get activeProfile => _activeProfile;
  DashboardSnapshot? get snapshot => _snapshot;
  String get serviceLogs => _serviceLogs;
  bool get isConnected => _ssh != null && !(_ssh!.isClosed);
  /// 仅当首帧快照与配置持久化均成功后才切入控制台页，防止初始化失败提前销毁连接页报错提示。
  bool get isReady => isConnected && _ready;
  bool get isConnecting => _connecting;
  bool get isBusy => _busyCount > 0;
  bool get isLoadingLogs => _loadingLogs;
  String? get statusMessage => _statusMessage;
  bool get autoRefreshEnabled => _autoRefreshEnabled;

  Future<void> init() async {
    _profiles = await _profileStore.loadProfiles();
    notifyListeners();
  }

  Future<String?> loadLastProfileId() => _profileStore.loadLastProfileId();

  Future<String?> readRememberedSecret(String profileId) =>
      _profileStore.readRememberedSecret(profileId);

  Future<void> upsertProfile(ServerProfile profile, {String? secret}) async {
    final previousProfiles = _profiles;
    final previousActive = _activeProfile;
    final next = List<ServerProfile>.of(_profiles);
    final idx = next.indexWhere((p) => p.id == profile.id);
    if (idx >= 0) {
      next[idx] = profile;
    } else {
      next.insert(0, profile);
    }
    String? previousSecret;
    var secretMutated = false;
    try {
      try {
        previousSecret = await _profileStore.readRememberedSecret(profile.id);
      } catch (_) {}
      // 先执行易受系统钥匙串状态影响的安全存储操作，再写入 SharedPreferences；
      // 显式传入空字符串时同步清理钥匙串旧值（仅 secret == null 表示未修改）。
      if (profile.rememberSecret) {
        if (secret != null) {
          if (secret.isNotEmpty) {
            await _profileStore.writeRememberedSecret(profile.id, secret);
          } else {
            await _profileStore.deleteRememberedSecret(profile.id);
          }
          secretMutated = true;
        }
      } else {
        await _profileStore.deleteRememberedSecret(profile.id);
        secretMutated = true;
      }
      await _profileStore.saveProfiles(next);
      await _profileStore.saveLastProfileId(profile.id);
      _profiles = next;
      if (_activeProfile?.id == profile.id) {
        _activeProfile = profile;
      }
    } catch (_) {
      _profiles = previousProfiles;
      _activeProfile = previousActive;
      if (secretMutated) {
        try {
          if (previousSecret != null && previousSecret.isNotEmpty) {
            await _profileStore.writeRememberedSecret(profile.id, previousSecret);
          } else {
            await _profileStore.deleteRememberedSecret(profile.id);
          }
        } catch (_) {}
      }
      try {
        await _profileStore.saveProfiles(previousProfiles);
      } catch (_) {}
      rethrow;
    } finally {
      notifyListeners();
    }
  }

  Future<void> deleteProfile(String profileId) async {
    final previousProfiles = _profiles;
    final next = _profiles.where((p) => p.id != profileId).toList();
    String? previousSecret;
    var secretDeleted = false;
    try {
      try {
        previousSecret = await _profileStore.readRememberedSecret(profileId);
      } catch (_) {}
      // 先删除钥匙串密钥再移除列表记录，钥匙串异常时 SharedPreferences 亦保持原样
      await _profileStore.deleteRememberedSecret(profileId);
      secretDeleted = true;
      await _profileStore.saveProfiles(next);
      _profiles = next;
    } catch (_) {
      _profiles = previousProfiles;
      if (secretDeleted && previousSecret != null && previousSecret.isNotEmpty) {
        try {
          await _profileStore.writeRememberedSecret(profileId, previousSecret);
        } catch (_) {}
      }
      try {
        await _profileStore.saveProfiles(previousProfiles);
      } catch (_) {}
      rethrow;
    } finally {
      notifyListeners();
    }
  }

  void setAutoRefresh(bool enabled) {
    _autoRefreshEnabled = enabled;
    _configureAutoRefreshTimer();
    notifyListeners();
  }

  void _configureAutoRefreshTimer() {
    _autoRefreshTimer?.cancel();
    _autoRefreshTimer = null;
    if (_disposed || !_autoRefreshEnabled || !isConnected) return;
    _autoRefreshTimer = Timer.periodic(const Duration(seconds: 10), (_) {
      if (!_disposed && isConnected && !isBusy && !_connecting) {
        unawaited(refreshSnapshot(silent: true));
      }
    });
  }

  @visibleForTesting
  static String formatFingerprint(Uint8List bytes) {
    // dartssh2 onVerifyHostKey 回调提供 16 字节 MD5 指纹；
    // 明确标注算法前缀（MD5: / SHA256:），便于与 OpenSSH ssh-keygen 输出准确比对。
    if (bytes.length == 16) {
      final hex = bytes
          .map((b) => b.toRadixString(16).padLeft(2, '0'))
          .join(':');
      return 'MD5:$hex';
    }
    final digestBytes =
        bytes.length == 32 ? bytes : sha256.convert(bytes).bytes;
    final b64 = base64Encode(digestBytes).replaceAll('=', '');
    return 'SHA256:$b64';
  }

  static String _normalizeSavedFingerprint(String fp) {
    final trimmed = fp.trim();
    // 兼容旧版未加前缀保存的 16 字节冒号十六进制 MD5 指纹
    if (RegExp(r'^[0-9a-fA-F]{2}(:[0-9a-fA-F]{2}){15}$').hasMatch(trimmed)) {
      return 'MD5:${trimmed.toLowerCase()}';
    }
    return trimmed;
  }

  /// 去除部署路径多余末尾斜杠（根目录 `/` 除外），便于校验与远端路径比对一致。
  @visibleForTesting
  static String normalizeAppDir(String value) {
    var trimmed = value.trim();
    while (trimmed.length > 1 && trimmed.endsWith('/')) {
      trimmed = trimmed.substring(0, trimmed.length - 1);
    }
    return trimmed;
  }

  @visibleForTesting
  static void validateSafeAppDir(String value) {
    if (!value.startsWith('/') || value.length < 2 || value.endsWith('/')) {
      throw AdminOperationException(appL10n.sshInvalidAppDir);
    }
    final segments = value.substring(1).split('/');
    final segRe = RegExp(r'^[A-Za-z0-9_.-]+$');
    for (final seg in segments) {
      if (seg.isEmpty || seg == '.' || seg == '..' || !segRe.hasMatch(seg)) {
        throw AdminOperationException(appL10n.sshInvalidAppDir);
      }
    }
  }

  @visibleForTesting
  static void validateSafeServiceName(String value) {
    if (value.isEmpty ||
        value.contains('..') ||
        !RegExp(r'^[A-Za-z0-9][A-Za-z0-9_.@-]{0,63}$').hasMatch(value)) {
      throw AdminOperationException(appL10n.sshInvalidServiceName);
    }
  }

  @visibleForTesting
  static bool isHostKeyMatched({
    required String? savedEntry,
    required String keyType,
    required String fingerprint,
  }) {
    if (savedEntry == null || !savedEntry.contains('|')) return false;
    final idx = savedEntry.indexOf('|');
    final savedType = savedEntry.substring(0, idx);
    final savedFp = savedEntry.substring(idx + 1);
    return savedType == keyType &&
        _normalizeSavedFingerprint(savedFp) ==
            _normalizeSavedFingerprint(fingerprint);
  }

  /// 建立 SSH 连接并拉取首帧服务器全量状态快照。
  Future<void> connect({
    required ServerProfile profile,
    required String secret,
    required HostKeyVerifyCallback onVerifyHostKey,
  }) async {
    if (_connecting) return;
    final normalizedProfile = profile.copyWith(
      appDir: normalizeAppDir(profile.appDir),
    );
    validateSafeAppDir(normalizedProfile.appDir);
    validateSafeServiceName(normalizedProfile.serviceName);

    await disconnect();
    _connecting = true;
    _statusMessage = null;
    notifyListeners();

    SSHSocket? socket;
    SSHClient? client;
    try {
      List<SSHKeyPair>? identities;
      if (normalizedProfile.authMode == SshAuthMode.privateKey) {
        if (normalizedProfile.privateKeyPath.isEmpty) {
          throw AdminOperationException(appL10n.sshSelectPrivateKey);
        }
        final keyFile = File(normalizedProfile.privateKeyPath);
        if (!await keyFile.exists()) {
          throw AdminOperationException(appL10n.sshPrivateKeyNotFound);
        }
        final pem = await keyFile.readAsString();
        identities = SSHKeyPair.fromPem(
          pem,
          secret.isEmpty ? null : secret,
        );
      } else if (secret.isEmpty) {
        throw AdminOperationException(appL10n.sshEnterPassword);
      }

      final knownHosts = await _profileStore.loadKnownHosts();
      if (_disposed) return;
      final savedEntry = knownHosts[normalizedProfile.hostPortKey];
      String? savedKeyType;
      String? savedFingerprint;
      if (savedEntry != null) {
        final sep = savedEntry.indexOf('|');
        if (sep <= 0 || sep >= savedEntry.length - 1) {
          throw AdminOperationException(appL10n.sshKnownHostEntryCorrupted);
        }
        savedKeyType = savedEntry.substring(0, sep);
        savedFingerprint = savedEntry.substring(sep + 1);
      }

      socket = await SSHSocket.connect(
        normalizedProfile.host,
        normalizedProfile.port,
        timeout: const Duration(seconds: 12),
      );
      if (_disposed) {
        socket.destroy();
        return;
      }

      String? acceptedType;
      String? acceptedFp;

      client = SSHClient(
        socket,
        username: normalizedProfile.username,
        identities: identities,
        onPasswordRequest:
            normalizedProfile.authMode == SshAuthMode.password
                ? () => secret
                : null,
        onVerifyHostKey: (type, fingerprintBytes) async {
          final fp = formatFingerprint(fingerprintBytes);
          if (isHostKeyMatched(
            savedEntry: savedEntry,
            keyType: type,
            fingerprint: fp,
          )) {
            return true;
          }
          final approved = await onVerifyHostKey(
            HostKeyPromptInfo(
              host: normalizedProfile.host,
              port: normalizedProfile.port,
              keyType: type,
              fingerprint: fp,
              previousKeyType: savedKeyType,
              previousFingerprint: savedFingerprint,
            ),
          );
          if (approved) {
            acceptedType = type;
            acceptedFp = fp;
          }
          return approved;
        },
      );

      await client.authenticated.timeout(const Duration(seconds: 20));
      if (_disposed) {
        client.close();
        socket.destroy();
        return;
      }
      if (acceptedType != null && acceptedFp != null) {
        await _profileStore.trustHostKey(
          hostPortKey: normalizedProfile.hostPortKey,
          keyType: acceptedType!,
          fingerprint: acceptedFp!,
        );
        if (_disposed) {
          client.close();
          socket.destroy();
          return;
        }
      }

      _ssh = client;
      _activeProfile = normalizedProfile;
      _ready = false;

      // 监听底层连接意外断开（带 _disposed 守卫）
      unawaited(
        client.done.then((_) {
          if (!_disposed && identical(_ssh, client)) {
            _ssh = null;
            _ready = false;
            _snapshotSeq++;
            _logsSeq++;
            _autoRefreshTimer?.cancel();
            _statusMessage = appL10n.sshDisconnected;
            notifyListeners();
          }
        }).catchError((_) {}),
      );

      // 先校验远端代理与部署路径完全可用，成功后再持久化配置并预拉取日志，最后切入控制台页
      await refreshSnapshot();
      if (_disposed || !identical(_ssh, client)) {
        client.close();
        socket.destroy();
        return;
      }
      await upsertProfile(normalizedProfile, secret: secret);
      if (_disposed || !identical(_ssh, client)) {
        client.close();
        socket.destroy();
        return;
      }
      try {
        await fetchServiceLogs(lines: _preferredLogLines);
      } catch (logErr) {
        if (!_disposed && identical(_ssh, client)) {
          _serviceLogs = appL10n.sshInitialLogsFailed('$logErr');
        }
      }
      if (_disposed || !identical(_ssh, client)) {
        client.close();
        socket.destroy();
        return;
      }
      _ready = true;
      _configureAutoRefreshTimer();
      notifyListeners();
    } catch (e) {
      client?.close();
      socket?.destroy();
      _ssh = null;
      _ready = false;
      _activeProfile = null;
      _snapshot = null;
      _snapshotSeq++;
      rethrow;
    } finally {
      _connecting = false;
      notifyListeners();
    }
  }

  Future<void> disconnect() async {
    _autoRefreshTimer?.cancel();
    _snapshotSeq++;
    _logsSeq++;
    _ready = false;
    final current = _ssh;
    _ssh = null;
    _activeProfile = null;
    _snapshot = null;
    _serviceLogs = '';
    _statusMessage = null;
    if (current != null) {
      try {
        current.close();
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<({int? exitCode, String stdout, String stderr})> _execRaw(
    String command, {
    Uint8List? stdinBytes,
    Duration timeout = const Duration(seconds: 25),
  }) async {
    final client = _ssh;
    if (client == null || client.isClosed) {
      throw AdminOperationException(appL10n.sshNotConnected);
    }
    final session = await client.execute(command).timeout(timeout);
    final stdoutFuture = utf8.decoder.bind(session.stdout).join();
    final stderrFuture = utf8.decoder.bind(session.stderr).join();
    try {
      if (stdinBytes != null) {
        session.stdin.add(stdinBytes);
      }
      await session.stdin.close();
      await session.done.timeout(timeout);
      final out = await stdoutFuture;
      final err = await stderrFuture;
      return (exitCode: session.exitCode, stdout: out, stderr: err);
    } catch (_) {
      stdoutFuture.ignore();
      stderrFuture.ignore();
      try {
        session.close();
      } catch (_) {}
      rethrow;
    }
  }

  /// 调用远程 Python 管理脚本并返回解析后的 `data` 字段。
  ///
  /// 注意：当 `asServiceOwner == true`（默认）且以 `root` 登录时，自动切换为 `/opt/chat/data`
  /// 的属主（如 `chat`）执行 SQLite 读写，确保 WAL/SHM 文件权限绝不被 `root` 污染；
  /// 当执行在线备份到 `/tmp` 并需由当前 SSH 用户通过 SFTP 下载时，传 `asServiceOwner: false`（仅只读打开源库）。
  Future<Map<String, dynamic>> _invokeAgent(
    String action, {
    Map<String, dynamic> extra = const {},
    bool asServiceOwner = true,
  }) async {
    final profile = _activeProfile;
    if (profile == null) {
      throw AdminOperationException(appL10n.sshNoProfileSelected);
    }
    final appDir = profile.appDir;
    validateSafeAppDir(appDir);
    validateSafeServiceName(profile.serviceName);
    final reqPayload = <String, dynamic>{
      'action': action,
      'app_dir': appDir,
      'service_name': profile.serviceName,
      ...extra,
    };
    final b64Req = base64Encode(utf8.encode(jsonEncode(reqPayload)));
    // 将请求负载嵌入 SSH stdin 管道而非命令行参数，杜绝密码等敏感参数暴露在 ps/proc 进程列表中
    final scriptWithPayload =
        kRemotePythonAgent.replaceFirst('__E2EE_REQ_B64__', b64Req);

    final shellCmd = asServiceOwner
        ? "APP_DIR='$appDir'; PY=\"\$APP_DIR/venv/bin/python\"; "
            "if [ ! -x \"\$PY\" ]; then echo '{\"ok\":false,\"error\":\"__E2EE_VENV_NOT_FOUND__\"}'; exit 0; fi; "
            "OWNER=''; "
            "if [ \"\$(id -u)\" = '0' ]; then "
            "  if [ -d \"\$APP_DIR/data\" ]; then OWNER=\"\$(stat -c '%U' \"\$APP_DIR/data\" 2>/dev/null || true)\"; fi; "
            "  if [ \"\$OWNER\" = 'UNKNOWN' ]; then OWNER=''; fi; "
            "  if [ -z \"\$OWNER\" ] && id -u chat >/dev/null 2>&1; then OWNER='chat'; fi; "
            "fi; "
            "if [ -n \"\$OWNER\" ] && [ \"\$OWNER\" != 'root' ]; then "
            "  if command -v runuser >/dev/null 2>&1; then exec runuser -u \"\$OWNER\" -- \"\$PY\" -; "
            "  else exec su -s /bin/sh \"\$OWNER\" -c '\"\$0\" -' -- \"\$PY\"; fi; "
            "else exec \"\$PY\" -; fi"
        : "APP_DIR='$appDir'; PY=\"\$APP_DIR/venv/bin/python\"; "
            "if [ ! -x \"\$PY\" ]; then echo '{\"ok\":false,\"error\":\"__E2EE_VENV_NOT_FOUND__\"}'; exit 0; fi; "
            "exec \"\$PY\" -";

    final res = await _execRaw(
      shellCmd,
      stdinBytes: Uint8List.fromList(utf8.encode(scriptWithPayload)),
    );

    final trimmed = res.stdout.trim();
    if (trimmed.isEmpty) {
      final errDetail = res.stderr.trim();
      throw AdminOperationException(
        errDetail.isNotEmpty
            ? appL10n.sshRemoteExecFailed(errDetail)
            : appL10n.sshRemoteNoOutput('${res.exitCode}'),
      );
    }

    Map<String, dynamic> parsed;
    try {
      parsed = jsonDecode(trimmed) as Map<String, dynamic>;
    } catch (_) {
      throw AdminOperationException(appL10n.sshRemoteInvalidResponse);
    }
    if (parsed['ok'] != true) {
      final rawErr = parsed['error']?.toString();
      throw AdminOperationException(
        rawErr != null && rawErr.isNotEmpty
            ? translateRemoteMessage(rawErr)
            : appL10n.sshServerRejectedRequest,
      );
    }
    return (parsed['data'] as Map<String, dynamic>?) ?? const {};
  }

  Future<void> refreshSnapshot({bool silent = false}) async {
    final client = _ssh;
    if (!isConnected || _disposed || client == null) return;
    final reqSeq = ++_snapshotSeq;
    if (!silent) {
      _busyCount++;
      notifyListeners();
    }
    try {
      final data = await _invokeAgent('snapshot');
      if (_disposed ||
          !isConnected ||
          !identical(_ssh, client) ||
          reqSeq != _snapshotSeq) {
        return;
      }
      _snapshot = DashboardSnapshot.fromJson(data);
    } catch (e) {
      if (!silent) rethrow;
      debugPrint('后台自动刷新失败: $e');
    } finally {
      if (!silent && _busyCount > 0) {
        _busyCount--;
      }
      notifyListeners();
    }
  }

  /// 串行化全部远程写操作并校验连接一致性与快照序号，防止并发覆写与断连后幽灵状态复活。
  Future<T> _runMutation<T>(
    Future<T> Function(SSHClient client, int seq) fn,
  ) {
    final prev = _mutationQueue;
    final done = Completer<void>();
    _mutationQueue = prev.then((_) => done.future);
    return prev.then((_) async {
      try {
        final client = _ssh;
        if (_disposed || client == null || client.isClosed) {
          throw AdminOperationException(appL10n.sshNotConnected);
        }
        final seq = ++_snapshotSeq;
        _busyCount++;
        notifyListeners();
        try {
          return await fn(client, seq);
        } finally {
          if (_busyCount > 0) {
            _busyCount--;
          }
          notifyListeners();
        }
      } finally {
        if (!done.isCompleted) {
          done.complete();
        }
      }
    });
  }

  void _applySnapshotIfCurrent(
    Map<String, dynamic> data, {
    required SSHClient client,
    required int seq,
  }) {
    if (_disposed ||
        !isConnected ||
        !identical(_ssh, client) ||
        seq != _snapshotSeq) {
      return;
    }
    _snapshot = DashboardSnapshot.fromJson(data);
  }

  Future<void> createUser(String username, String password) async {
    await _runMutation((client, seq) async {
      final data = await _invokeAgent(
        'create_user',
        extra: {'username': username.trim(), 'password': password},
      );
      _applySnapshotIfCurrent(data, client: client, seq: seq);
    });
  }

  Future<void> resetUserPassword(
    String username,
    String newPassword, {
    bool revokeSessions = true,
  }) async {
    await _runMutation((client, seq) async {
      final data = await _invokeAgent(
        'reset_password',
        extra: {
          'username': username,
          'password': newPassword,
          'revoke_sessions': revokeSessions,
        },
      );
      _applySnapshotIfCurrent(data, client: client, seq: seq);
    });
  }

  Future<void> kickUser(String username, {bool revokeTokens = true}) async {
    await _runMutation((client, seq) async {
      final data = await _invokeAgent(
        'kick_user',
        extra: {'username': username, 'revoke_tokens': revokeTokens},
      );
      _applySnapshotIfCurrent(data, client: client, seq: seq);
    });
  }

  Future<void> deleteUser(String username) async {
    await _runMutation((client, seq) async {
      final data = await _invokeAgent(
        'delete_user',
        extra: {'username': username},
      );
      _applySnapshotIfCurrent(data, client: client, seq: seq);
    });
  }

  Future<void> updateServerFeatures({
    bool? showUsers,
    bool? showOnline,
    bool? forceScreenSecurity,
    bool? forcePreventScreenshot,
    bool? forcePreventScreenRecording,
  }) async {
    await _runMutation((client, seq) async {
      final data = await _invokeAgent(
        'set_features',
        extra: {
          'show_users': ?showUsers,
          'show_online': ?showOnline,
          'force_screen_security': ?forceScreenSecurity,
          'force_prevent_screenshot': ?forcePreventScreenshot,
          'force_prevent_screen_recording': ?forcePreventScreenRecording,
        },
      );
      _applySnapshotIfCurrent(data, client: client, seq: seq);
    });
  }

  Future<void> updateUserScreenSecurity(
    String username, {
    bool? forcePreventScreenshot,
    bool? forcePreventScreenRecording,
  }) async {
    await _runMutation((client, seq) async {
      final data = await _invokeAgent(
        'set_user_security',
        extra: {
          'username': username,
          'force_prevent_screenshot': ?forcePreventScreenshot,
          'force_prevent_screen_recording': ?forcePreventScreenRecording,
        },
      );
      _applySnapshotIfCurrent(data, client: client, seq: seq);
    });
  }

  Future<void> dissolveGroup(String groupId) async {
    await _runMutation((client, seq) async {
      final data = await _invokeAgent(
        'dissolve_group',
        extra: {'group_id': groupId},
      );
      _applySnapshotIfCurrent(data, client: client, seq: seq);
    });
  }

  Future<Map<String, dynamic>> cleanupStorage({
    bool clearAllPending = false,
    bool clearAllAttachments = false,
  }) async {
    return _runMutation((client, seq) async {
      final data = await _invokeAgent(
        'cleanup_storage',
        extra: {
          'clear_all_pending': clearAllPending,
          'clear_all_attachments': clearAllAttachments,
        },
      );
      _applySnapshotIfCurrent(data, client: client, seq: seq);
      return (data['cleanup_summary'] as Map<String, dynamic>?) ?? const {};
    });
  }

  /// 控制 systemd 服务（restart / start / stop）。
  Future<void> controlService(String action, {String? unitOverride}) async {
    final profile = _activeProfile;
    if (profile == null) return;
    if (!const {'restart', 'start', 'stop'}.contains(action)) {
      throw AdminOperationException(appL10n.sshUnsupportedServiceAction);
    }
    final unit = unitOverride ?? profile.serviceName;
    validateSafeServiceName(unit);

    await _runMutation((client, seq) async {
      final cmd =
          'if [ "\$(id -u)" = "0" ]; then systemctl $action -- $unit; '
          'else sudo -n systemctl $action -- $unit; fi';
      final res = await _execRaw(cmd, timeout: const Duration(seconds: 30));
      if ((res.exitCode ?? 0) != 0) {
        final detail = res.stderr.trim();
        if (detail.contains('a password is required')) {
          throw AdminOperationException(appL10n.sshSudoPasswordRequired);
        }
        throw AdminOperationException(
          detail.isNotEmpty
              ? appL10n.sshServiceOpFailedDetail(detail)
              : appL10n.sshServiceOpFailed,
        );
      }
      await Future<void>.delayed(const Duration(milliseconds: 800));
      if (_disposed || !identical(_ssh, client) || seq != _snapshotSeq) return;
      final data = await _invokeAgent('snapshot');
      _applySnapshotIfCurrent(data, client: client, seq: seq);
      if (!_disposed && identical(_ssh, client) && seq == _snapshotSeq) {
        await fetchServiceLogs(lines: _preferredLogLines);
      }
    });
  }

  /// 拉取 systemd 服务最近运行日志（带序号与连接一致性守卫，防并发乱序与断连回写）。
  Future<void> fetchServiceLogs({int? lines}) async {
    final profile = _activeProfile;
    final client = _ssh;
    if (profile == null || !isConnected || client == null || _disposed) return;
    final unit = profile.serviceName;
    validateSafeServiceName(unit);
    final count = (lines ?? _preferredLogLines).clamp(20, 1000);
    _preferredLogLines = count;
    final reqSeq = ++_logsSeq;
    _loadingLogs = true;
    notifyListeners();
    try {
      final cmd =
          'if [ "\$(id -u)" = "0" ]; then journalctl -u $unit -n $count --no-pager -o short-iso; '
          'else sudo -n journalctl -u $unit -n $count --no-pager -o short-iso 2>/dev/null || '
          'journalctl -u $unit -n $count --no-pager -o short-iso; fi';
      final res = await _execRaw(cmd, timeout: const Duration(seconds: 20));
      if (_disposed ||
          !isConnected ||
          !identical(_ssh, client) ||
          reqSeq != _logsSeq) {
        return;
      }
      final out = res.stdout.trim();
      _serviceLogs = out.isNotEmpty
          ? out
          : (res.stderr.trim().isNotEmpty
              ? appL10n.sshReadLogsFailed(res.stderr.trim())
              : appL10n.sshNoLogsOutput);
    } finally {
      if (reqSeq == _logsSeq) {
        _loadingLogs = false;
        notifyListeners();
      }
    }
  }

  /// 在线安全备份 SQLite 数据库并通过 SFTP 流式下载到本地临时 `.part` 文件，成功后原子重命名，失败自动删除残缺文件。
  Future<int> downloadDatabaseBackup(String localSavePath) async {
    return _runMutation((client, seq) async {
      final profile = _activeProfile;
      if (profile == null) {
        throw AdminOperationException(appL10n.sshNoProfileSelected);
      }
      final normAppDir = normalizeAppDir(profile.appDir);
      validateSafeAppDir(normAppDir);
      Map<String, dynamic> prep;
      try {
        prep = await _invokeAgent(
          'prepare_backup',
          asServiceOwner: profile.username == 'root',
        );
      } on AdminOperationException catch (e) {
        if (profile.username != 'root' &&
            e.toString().toLowerCase().contains('permission')) {
          throw AdminOperationException(appL10n.sshBackupPermissionDenied);
        }
        rethrow;
      }
      final remotePath = prep['remote_path'] as String?;
      final expectedPattern = RegExp(
        '^${RegExp.escape(normAppDir)}/data/\\.backups/chat_backup_[a-f0-9]{32}\\.db\$',
      );
      if (remotePath == null || !expectedPattern.hasMatch(remotePath)) {
        // 严禁对未通过严格路径校验的远端路径调用 sftp.remove，防止异常响应或软链引发越权/误删
        throw AdminOperationException(appL10n.sshBackupInvalidPath);
      }
      final partFile = File('$localSavePath.part');
      var downloadedBytes = 0;
      var committedLocal = false;
      SftpClient? sftp;
      var removedViaSftp = false;
      try {
        sftp = await client.sftp();
        final remoteFile = await sftp.open(
          remotePath,
          mode: SftpFileOpenMode.read,
        );
        try {
          final sink = partFile.openWrite();
          try {
            await for (final chunk in remoteFile.read()) {
              sink.add(chunk);
              downloadedBytes += chunk.length;
            }
            await sink.flush();
          } finally {
            await sink.close();
          }
        } finally {
          await remoteFile.close();
        }
        try {
          // POSIX 支持原子覆盖重命名；仅在 Windows 目标已存在导致 rename 失败时回退删后重命名
          await partFile.rename(localSavePath);
        } on FileSystemException {
          final targetFile = File(localSavePath);
          if (await targetFile.exists()) {
            await targetFile.delete();
          }
          await partFile.rename(localSavePath);
        }
        committedLocal = true;
      } finally {
        if (!committedLocal) {
          try {
            if (await partFile.exists()) {
              await partFile.delete();
            }
          } catch (_) {}
        }
        if (sftp != null) {
          try {
            await sftp.remove(remotePath);
            removedViaSftp = true;
          } catch (_) {}
          try {
            sftp.close();
          } catch (_) {}
        }
        if (!removedViaSftp) {
          // 仅对已通过严格正则校验的 remotePath 走短 SSH 命令兜底删除，防止 SFTP 失败残留远端备份
          final escapedPath = remotePath.replaceAll("'", "'\\''");
          try {
            await _execRaw(
              "rm -f -- '$escapedPath'",
              timeout: const Duration(seconds: 8),
            );
          } catch (_) {}
        }
      }
      return downloadedBytes;
    });
  }

  @override
  void dispose() {
    _disposed = true;
    _autoRefreshTimer?.cancel();
    _ssh?.close();
    super.dispose();
  }
}
