import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/dart.dart' as crypto_dart;
import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:libsignal/libsignal.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api.dart';
import 'account_storage.dart';
import 'app_info.dart';
import 'attachment_crypto.dart';
import 'client/lru_attachment_cache.dart';
import 'crypto.dart';
import 'db.dart';
import 'l10n/app_locale.dart';
import 'l10n/server_messages.dart';
import 'message_payload.dart';
import 'notifications.dart';
import 'screen_security.dart';
import 'stores.dart';
import 'temp_cleanup.dart';
import 'vault.dart';

class _PendingGroupDelivery {
  _PendingGroupDelivery({
    this.attId,
    this.key,
    this.nonce,
    this.size,
    this.encVersion,
  });

  final String? attId;
  final String? key;
  final String? nonce;
  final int? size;
  final int? encVersion;
  final Set<String> delivered = <String>{};
}

/// 已持久化的服务端登录凭据（不含本地解密密钥，冷启动先据此进入解锁页）。
class SavedSessionInfo {
  const SavedSessionInfo({
    required this.base,
    required this.username,
    required this.token,
    this.autoLogin = true,
  });

  final String base;
  final String username;
  final String token;
  final bool autoLogin;
}

/// 一条聊天消息（支持纯文本、图片、视频、文件，以及群聊发送者信息）。
class Message {
  Message({
    this.dbId,
    required this.peer,
    required this.text,
    required this.outgoing,
    required this.time,
    this.kind = MessageKind.text,
    this.sender,
    this.imageBytes,
    this.imageMime,
    this.imageName,
    this.attachmentId,
    this.attachmentKey,
    this.attachmentNonce,
    this.fileSize,
  });

  factory Message.fromPayload({
    int? dbId,
    required String peer,
    required MessagePayload payload,
    required bool outgoing,
    required DateTime time,
    String? senderOverride,
  }) {
    return Message(
      dbId: dbId,
      peer: peer,
      text: payload.text,
      outgoing: outgoing,
      time: time,
      kind: payload.kind,
      sender: senderOverride ?? payload.sender,
      imageBytes: payload.imageBytes,
      imageMime: payload.imageMime,
      imageName: payload.imageName,
      attachmentId: payload.attachmentId,
      attachmentKey: payload.attachmentKey,
      attachmentNonce: payload.attachmentNonce,
      fileSize: payload.fileSize,
    );
  }

  final int? dbId;
  final String peer;
  final String text;
  final bool outgoing;
  final DateTime time;
  final MessageKind kind;
  final String? sender;
  final Uint8List? imageBytes;
  final String? imageMime;
  final String? imageName;
  final String? attachmentId;
  final String? attachmentKey;
  final String? attachmentNonce;
  final int? fileSize;

  bool get isImage => kind == MessageKind.image && imageBytes != null;
  bool get isVideo => kind == MessageKind.video && attachmentId != null;
  bool get isFile => kind == MessageKind.file && attachmentId != null;
  bool get isAttachment => isVideo || isFile;

  String get previewText {
    if (isImage) return appL10n.mediaPreviewImage;
    if (isVideo) return appL10n.mediaPreviewVideo(imageName ?? '');
    if (isFile) return appL10n.mediaPreviewFile(imageName ?? '');
    return text;
  }
}

class _ConversationPreview {
  const _ConversationPreview({
    required this.kind,
    required this.text,
    this.mediaName,
    this.sender,
    required this.outgoing,
    required this.isGroup,
  });

  final MessageKind kind;
  final String text;
  final String? mediaName;
  final String? sender;
  final bool outgoing;
  final bool isGroup;

  String render() {
    final base = switch (kind) {
      MessageKind.image => appL10n.mediaPreviewImage,
      MessageKind.video => appL10n.mediaPreviewVideo(mediaName ?? ''),
      MessageKind.file => appL10n.mediaPreviewFile(mediaName ?? ''),
      MessageKind.text => text,
    };
    if (isGroup && !outgoing && sender != null) {
      return '$sender: $base';
    }
    return base;
  }
}

/// 核心业务：登录、密钥、WebSocket、收发消息、会话管理。
///
/// 聊天记录持久化到本地加密库（SQLCipher），密钥存 flutter_secure_storage。
class ChatClient extends ChangeNotifier {
  ChatClient(this.base, this.username)
      : storageId = accountStorageId(base, username);

  final String base;
  final String username;

  /// 本地存储命名空间（按「服务器 + 用户名」隔离）：保险库、Signal 密钥与聊天数据库均以此区分。
  final String storageId;

  static const _storage = FlutterSecureStorage();
  static const _tokenKey = 'session_token';
  static const _userKey = 'session_user';
  static const _baseKey = 'server_base';
  static const _autoLoginKey = 'pref_auto_login';
  static const _lastServerKey = 'last_server_base';
  static const _lastUserKey = 'last_username';

  static const Duration _heartbeatInterval = Duration(seconds: 25);
  static const Duration _heartbeatTimeout = Duration(seconds: 60);
  static const Duration _resumeProbeTimeout = Duration(seconds: 3);
  static const Duration _sendAckTimeout = Duration(seconds: 10);
  static const Duration _keyCheckTtl = Duration(seconds: 60);
  static const int _pageSize = 50;
  static const int maxLockedPendingMessages = 200;

  Api? _api;
  CryptoSession? _crypto;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _wsSub;
  ChatDatabase? _db;
  VaultSession? _vaultSession;
  VaultPrefs _prefs = const VaultPrefs();
  bool _autoLogin = true;

  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  Timer? _resumeProbeTimer;
  Timer? _autoLockTimer;
  DateTime? _lastPongAt;
  DateTime? _pausedAt;
  Completer<void>? _authOkCompleter;
  Future<void>? _ensuringConnection;
  int _sessionGeneration = 0;
  int _wsGeneration = 0;
  bool _unlockInProgress = false;
  Future<void>? _databaseClosing;

  void _checkSession(int generation) {
    if (_disposed || _isLocked || generation != _sessionGeneration) {
      throw StateError(appL10n.errSessionLockedOrSwitched);
    }
  }
  int _directoryRefreshSeq = 0;
  final Map<String, Future<void>> _inboundQueues = {};
  /// 群发消息/附件部分成员重发复用缓存（防止身份变更或弱网重试向已送达成员重复发送或重复加密上传 50MB 附件）。
  final LinkedHashMap<String, _PendingGroupDelivery> _pendingGroupDeliveries =
      LinkedHashMap<String, _PendingGroupDelivery>();
  static const int _maxPendingGroupDeliveries = 32;
  Future<void>? _keySyncInFlight;
  bool _keySyncPendingFull = false;
  bool _keySyncPendingReplenish = false;
  int _reconnectAttempt = 0;
  bool _disposed = false;
  bool _isLocked = false;
  bool _reconnecting = false;
  bool _kickedByOtherDevice = false;
  bool _authExpired = false;
  bool _upgradeRequired = false;
  bool _keysUploaded = false;

  final Map<String, List<Message>> _conversations = {};
  final Map<String, _ConversationPreview> _lastPreviews = {};
  final Map<String, DateTime> _lastTimes = {};
  final Map<String, int> _unreadCounts = {};
  final Set<String> _loadedPeers = {};
  final Map<String, bool> _hasMoreHistory = {};
  final List<String> _contacts = [];
  final Map<String, GroupInfo> _groups = {};
  final Set<String> _leftGroupIds = {};
  ServerFeatures _serverFeatures = const ServerFeatures();
  bool _serverConfigLoaded = false;
  final List<ServerUser> _serverUsers = [];
  final Map<String, bool> _peerOnline = {};
  final LruAttachmentCache _attachmentCache = LruAttachmentCache();
  final Map<String, DateTime> _lastKeyChecked = {};
  final Map<String, Completer<void>> _pendingSends = {};
  /// 锁屏期间通过 WebSocket 收到的未解密密文包（不解密、不 ACK，仅弹隐私通知；解锁后立即补解密并 ACK）。
  final Map<String, Map<String, dynamic>> _lockedPendingMessages = {};
  bool _lockedPendingOverflow = false;
  /// 近期已成功解密并落盘的 msg_id 集合，防止重连/重投导致的重复消息。
  final LinkedHashSet<String> _recentReceivedMsgIds = LinkedHashSet<String>();
  static const int _maxRecentMsgIds = 500;
  String? _error;
  bool _connected = false;

  /// 待核对身份钥变化的联系人 -> 新安全码（60 位数字）。
  final Map<String, String> _pendingIdentityChange = {};
  /// 待核对身份钥变化的联系人 -> 对应的公钥包（确保核对与信任的是同一份公钥）。
  final Map<String, Map<String, dynamic>> _pendingIdentityBundles = {};

  static bool isGroupConversation(String convId) => convId.startsWith('group:');
  static String groupIdOf(String convId) => convId.substring('group:'.length);

  /// 有身份钥变化待核对的联系人列表。
  List<String> get pendingIdentityChanges =>
      List.unmodifiable(_pendingIdentityChange.keys);

  bool get connected => _connected;
  bool get reconnecting => _reconnecting;
  bool get kickedByOtherDevice => _kickedByOtherDevice;
  bool get authExpired => _authExpired;
  bool get upgradeRequired => _upgradeRequired;
  bool get isLocked => _isLocked;
  VaultPrefs get prefs => _prefs;
  String? get error => _error;
  ServerFeatures get serverFeatures => _serverFeatures;
  bool get serverConfigLoaded => _serverConfigLoaded;
  bool get canShowServerUsers => _serverFeatures.showUsers;
  bool get canShowOnlineStatus => _serverFeatures.showOnline;
  bool get isServerForcePreventScreenshot =>
      _serverFeatures.forcePreventScreenshot;
  bool get isServerForcePreventScreenRecording =>
      _serverFeatures.forcePreventScreenRecording;
  bool get isServerForceScreenSecurity => _serverFeatures.forceScreenSecurity;
  List<ServerUser> get serverUsers => List.unmodifiable(_serverUsers);
  List<String> get contacts => List.unmodifiable(_contacts);

  /// 返回指定用户的实时在线状态；当未连接服务器、管理员关闭「显示在线状态」或未知时返回 null。
  bool? isPeerOnline(String peer) {
    if (!_connected ||
        !_serverFeatures.showOnline ||
        isGroupConversation(peer)) {
      return null;
    }
    if (peer == username) return true;
    return _peerOnline[peer];
  }
  List<Message> messagesOf(String peer) => _conversations[peer] ?? const [];
  bool hasMoreHistory(String peer) => _hasMoreHistory[peer] ?? false;

  GroupInfo? groupOf(String convId) {
    if (!isGroupConversation(convId)) return null;
    return _groups[groupIdOf(convId)];
  }

  String conversationTitle(String convId) {
    if (isGroupConversation(convId)) {
      return _groups[groupIdOf(convId)]?.name ?? appL10n.chatDefaultGroupTitle;
    }
    return convId;
  }

  String lastPreviewOf(String peer) {
    final msgs = _conversations[peer];
    if (msgs != null && msgs.isNotEmpty) {
      final last = msgs.last;
      if (isGroupConversation(peer) && !last.outgoing && last.sender != null) {
        return '${last.sender}: ${last.previewText}';
      }
      return last.previewText;
    }
    return _lastPreviews[peer]?.render() ?? '';
  }

  DateTime? lastTimeOf(String peer) {
    final msgs = _conversations[peer];
    if (msgs != null && msgs.isNotEmpty) {
      return msgs.last.time;
    }
    return _lastTimes[peer];
  }

  int unreadCountOf(String peer) => _unreadCounts[peer] ?? 0;

  void markConversationRead(String peer) {
    if (_unreadCounts.remove(peer) != null) {
      notifyListeners();
    }
  }

  @visibleForTesting
  int get lockedPendingCount => _lockedPendingMessages.length;

  @visibleForTesting
  int get cachedPreviewCount => _lastPreviews.length;

  /// 读取「自动登录」勾选偏好（默认 true）。
  static Future<bool> readAutoLoginPref() async {
    final v = await _storage.read(key: _autoLoginKey);
    if (v == null) return true;
    return v == 'true';
  }

  static Future<void> saveAutoLoginPref(bool value) async {
    await _storage.write(key: _autoLoginKey, value: value ? 'true' : 'false');
  }

  /// 读取上次登录填写的非敏感回填信息（服务器地址与用户名，不含令牌）。
  static Future<({String? base, String? username})> readLastLoginHints() async {
    final base = await _storage.read(key: _lastServerKey) ??
        await _storage.read(key: _baseKey);
    final user = await _storage.read(key: _lastUserKey) ??
        await _storage.read(key: _userKey);
    return (base: base, username: user);
  }

  /// 读取本地保存的服务端会话（不打开加密库，冷启动先引导解锁）。
  static Future<SavedSessionInfo?> readSavedSession() async {
    final token = await _storage.read(key: _tokenKey);
    final username = await _storage.read(key: _userKey);
    final base = await _storage.read(key: _baseKey);
    if (token == null || username == null || base == null) return null;
    return SavedSessionInfo(
      base: base,
      username: username,
      token: token,
      autoLogin: true,
    );
  }

  /// 仅向服务端认证；当 [autoLogin] == true 时将 token 写入持久化存储，
  /// 当 [autoLogin] == false 时绝不落盘 token（仅存内存），确保清后台/强杀进程后立即退出登录。
  static Future<SavedSessionInfo> authenticateAndSave(
    String base,
    String username,
    String password, {
    bool autoLogin = true,
  }) async {
    final api = await Api.login(base, username, password);
    final normalizedBase = api.base;
    await saveAutoLoginPref(autoLogin);
    await _storage.write(key: _lastServerKey, value: normalizedBase);
    await _storage.write(key: _lastUserKey, value: username);
    if (autoLogin) {
      await _storage.write(key: _tokenKey, value: api.token);
      await _storage.write(key: _userKey, value: username);
      await _storage.write(key: _baseKey, value: normalizedBase);
    } else {
      await clearSavedSession();
    }
    return SavedSessionInfo(
      base: normalizedBase,
      username: username,
      token: api.token,
      autoLogin: autoLogin,
    );
  }

  /// 以锁定态创建客户端（冷启动用）：不触碰本地密钥与数据库，仅保持 WebSocket 监听以在锁屏期间弹出无内容泄露的新消息通知。
  static Future<ChatClient> createLocked({
    required String base,
    required String username,
    required String token,
    bool autoLogin = true,
  }) async {
    final client = ChatClient(base, username);
    client._api = Api(base, token);
    client._autoLogin = autoLogin;
    client._isLocked = true;
    await AccountStorageMigrator.adoptLegacyIfNeeded(
      username: username,
      storageId: client.storageId,
    );
    client._prefs = await VaultManager.instance.loadPrefs(client.storageId);
    NotificationService.instance.enabled = client._prefs.notificationsEnabled;
    await ScreenSecurity.clearServerPolicyIfDifferentServer(client.base);
    unawaited(NotificationService.instance.init());
    unawaited(client._connectWs());
    return client;
  }

  /// 使用已解锁的 [VaultSession] 初始化并打开完整客户端。
  static Future<ChatClient> openUnlocked({
    required String base,
    required String username,
    required String token,
    required VaultSession vaultSession,
    bool allowOffline = true,
    bool autoLogin = true,
  }) async {
    final client = ChatClient(base, username);
    client._autoLogin = autoLogin;
    try {
      await client._setupUnlocked(
        Api(base, token),
        vaultSession,
        allowOffline: allowOffline,
      );
      return client;
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        await clearSavedSession();
      }
      await client.lock(disconnectWs: true);
      client.dispose();
      rethrow;
    } catch (_) {
      await client.lock(disconnectWs: true);
      client.dispose();
      rethrow;
    }
  }

  Future<void> _setupUnlocked(
    Api api,
    VaultSession vaultSession, {
    required bool allowOffline,
  }) async {
    final generation = ++_sessionGeneration;
    _api = api;
    _vaultSession = vaultSession;

    _isLocked = false;
    _pausedAt = null;
    SignalStoreKeyRing.setKey(vaultSession.signalSubkey);
    await adoptLegacySignalKeys(legacyUser: username, storageId: storageId);
    _checkSession(generation);
    await migrateUserSignalKeys(storageId);
    _checkSession(generation);

    final prefs = await VaultManager.instance.loadPrefs(storageId);
    _checkSession(generation);
    _prefs = prefs;
    NotificationService.instance.enabled = _prefs.notificationsEnabled;
    await ScreenSecurity.clearServerPolicyIfDifferentServer(base);
    _checkSession(generation);
    ScreenSecurity.setWatermarkSession(
      username: username,
      serverBase: base,
      unlocked: true,
    );
    unawaited(NotificationService.instance.init());

    final crypto = await CryptoSession.create(username, storageId: storageId);
    _checkSession(generation);
    _crypto = crypto;
    final db = await ChatDatabase.open(
      storageId,
      dbSubkey: vaultSession.dbSubkey,
      dbSubkeyHex: vaultSession.dbSubkeyHex,
    );
    if (_disposed || _isLocked || generation != _sessionGeneration) {
      await db.lock();
      throw StateError(appL10n.errUnlockCancelled);
    }
    _db = db;
    await _loadHistorySummary();
    _checkSession(generation);
    await _drainLockedPendingMessages();
    _checkSession(generation);
    if (allowOffline) {
      // 本地解锁完成后立即进入主页，公钥同步与群组拉取在后台异步执行，避免网络不通时卡在解锁页
      unawaited(_syncInitialOnline());
      if (!_connected || _channel == null) {
        unawaited(_connectWs());
      }
    } else {
      await _syncKeys();
      _checkSession(generation);
      unawaited(
        refreshGroups()
            .catchError((Object e) {
              debugPrint('初始化刷新群组失败: $e');
            })
            .whenComplete(() {
              unawaited(refreshServerDirectory().catchError((Object e) {
                debugPrint('初始化刷新服务器成员/在线状态失败: $e');
              }));
            }),
      );
      if (!_connected || _channel == null) {
        await _connectWs();
      }
    }
    _checkSession(generation);
    notifyListeners();
  }

  Future<void> _drainLockedPendingMessages() async {
    if (_isLocked) return;
    if (_lockedPendingMessages.isNotEmpty) {
      final entries = _lockedPendingMessages.entries.toList();
      final futures = <Future<void>>[];
      var interruptedByLock = false;
      for (final entry in entries) {
        if (_isLocked || _disposed) {
          interruptedByLock = true;
          break;
        }
        final msgKey = entry.key;
        final msg = entry.value;
        final from = msg['from'];
        final ct = msg['ciphertext'];
        if (from is! String || ct is! String || from.isEmpty || ct.isEmpty) {
          _lockedPendingMessages.remove(msgKey);
          continue;
        }
        final queueKey = (msg['group_id'] is String &&
                (msg['group_id'] as String).isNotEmpty)
            ? 'group:${msg['group_id']}'
            : from;
        futures.add(
          _enqueueInbound(queueKey, () async {
            if (_isLocked || _disposed) {
              interruptedByLock = true;
              return;
            }
            final handled = await _decryptAndStore(
              from,
              ct,
              msg,
              suppressNotification: true,
            );
            if (handled && !_isLocked && !_disposed) {
              _lockedPendingMessages.remove(msgKey);
            } else if (_isLocked || _disposed) {
              interruptedByLock = true;
            }
          }),
        );
      }
      if (futures.isNotEmpty) {
        await Future.wait(futures);
      }
      if (interruptedByLock || _isLocked) {
        _lockedPendingOverflow = true;
        return;
      }
    }
    if (_lockedPendingOverflow) {
      _lockedPendingOverflow = false;
      if (_connected && _channel != null) {
        try {
          _channel!.sink.add(jsonEncode({'type': 'sync_pending'}));
        } catch (_) {}
      }
    }
  }

  Future<void> _syncInitialOnline() async {
    try {
      await _syncKeys();
      await refreshGroups();
      await refreshServerDirectory();
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        _handleAuthExpired();
        return;
      }
      if (e.statusCode == 426) {
        _handleUpgradeRequired(e.serverDetail);
        return;
      }
      debugPrint('后台同步公钥/群组失败（重连后将自动重试）: $e');
    } catch (e) {
      debugPrint('离线启动（将后台重连）: $e');
    }
  }

  /// 更新本地安全锁与通知偏好。
  Future<void> updatePrefs(VaultPrefs next) async {
    _prefs = next;
    NotificationService.instance.enabled = next.notificationsEnabled;
    await VaultManager.instance.savePrefs(storageId, next);
    notifyListeners();
  }

  /// 锁定客户端：关闭数据库连接并擦除内存密钥；
  /// 默认保持 WebSocket 连接存活（仅持服务端 token、无任何本地解密密钥），以便锁屏期间仍可收到无内容泄露的新消息通知。
  /// 登出、清除数据或销毁客户端时传 [disconnectWs] = true 彻底断开连接。
  Future<void> lock({bool disconnectWs = false}) async {
    if (!_unlockInProgress && _isLocked && _vaultSession == null && _db == null && !disconnectWs) {
      return;
    }
    _sessionGeneration++;
    NotificationService.instance.activeConversationId = null;
    _isLocked = true;
    ScreenSecurity.setWatermarkSession(unlocked: false);
    _autoLockTimer?.cancel();
    _pendingGroupDeliveries.clear();
    _keySyncPendingFull = false;
    _keySyncPendingReplenish = false;

    if (disconnectWs) {
      _wsGeneration++;
      _heartbeatTimer?.cancel();
      _reconnectTimer?.cancel();
      _resumeProbeTimer?.cancel();
      _connected = false;
      _reconnecting = false;
      _upgradeRequired = false;
      _lockedPendingMessages.clear();
      _serverFeatures = const ServerFeatures();
      _serverConfigLoaded = false;

      final sub = _wsSub;
      _wsSub = null;
      if (sub != null) {
        unawaited(sub.cancel().catchError((_) {}));
      }
      final ch = _channel;
      _channel = null;
      if (ch != null) {
        unawaited(ch.sink.close().catchError((_) {}));
      }
    }

    for (final c in _pendingSends.values) {
      if (!c.isCompleted) {
        c.completeError(Exception(appL10n.errAppLocked));
      }
    }
    _pendingSends.clear();

    final db = _db;
    _db = null;


    _crypto = null;
    _conversations.clear();
    _lastPreviews.clear();
    _lastTimes.clear();
    _unreadCounts.clear();
    _contacts.clear();
    _groups.clear();
    _serverUsers.clear();
    _peerOnline.clear();
    _pendingIdentityChange.clear();
    _pendingIdentityBundles.clear();
    _loadedPeers.clear();
    _hasMoreHistory.clear();
    _attachmentCache.clear();
    _lastKeyChecked.clear();
    _recentReceivedMsgIds.clear();
    unawaited(TempPreviewCleaner.purgeAll());

    SignalStoreKeyRing.clearKey();
    _vaultSession?.lock();
    _vaultSession = null;
    if (db != null) {
      final closing = db.lock().catchError((Object e) {
        debugPrint('锁定时关闭数据库异常（已忽略）: $e');
      });
      _databaseClosing = closing;
      try {
        await closing.timeout(const Duration(seconds: 2));
      } catch (e) {
        debugPrint('锁定时关闭数据库超时或异常（已忽略）: $e');
      } finally {
        if (identical(_databaseClosing, closing)) _databaseClosing = null;
      }
    }
    if (_disposed) return;
    notifyListeners();
  }

  /// 从锁定态使用新解包出的 [VaultSession] 恢复运行。
  Future<void> unlockWithSession(VaultSession session) async {
    if (_disposed || _api == null || _unlockInProgress) {
      if (!identical(session, _vaultSession)) session.lock();
      throw StateError(appL10n.errCannotUnlockNow);
    }
    final generation = _sessionGeneration;
    _unlockInProgress = true;
    try {
      final closing = _databaseClosing;
      if (closing != null) await closing;
      if (_disposed || generation != _sessionGeneration) {
        throw StateError(appL10n.errUnlockCancelled);
      }
      await _setupUnlocked(_api!, session, allowOffline: true);
    } catch (_) {
      session.lock();
      if (!_disposed && identical(session, _vaultSession)) await lock();
      rethrow;
    } finally {
      _unlockInProgress = false;
    }
  }

  /// App 进入后台/失焦/托盘隐藏时调用：
  /// - 若「热启动免验证」关闭（默认）：立即锁定，清零内存密钥并关闭数据库；
  /// - 若「热启动免验证」开启：保持解锁态，并按可选的 [autoLockSeconds] 兜底超时调度锁定。
  void onAppPaused() {
    if (_disposed) return;
    NotificationService.instance.isAppForeground = false;
    _pausedAt = DateTime.now();
    _autoLockTimer?.cancel();
    if (_unlockInProgress) {
      unawaited(lock());
      return;
    }
    if (_isLocked) return;
    if (!_prefs.skipUnlockOnWarmStart) {
      unawaited(lock());
      return;
    }
    final secs = _prefs.autoLockSeconds;
    if (secs == 0) {
      unawaited(lock());
    } else if (secs > 0) {
      _autoLockTimer = Timer(Duration(seconds: secs), () {
        if (!_disposed &&
            !_isLocked &&
            !NotificationService.instance.isAppForeground) {
          unawaited(lock());
        }
      });
    }
  }

  /// App 进程即将分离退出时调用：若未开启自动登录，尽力吊销服务端令牌。
  void onAppDetached() {
    if (_disposed) return;
    if (!_autoLogin && _api != null) {
      unawaited(_api!.logout());
    }
    onAppPaused();
  }

  /// App 回到前台/从托盘恢复时调用：
  /// 1. 若「热启动免验证」关闭且尚未锁定，立即锁定以确保热启动必进解锁页；
  /// 2. 若「热启动免验证」开启但后台时长超过兜底超时，同样锁定；
  /// 3. 自动检测网络状态：未连接立即重连，半开连接 3 秒无 pong 立即重连。
  Future<void> onAppResumed() async {
    if (_disposed) return;
    NotificationService.instance.isAppForeground = true;
    _autoLockTimer?.cancel();

    final pausedAt = _pausedAt;
    _pausedAt = null;
    // 仅当确实经历过后台暂停/隐藏（pausedAt != null）时才执行热启动锁定；
    // Face ID / 系统权限框 / 控制中心等仅触发 inactive -> resumed 的系统覆盖层不得误锁。
    if (!_isLocked && pausedAt != null) {
      if (!_prefs.skipUnlockOnWarmStart) {
        await lock();
      } else if (_prefs.autoLockSeconds >= 0) {
        final elapsed = DateTime.now().difference(pausedAt).inSeconds;
        if (elapsed >= _prefs.autoLockSeconds) {
          await lock();
        }
      }
    }

    if (_kickedByOtherDevice || _authExpired || _upgradeRequired) return;

    // 切回前台时重置 HTTP 连接池，避免 iOS/Android 复用陈旧半开连接
    _api?.resetHttpClient();

    if (!_connected || _channel == null) {
      await reconnectNow();
      return;
    }

    // 切后台后移动系统常遗留半开 TCP 连接：立刻发送 ping 探活，3 秒内未回 pong 则强制重连
    final activeCh = _channel;
    final probeSentAt = DateTime.now();
    _resumeProbeTimer?.cancel();
    try {
      activeCh?.sink.add(jsonEncode({'type': 'ping'}));
    } catch (_) {
      if (activeCh != null) _handleDisconnect(activeCh);
      return;
    }
    _resumeProbeTimer = Timer(_resumeProbeTimeout, () {
      if (_disposed ||
          _kickedByOtherDevice ||
          _authExpired ||
          _upgradeRequired) {
        return;
      }
      if (!identical(_channel, activeCh)) return;
      final last = _lastPongAt;
      if (last == null || last.isBefore(probeSentAt)) {
        debugPrint('切回前台探活超时，判定为半开连接并自动重连');
        _reconnectAttempt = 0;
        _handleDisconnect(activeCh!);
      }
    });
  }

  /// 串行单飞执行密钥同步/预钥补充，杜绝并发 `generateBundle()` 竞态覆写本地预钥元数据。
  Future<void> _runSerializedKeySync({required bool full}) async {
    if (_disposed || _isLocked || _crypto == null || _api == null) return;
    if (full) {
      _keySyncPendingFull = true;
    } else {
      _keySyncPendingReplenish = true;
    }
    final existing = _keySyncInFlight;
    if (existing != null) {
      await existing;
      return;
    }
    final runner = () async {
      Object? lastFullError;
      StackTrace? lastFullStack;
      while (!_disposed &&
          !_isLocked &&
          (_keySyncPendingFull || _keySyncPendingReplenish)) {
        final runFull = _keySyncPendingFull;
        _keySyncPendingFull = false;
        _keySyncPendingReplenish = false;
        if (runFull) {
          try {
            await _syncKeysOnce();
            lastFullError = null;
            lastFullStack = null;
          } catch (e, st) {
            lastFullError = e;
            lastFullStack = st;
            debugPrint('密钥同步失败: $e');
          }
        } else {
          await _replenishPreKeyOnce();
        }
      }
      if (full && lastFullError != null) {
        Error.throwWithStackTrace(lastFullError, lastFullStack!);
      }
    }();
    _keySyncInFlight = runner;
    try {
      await runner;
    } catch (_) {
      if (full) rethrow;
    } finally {
      if (identical(_keySyncInFlight, runner)) {
        _keySyncInFlight = null;
      }
    }
  }

  Future<void> _syncKeys() => _runSerializedKeySync(full: true);

  Future<void> _syncKeysOnce() async {
    final startGen = _sessionGeneration;
    final api = _api;
    final crypto = _crypto;
    if (_disposed || _isLocked || crypto == null || api == null) return;
    final counts = await api.getPreKeyCount();
    if (_disposed || _isLocked || startGen != _sessionGeneration) return;
    if (counts == null) {
      // 旧版服务端无 /api/keys-count，直接上传完整公钥包
      final bundle = await crypto.generateBundle();
      if (_disposed || _isLocked || startGen != _sessionGeneration) return;
      await api.uploadKeys(bundle);
      await crypto.markBundleUploaded();
      _keysUploaded = true;
      return;
    }
    final replenish = await crypto.generateReplenishBundleIfNeeded(
      serverEcCount: counts.ecPrekeyCount,
      serverKyberCount: counts.kyberPrekeyCount,
    );
    if (_disposed || _isLocked || startGen != _sessionGeneration) return;
    if (replenish != null) {
      await api.uploadKeys(replenish);
      await crypto.markBundleUploaded();
    } else if (!_keysUploaded) {
      // 首次同步时确保 capabilities 与当前签名预钥已在服务端登记（不额外生成 OPK）
      final bundle = await crypto.generateBundle(
        ecOpkCount: 0,
        kyberOpkCount: 0,
      );
      if (_disposed || _isLocked || startGen != _sessionGeneration) return;
      await api.uploadKeys(bundle);
      await crypto.markBundleUploaded();
    }
    _keysUploaded = true;
  }

  /// 登出：仅吊销服务端令牌、清理登录态与原服务器强制策略并锁定擦除内存密钥；保留加密后的本地记录与密钥。
  Future<void> logout() async {
    final api = _api;
    if (api != null) {
      await api.logout();
    }
    await lock(disconnectWs: true);
    try {
      await ScreenSecurity.clearServerPolicy();
    } catch (e) {
      debugPrint('清理服务器防截屏策略失败: $e');
    }
    try {
      await clearSavedSession();
    } catch (e) {
      debugPrint('清理登录态失败: $e');
    }
  }

  /// 尽力清理服务端会话元数据（退出所有已加入群聊并清空未投递密文），供解锁页重置数据时调用。
  Future<void> clearServerConversationsQuietly() async {
    _lockedPendingMessages.clear();
    _leftGroupIds.clear();
    final api = _api;
    if (api == null) return;
    try {
      await api.clearServerConversations();
    } catch (e) {
      debugPrint('清理服务端会话元数据失败: $e');
    }
  }

  /// 危险操作：彻底物理删除该用户的本地聊天数据库、保险库元数据、快捷解锁槽和全部 Signal 密钥，
  /// 并同步退出服务端已加入的所有群聊、清空未投递离线消息，确保不保留任何先前群聊与私人聊天名称。
  /// 各步骤独立容错执行，避免 Windows 文件句柄占用导致后续密钥与会话未清理；返回过程中收集到的错误列表。
  Future<List<String>> wipeLocalData() async {
    final errors = <String>[];
    final api = _api;
    // 先清空本地数据库全部消息行，防止极端情况下 Windows 文件锁导致旧库残留历史会话名
    final db = _db;
    if (db != null) {
      try {
        await db.clearAllMessages();
      } catch (e) {
        debugPrint('清空本地消息表失败: $e');
      }
    }
    // 在吊销令牌前先退出服务端所有群聊并清空未投递密文队列，防止重新登录后复活旧群聊与私聊联系人名称
    if (api != null) {
      try {
        await api.clearServerConversations();
      } catch (e) {
        debugPrint('清理服务端群聊与待投递消息失败: $e');
        errors.add(appL10n.errWipeServerGroupsFailed);
      }
      await api.logout();
    }
    _leftGroupIds.clear();
    try {
      await lock(disconnectWs: true);
    } catch (e) {
      debugPrint('清除数据前锁定失败: $e');
      errors.add(appL10n.errWipeLockFailed);
    }
    try {
      await ScreenSecurity.clearServerPolicy();
    } catch (e) {
      debugPrint('清理服务器防截屏策略失败: $e');
    }
    try {
      await ChatDatabase.deleteDatabaseFiles(storageId);
    } catch (e) {
      debugPrint('删除聊天数据库文件失败: $e');
      errors.add(appL10n.errWipeDbFailed);
    }
    try {
      await VaultManager.instance.wipeVault(storageId);
    } catch (e) {
      debugPrint('删除本地保险库元数据失败: $e');
      errors.add(appL10n.errWipeVaultFailed);
    }
    try {
      await wipeUserKeys(storageId);
    } catch (e) {
      debugPrint('删除 Signal 密钥失败: $e');
      errors.add(appL10n.errWipeSignalFailed);
    }
    try {
      await clearSavedSession();
    } catch (e) {
      debugPrint('清理登录态失败: $e');
      errors.add(appL10n.errWipeSessionFailed);
    }
    return errors;
  }

  /// 清除保存的登录状态（登出）。
  static Future<void> clearSavedSession() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _userKey);
    await _storage.delete(key: _baseKey);
  }

  /// HTTP 401 或 WS 4401 统一收口：递增值班代次、清理已保存会话并永久阻断失效 token 触发自动重连。
  void _handleAuthExpired() {
    _wsGeneration++;
    _authExpired = true;
    _reconnecting = false;
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    _resumeProbeTimer?.cancel();
    _connected = false;
    _error = appL10n.errAuthExpired;
    final sub = _wsSub;
    _wsSub = null;
    if (sub != null) {
      unawaited(sub.cancel().catchError((_) {}));
    }
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      unawaited(ch.sink.close().catchError((_) {}));
    }
    unawaited(clearSavedSession().catchError((_) {}));
    notifyListeners();
  }

  /// HTTP 426 或 WS 4426/upgrade_required 统一收口：停止重连并断开现有 WS，防止半状态不一致。
  void _handleUpgradeRequired(String? detail) {
    _wsGeneration++;
    _upgradeRequired = true;
    _reconnecting = false;
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    _resumeProbeTimer?.cancel();
    _connected = false;
    _error = translateServerMessage(detail) ??
        appL10n.homeUpgradeRequiredFallback;
    final sub = _wsSub;
    _wsSub = null;
    if (sub != null) {
      unawaited(sub.cancel().catchError((_) {}));
    }
    final ch = _channel;
    _channel = null;
    if (ch != null) {
      unawaited(ch.sink.close().catchError((_) {}));
    }
    notifyListeners();
  }

  /// 立即触发重连（UI 手动重试、切回前台恢复或重新接管用）。
  /// 注意：不预先清零 `_upgradeRequired`，仅当新连接真正收到服务端 `auth_ok` 时才清除；
  /// 若服务端已判定登录过期（4401），则严禁再用失效 token 重连。
  Future<void> reconnectNow({Duration? handshakeTimeout}) async {
    if (_disposed || _connected || _authExpired || _upgradeRequired) return;
    _reconnectTimer?.cancel();
    _resumeProbeTimer?.cancel();
    _reconnectAttempt = 0;
    _kickedByOtherDevice = false;
    _reconnecting = true;
    if (!_upgradeRequired) {
      _error = null;
    }
    notifyListeners();
    await _connectWs(
      handshakeTimeout: handshakeTimeout ?? const Duration(seconds: 15),
    );
  }

  /// 发送前若未连接（且非被踢/锁定），自动尝试重连并短暂等待 auth_ok（单飞锁防并发覆盖 _authOkCompleter）。
  Future<void> _ensureConnected() async {
    if (_isLocked) {
      throw Exception(appL10n.errAppLocked);
    }
    if (_connected && _channel != null) return;
    if (_authExpired) {
      throw Exception(appL10n.errAuthExpired);
    }
    if (_kickedByOtherDevice) {
      throw Exception(appL10n.errKickedByOtherDevice);
    }
    if (_upgradeRequired) {
      throw Exception(
        _error ?? appL10n.homeUpgradeRequiredFallback,
      );
    }
    final existing = _ensuringConnection;
    if (existing != null) {
      return existing;
    }
    final task = () async {
      const totalBudget = Duration(seconds: 6);
      final deadline = DateTime.now().add(totalBudget);
      final waiter = Completer<void>();
      _authOkCompleter = waiter;
      await reconnectNow(handshakeTimeout: const Duration(seconds: 5));
      if (_connected && _channel != null) return;
      final remaining = deadline.difference(DateTime.now());
      if (remaining > Duration.zero) {
        try {
          await waiter.future.timeout(remaining);
        } catch (_) {}
      }
      if (!_connected || _channel == null) {
        throw Exception(appL10n.errNotConnectedReconnectFailed);
      }
    }();
    _ensuringConnection = task;
    try {
      await task;
    } finally {
      if (identical(_ensuringConnection, task)) {
        _ensuringConnection = null;
      }
    }
  }

  Future<void> _connectWs({
    Duration handshakeTimeout = const Duration(seconds: 15),
  }) async {
    if (_disposed ||
        _api == null ||
        _kickedByOtherDevice ||
        _upgradeRequired ||
        _authExpired) {
      return;
    }
    final generation = ++_wsGeneration;
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    _resumeProbeTimer?.cancel();
    final subscription = _wsSub;
    final oldChannel = _channel;
    _wsSub = null;
    _channel = null;
    try {
      await subscription?.cancel();
    } finally {
      try {
        await oldChannel?.sink.close();
      } catch (_) {}
    }
    if (_disposed ||
        generation != _wsGeneration ||
        _kickedByOtherDevice ||
        _upgradeRequired ||
        _authExpired) {
      return;
    }

    final wsBase = base.replaceFirst(RegExp(r'^http'), 'ws');
    WebSocketChannel? channel;
    try {
      // 不再把 token 放在 URL query 中，避免落入 Nginx / CDN 访问日志
      channel = WebSocketChannel.connect(Uri.parse('$wsBase/ws'));
      _channel = channel;
      _lastPongAt = DateTime.now();

      // web_socket_channel 3.x：先挂载错误处理并等待握手完成，防止异步握手异常成为未捕获错误
      final readyFuture = channel.ready;
      unawaited(readyFuture.catchError((_) {}));
      await readyFuture.timeout(handshakeTimeout);
      if (_disposed ||
          generation != _wsGeneration ||
          !identical(_channel, channel) ||
          _kickedByOtherDevice ||
          _upgradeRequired ||
          _authExpired) {
        unawaited(channel.sink.close().catchError((_) {}));
        return;
      }

      final activeChannel = channel;
      _wsSub = activeChannel.stream.listen(
        _handleIncoming,
        onDone: () => _handleDisconnect(activeChannel),
        onError: (_) => _handleDisconnect(activeChannel),
      );

      // 首帧鉴权（附带客户端版本与能力声明，满足服务端强制屏幕保护升级门禁）
      activeChannel.sink.add(jsonEncode({
        'type': 'auth',
        'token': _api!.token,
        'client_version': kAppVersion,
        'client_caps': Api.clientCapabilities,
      }));
    } catch (e) {
      debugPrint('WebSocket 连接失败: $e');
      if (channel != null) {
        unawaited(channel.sink.close().catchError((_) {}));
      }
      if (identical(_channel, channel)) {
        _channel = null;
      }
      if (!_disposed &&
          generation == _wsGeneration &&
          !_kickedByOtherDevice &&
          !_upgradeRequired &&
          !_authExpired) {
        _connected = false;
        _scheduleReconnect();
        notifyListeners();
      }
    }
  }

  void _startHeartbeat() {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = Timer.periodic(_heartbeatInterval, (_) {
      if (_disposed || !_connected || _channel == null) return;
      final last = _lastPongAt;
      if (last != null && DateTime.now().difference(last) > _heartbeatTimeout) {
        debugPrint('WebSocket 心跳超时，主动重连');
        _handleDisconnect(_channel!);
        return;
      }
      try {
        _channel?.sink.add(jsonEncode({'type': 'ping'}));
      } catch (_) {
        if (_channel != null) _handleDisconnect(_channel!);
      }
    });
  }

  void _handleDisconnect(WebSocketChannel channel) {
    if (!identical(_channel, channel)) return;
    final closeCode = channel.closeCode;
    _heartbeatTimer?.cancel();
    _resumeProbeTimer?.cancel();
    _connected = false;
    _channel = null;
    _peerOnline.clear();
    for (final c in _pendingSends.values) {
      if (!c.isCompleted) {
        c.completeError(Exception(appL10n.errConnectionLost));
      }
    }
    _pendingSends.clear();

    if (!_disposed) {
      if (closeCode == 4000) {
        _wsGeneration++;
        _kickedByOtherDevice = true;
        _reconnecting = false;
        _error = appL10n.errKickedShort;
      } else if (closeCode == 4401) {
        _wsGeneration++;
        _authExpired = true;
        _reconnecting = false;
        _error = appL10n.errAuthExpired;
        unawaited(clearSavedSession().catchError((_) {}));
      } else if (closeCode == 4426 || _upgradeRequired) {
        _wsGeneration++;
        _upgradeRequired = true;
        _reconnecting = false;
        _error ??= appL10n.homeUpgradeRequiredFallback;
      } else {
        _scheduleReconnect();
      }
    }
    notifyListeners();
  }

  void _scheduleReconnect() {
    if (_disposed || _authExpired) return;
    final generation = _wsGeneration;
    _reconnectTimer?.cancel();
    _reconnecting = true;
    final delaySec = min(30, 1 << min(_reconnectAttempt + 1, 5));
    _reconnectAttempt++;
    _reconnectTimer = Timer(Duration(seconds: delaySec), () async {
      if (_disposed ||
          _connected ||
          generation != _wsGeneration ||
          _kickedByOtherDevice ||
          _upgradeRequired ||
          _authExpired) {
        return;
      }
      if (!_isLocked && !_keysUploaded) {
        try {
          await _syncKeys();
        } on ApiException catch (e) {
          if (e.isUnauthorized) {
            _handleAuthExpired();
            return;
          }
        } catch (_) {}
      }
      if (generation != _wsGeneration ||
          _disposed ||
          _connected ||
          _kickedByOtherDevice ||
          _upgradeRequired ||
          _authExpired) {
        return;
      }
      await _connectWs();
    });
  }

  void _handleIncoming(dynamic data) {
    if (_disposed) return;
    _lastPongAt = DateTime.now();
    _resumeProbeTimer?.cancel();
    Map<String, dynamic> msg;
    try {
      final decoded = jsonDecode(data as String);
      if (decoded is! Map<String, dynamic>) return;
      msg = decoded;
    } catch (_) {
      return;
    }

    final type = msg['type'];
    if (type == 'auth_ok') {
      _connected = true;
      _reconnecting = false;
      _kickedByOtherDevice = false;
      _authExpired = false;
      _upgradeRequired = false;
      _reconnectAttempt = 0;
      _error = null;
      _startHeartbeat();
      if (msg.containsKey('show_users') ||
          msg.containsKey('show_online') ||
          msg.containsKey('force_screen_security') ||
          msg.containsKey('force_prevent_screenshot') ||
          msg.containsKey('force_prevent_screen_recording')) {
        _applyServerFeatures(
          ServerFeatures.fromJson(msg),
          triggerRefresh: false,
        );
      }
      final waiter = _authOkCompleter;
      _authOkCompleter = null;
      if (waiter != null && !waiter.isCompleted) {
        waiter.complete();
      }
      if (!_isLocked) {
        unawaited(_syncKeys().catchError((Object e) {
          debugPrint('重连后同步公钥失败: $e');
        }));
        unawaited(
          refreshGroups()
              .catchError((Object e) {
                debugPrint('重连后刷新群组失败: $e');
              })
              .whenComplete(() {
                unawaited(refreshServerDirectory().catchError((Object e) {
                  debugPrint('重连后刷新服务器成员/在线状态失败: $e');
                }));
              }),
        );
      }
      notifyListeners();
      return;
    }
    if (type == 'presence') {
      if (!_serverFeatures.showOnline || _isLocked) return;
      final targetUser = msg['username'];
      final online = msg['online'];
      if (targetUser is String && targetUser.isNotEmpty && online is bool) {
        _peerOnline[targetUser] = online;
        final idx = _serverUsers.indexWhere((u) => u.username == targetUser);
        if (idx >= 0) {
          _serverUsers[idx] = _serverUsers[idx].copyWith(online: online);
        } else if (_serverFeatures.showUsers) {
          unawaited(refreshServerDirectory().catchError((_) {}));
        }
        notifyListeners();
      }
      return;
    }
    if (type == 'server_config') {
      _applyServerFeatures(
        ServerFeatures.fromJson(msg),
        triggerRefresh: !_isLocked,
      );
      return;
    }
    if (type == 'users_updated') {
      if (!_isLocked && _serverFeatures.showUsers) {
        unawaited(refreshServerDirectory().catchError((Object e) {
          debugPrint('收到成员变更通知后刷新失败: $e');
        }));
      }
      return;
    }
    if (type == 'pong') {
      return;
    }
    if (type == 'sent') {
      final id = msg['id'] as String?;
      if (id != null) {
        final c = _pendingSends.remove(id);
        if (c != null && !c.isCompleted) c.complete();
      }
      return;
    }
    if (type == 'error') {
      final code = msg['code'] as String?;
      final id = msg['id'] as String?;
      final rawDetail = msg['detail']?.toString();
      final detail = translateServerMessage(rawDetail) ??
          rawDetail ??
          appL10n.errServerError;
      if (code == 'upgrade_required') {
        _handleUpgradeRequired(rawDetail);
        return;
      }
      if (id != null) {
        final c = _pendingSends.remove(id);
        if (c != null && !c.isCompleted) c.completeError(Exception(detail));
      }
      return;
    }
    if (type == 'group_updated') {
      if (!_isLocked) {
        unawaited(refreshGroups().catchError((Object e) {
          debugPrint('收到群成员变更通知后刷新群组失败: $e');
        }));
      }
      return;
    }
    if (type == 'prekeys_low') {
      if (!_isLocked) {
        unawaited(
          _replenishPreKeyIfNeeded().catchError((Object e) {
            debugPrint('收到 prekeys_low 后补充预钥失败: $e');
          }),
        );
      }
      return;
    }
    if (type == 'message') {
      // 兼容旧服务端（不发 auth_ok 直接发消息的场景）
      if (!_connected) {
        _connected = true;
        _reconnecting = false;
        _reconnectAttempt = 0;
        _startHeartbeat();
      }
      final incomingGroupId = msg['group_id'] as String?;
      if (incomingGroupId != null && _leftGroupIds.contains(incomingGroupId)) {
        // 已退出群聊的消息：即使处于锁屏态也直接忽略并 ACK，不入库、不弹任何通知
        _sendAck(msg['id']);
        return;
      }
      if (_isLocked) {
        // 锁定态：不解密、不 ACK，仅记录待解锁后处理（带容量上限防止恶意刷爆内存），并弹出无发送者/无内容的隐私通知
        final msgKey = msg['id']?.toString() ?? _genId();
        final isNew = !_lockedPendingMessages.containsKey(msgKey);
        if (isNew && _lockedPendingMessages.length >= maxLockedPendingMessages) {
          _lockedPendingMessages.remove(_lockedPendingMessages.keys.first);
          _lockedPendingOverflow = true;
        }
        _lockedPendingMessages[msgKey] = msg;
        if (isNew) {
          unawaited(
            NotificationService.instance.showMessageNotification(
              forceShow: true,
            ),
          );
        }
        return;
      }
      final fromUser = msg['from'];
      final ctStr = msg['ciphertext'];
      if (fromUser is! String ||
          ctStr is! String ||
          fromUser.isEmpty ||
          ctStr.isEmpty) {
        return;
      }
      final queueKey = (msg['group_id'] is String && (msg['group_id'] as String).isNotEmpty)
          ? 'group:${msg['group_id']}'
          : fromUser;
      unawaited(
        _enqueueInbound(
          queueKey,
          () => _decryptAndStore(fromUser, ctStr, msg),
        ),
      );
    }
  }

  /// 按会话/联系人粒度串行执行整条入站处理链（去重 -> 解密 -> 群校验 -> 入库 -> ACK -> 通知），
  /// 防止并发消息导致重复落库、乱序或并发弹窗竞态。
  Future<void> _enqueueInbound(String key, Future<void> Function() task) {
    final prev = _inboundQueues[key] ?? Future<void>.value();
    final completer = Completer<void>();
    final next = prev.then((_) => completer.future);
    _inboundQueues[key] = next;
    return prev.then((_) async {
      try {
        await task();
      } finally {
        completer.complete();
        if (identical(_inboundQueues[key], next)) {
          _inboundQueues.remove(key);
        }
      }
    });
  }

  void _sendAck(dynamic msgId) {
    if (msgId == null || !_connected) return;
    try {
      _channel?.sink.add(jsonEncode({'type': 'ack', 'ids': [msgId]}));
    } catch (_) {}
  }

  Future<bool> _decryptAndStore(
    String from,
    String ciphertext,
    Map<String, dynamic> raw, {
    bool suppressNotification = false,
  }) async {
    final startGen = _sessionGeneration;
    if (_isLocked || _crypto == null || _db == null) return false;
    bool isStillActive() =>
        !_disposed && !_isLocked && _db != null && startGen == _sessionGeneration;

    final rawMsgId = raw['id']?.toString();
    if (rawMsgId != null && _recentReceivedMsgIds.contains(rawMsgId)) {
      _sendAck(raw['id']);
      return true;
    }
    try {
      final plaintext = await _crypto!.decrypt(from, ciphertext);
      if (!isStillActive()) return false;
      final payload = MessagePayload.decode(plaintext);
      if (payload.isGroup) {
        final gid = payload.groupId!;
        final outerGid = raw['group_id'] as String?;
        if (outerGid != null && outerGid.isNotEmpty && outerGid != gid) {
          // 外层帧 group_id 与加密信封内 group_id 不一致，拒绝伪造群消息并 ACK 丢弃
          debugPrint('拒绝外层 group_id($outerGid) 与内层($gid) 不一致的消息');
          if (isStillActive()) _sendAck(raw['id']);
          return true;
        }
        final convId = 'group:$gid';
        if (_leftGroupIds.contains(gid)) {
          // 已退出该群聊：彻底丢弃，不写入数据库、不恢复会话、不弹通知，并 ACK 删除服务端密文
          if (isStillActive()) _sendAck(raw['id']);
          return true;
        }
        var group = _groups[gid];
        if (group == null || !group.members.contains(from)) {
          final api = _api;
          if (api == null) return false;
          try {
            final fetched = await api.getGroup(gid);
            if (!isStillActive()) return false;
            if (!fetched.members.contains(username)) {
              _leftGroupIds.add(gid);
              await _purgeGroupLocally(gid);
              if (isStillActive()) _sendAck(raw['id']);
              return true;
            }
            _groups[gid] = fetched;
            group = fetched;
          } on ApiException catch (e) {
            if (e.statusCode == 403 || e.statusCode == 404) {
              _leftGroupIds.add(gid);
              await _purgeGroupLocally(gid);
              if (isStillActive()) _sendAck(raw['id']);
              return true;
            }
            debugPrint('校验群成员身份失败($gid): $e');
            return false;
          } catch (e) {
            debugPrint('校验群成员身份异常($gid): $e');
            return false;
          }
        }
        if (!group.members.contains(from)) {
          debugPrint('拒绝非群成员 $from 伪造群 $gid 的消息');
          if (isStillActive()) _sendAck(raw['id']);
          return true;
        }
        final dbRaw = MessagePayload.attachSender(plaintext, from);
        final incomingMsg = Message.fromPayload(
          peer: convId,
          payload: payload,
          outgoing: false,
          time: DateTime.now(),
          senderOverride: from,
        );
        if (!isStillActive()) return false;
        await _add(incomingMsg, rawForDb: dbRaw);
        if (!isStillActive()) return false;
        if (!suppressNotification) {
          unawaited(
            NotificationService.instance.showMessageNotification(
              conversationId: convId,
            ),
          );
        }
      } else {
        final incomingMsg = Message.fromPayload(
          peer: from,
          payload: payload,
          outgoing: false,
          time: DateTime.now(),
        );
        if (!isStillActive()) return false;
        await _add(incomingMsg, rawForDb: plaintext);
        if (!isStillActive()) return false;
        if (!suppressNotification) {
          unawaited(
            NotificationService.instance.showMessageNotification(
              conversationId: from,
            ),
          );
        }
      }
      if (rawMsgId != null) {
        _recentReceivedMsgIds.add(rawMsgId);
        while (_recentReceivedMsgIds.length > _maxRecentMsgIds) {
          _recentReceivedMsgIds.remove(_recentReceivedMsgIds.first);
        }
      }
      // 仅在本地 DB 落盘完成且会话未锁定/切换后才 ACK，彻底杜绝 lock() 竞态丢消息
      if (isStillActive()) {
        _sendAck(raw['id']);
      }
      // 若一次性预钥被消费，后台补充上传新预钥
      unawaited(
        _replenishPreKeyIfNeeded().catchError((Object e) {
          debugPrint('后台补充预钥失败: $e');
        }),
      );
      return true;
    } on LibSignalException catch (e) {
      debugPrint('解密失败 code=${e.code}: ${e.message}');
      if (e.code == LibSignalErrorCode.duplicatedMessage) {
        if (isStillActive()) _sendAck(raw['id']);
        return true;
      }
      if (e.code == LibSignalErrorCode.untrustedIdentity) {
        // S-11: 严禁在用户核对安全码确认前自动 resetSession 或覆盖已信任身份公钥；
        // 仅拉取最新公钥包待核对并提示用户，不发 ACK 保留密文。
        final hasNewServerKey = await _preparePendingIdentityChange(from);
        if (!isStillActive()) return false;
        final outerGid = raw['group_id'];
        final noticePeer =
            (outerGid is String && outerGid.isNotEmpty) ? 'group:$outerGid' : from;
        final isGroupNotice = noticePeer != from;
        if (hasNewServerKey) {
          _addSystemNotice(
            noticePeer,
            isGroupNotice
                ? appL10n.errIncomingGroupKeyChanged(from)
                : appL10n.errIncomingPeerKeyChanged,
          );
        } else {
          _addSystemNotice(
            noticePeer,
            isGroupNotice
                ? appL10n.errIncomingGroupKeyUnsynced(from)
                : appL10n.errIncomingPeerKeyUnsynced,
          );
        }
        return true;
      } else if (e.code == LibSignalErrorCode.invalidSession ||
          e.code == LibSignalErrorCode.sessionNotFound) {
        final crypto = _crypto;
        if (!isStillActive() || crypto == null) return false;
        await crypto.resetSession(from);
        if (!isStillActive()) return false;
        _addSystemNotice(from, appL10n.errIncomingDecryptResync);
        return false;
      } else {
        if (isStillActive()) {
          _addSystemNotice(from, appL10n.errIncomingDecryptRetry);
        }
        return false;
      }
    } catch (e) {
      debugPrint('解密异常: $e');
      if (isStillActive()) {
        _addSystemNotice(from, appL10n.errIncomingDecryptTempError);
      }
      return false;
    }
  }

  Future<void> _replenishPreKeyIfNeeded() =>
      _runSerializedKeySync(full: false);

  Future<void> _replenishPreKeyOnce() async {
    final startGen = _sessionGeneration;
    final api = _api;
    final crypto = _crypto;
    if (_disposed || _isLocked || api == null || crypto == null) return;
    try {
      final counts = await api.getPreKeyCount();
      if (_disposed || _isLocked || startGen != _sessionGeneration) return;
      if (counts == null) {
        final before = await crypto.identityStore.loadBundleMeta();
        final after = await crypto.generateBundle(
          ecOpkCount: 0,
          kyberOpkCount: 0,
        );
        if (_disposed || _isLocked || startGen != _sessionGeneration) return;
        if (before == null ||
            before['pending_upload'] == true ||
            before['prekey_id'] != after['prekey_id'] ||
            before['signed_prekey_id'] != after['signed_prekey_id'] ||
            before['kyber_prekey_id'] != after['kyber_prekey_id']) {
          await api.uploadKeys(after);
          await crypto.markBundleUploaded();
        }
        return;
      }
      final replenish = await crypto.generateReplenishBundleIfNeeded(
        serverEcCount: counts.ecPrekeyCount,
        serverKyberCount: counts.kyberPrekeyCount,
      );
      if (_disposed || _isLocked || startGen != _sessionGeneration) return;
      if (replenish != null) {
        await api.uploadKeys(replenish);
        await crypto.markBundleUploaded();
      }
    } catch (e) {
      debugPrint('补充预钥失败: $e');
    }
  }

  /// 检查对方身份公钥是否确实变更：先调用只读身份接口避免浪费对方 OPK，确认变更后再拉取完整公钥包。
  Future<bool> _preparePendingIdentityChange(String peer) async {
    final startGen = _sessionGeneration;
    bool isStillActive() =>
        !_disposed &&
        !_isLocked &&
        startGen == _sessionGeneration &&
        _crypto != null;
    try {
      final api = _api;
      final crypto = _crypto;
      if (api == null || crypto == null || !isStillActive()) return false;
      final idInfo = await api.fetchIdentityOnly(peer);
      if (!isStillActive()) return false;
      if (idInfo != null && await crypto.verifyIdentity(peer, idInfo)) {
        return false;
      }
      if (!isStillActive()) return false;
      final bundle = await api.fetchKeys(peer);
      if (!isStillActive()) return false;
      if (await crypto.verifyIdentity(peer, bundle)) {
        return false;
      }
      if (!isStillActive()) return false;
      final rawIdentityPub = bundle['identity_pub'];
      if (rawIdentityPub is! String || rawIdentityPub.isEmpty) {
        return false;
      }
      final peerIdentity = PublicKey.deserialize(
        bytes: base64Decode(rawIdentityPub),
      );
      final safetyNum = await crypto.safetyNumberWithKey(peer, peerIdentity);
      if (!isStillActive()) return false;
      _pendingIdentityBundles[peer] = bundle;
      _pendingIdentityChange[peer] = safetyNum;
      notifyListeners();
      return true;
    } catch (e) {
      debugPrint('获取新身份钥失败: $e');
      return false;
    }
  }

  /// 在会话中插入一条系统提示（非加密，仅本地显示，不落库）。
  void _addSystemNotice(String peer, String text) {
    _conversations.putIfAbsent(peer, () => []).add(
          Message(peer: peer, text: text, outgoing: false, time: DateTime.now()),
        );
    _lastPreviews[peer] = _ConversationPreview(
      kind: MessageKind.text,
      text: text,
      outgoing: false,
      isGroup: isGroupConversation(peer),
    );
    _bumpContact(peer);
    notifyListeners();
  }

  /// 清理单个群聊在本地内存与数据库中的全部会话痕迹。
  Future<void> _purgeGroupLocally(String groupId) async {
    final convId = 'group:$groupId';
    _groups.remove(groupId);
    _contacts.remove(convId);
    _conversations.remove(convId);
    _lastPreviews.remove(convId);
    _lastTimes.remove(convId);
    _unreadCounts.remove(convId);
    _loadedPeers.remove(convId);
    _hasMoreHistory.remove(convId);
    final db = _db;
    if (db != null) {
      try {
        await db.deletePeerMessages(convId);
      } catch (e) {
        debugPrint('删除群聊本地消息失败($groupId): $e');
      }
    }
  }

  /// 刷新当前用户所在的群组列表，并移除已退出或已解散的本地群聊记录。
  Future<void> refreshGroups() async {
    final startGen = _sessionGeneration;
    if (_disposed || _isLocked || _api == null) return;
    final list = await _api!.listGroups();
    if (_disposed || _isLocked || startGen != _sessionGeneration) return;
    final activeIds = <String>{};
    for (final g in list) {
      activeIds.add(g.id);
      _leftGroupIds.remove(g.id);
      _groups[g.id] = g;
      if (!_contacts.contains(g.conversationId)) {
        _contacts.add(g.conversationId);
      }
    }
    final staleGroupIds = <String>{
      ..._groups.keys.where((gid) => !activeIds.contains(gid)),
      ..._contacts
          .where(isGroupConversation)
          .map(groupIdOf)
          .where((gid) => !activeIds.contains(gid)),
    };
    for (final gid in staleGroupIds) {
      _leftGroupIds.add(gid);
      await _purgeGroupLocally(gid);
    }
    notifyListeners();
    if (!_isLocked &&
        _serverFeatures.showOnline &&
        !_serverFeatures.showUsers) {
      unawaited(syncKnownPeersPresence().catchError((_) {}));
    }
  }

  void _applyServerFeatures(
    ServerFeatures next, {
    required bool triggerRefresh,
  }) {
    final prev = _serverFeatures;
    _serverConfigLoaded = true;
    _serverFeatures = next;
    // 同步当前服务器管理员的独立强制防截屏/防录屏策略（并持久化绑定当前服务器）
    unawaited(
      ScreenSecurity.applyServerPolicy(
        serverBase: base,
        forceScreenshot: next.forcePreventScreenshot,
        forceScreenRecording: next.forcePreventScreenRecording,
      ).catchError((Object e) {
        debugPrint('应用服务器防截屏策略失败: $e');
        return false;
      }),
    );
    if (!next.showUsers) {
      _serverUsers.clear();
    }
    if (!next.showOnline) {
      _peerOnline.clear();
      for (var i = 0; i < _serverUsers.length; i++) {
        _serverUsers[i] = _serverUsers[i].copyWith(clearOnline: true);
      }
    }
    notifyListeners();

    if (!triggerRefresh || _isLocked) return;
    if (next.showUsers &&
        (!prev.showUsers ||
            _serverUsers.isEmpty ||
            (next.showOnline && !prev.showOnline))) {
      unawaited(refreshServerDirectory().catchError((Object e) {
        debugPrint('刷新服务器成员列表失败: $e');
      }));
    } else if (!next.showUsers &&
        next.showOnline &&
        (!prev.showOnline || prev.showUsers)) {
      unawaited(syncKnownPeersPresence().catchError((Object e) {
        debugPrint('同步联系人在线状态失败: $e');
      }));
    }
  }

  List<String> _collectKnownPeers() {
    final set = <String>{};
    for (final c in _contacts) {
      if (!isGroupConversation(c) && c.trim().isNotEmpty && c != username) {
        set.add(c.trim());
      }
    }
    for (final g in _groups.values) {
      for (final m in g.members) {
        if (m.trim().isNotEmpty && m != username) {
          set.add(m.trim());
        }
      }
    }
    return set.toList();
  }

  /// 当关闭服务器成员列表但开启在线状态时，仅向服务器订阅并查询本地已知联系人/群成员的在线状态。
  Future<void> syncKnownPeersPresence() async {
    final startGen = _sessionGeneration;
    if (_disposed || _isLocked || _api == null) return;
    final peers = _collectKnownPeers();
    if (_connected && _channel != null) {
      try {
        _channel!.sink.add(
          jsonEncode({'type': 'watch_presence', 'usernames': peers}),
        );
      } catch (_) {}
    }
    if (!_serverFeatures.showOnline) {
      if (_peerOnline.isNotEmpty) {
        _peerOnline.clear();
        notifyListeners();
      }
      return;
    }
    if (peers.isEmpty) {
      if (_peerOnline.isNotEmpty) {
        _peerOnline.clear();
        notifyListeners();
      }
      return;
    }
    final res = await _api!.fetchPresence(peers);
    if (_disposed || _isLocked || startGen != _sessionGeneration) return;
    if (!res.showOnline) {
      _applyServerFeatures(
        ServerFeatures(
          showUsers: _serverFeatures.showUsers,
          showOnline: false,
          forcePreventScreenshot: _serverFeatures.forcePreventScreenshot,
          forcePreventScreenRecording:
              _serverFeatures.forcePreventScreenRecording,
        ),
        triggerRefresh: false,
      );
      return;
    }
    _peerOnline
      ..clear()
      ..addAll(res.presence);
    notifyListeners();
  }

  /// 同步服务器功能开关，并按开关拉取服务器成员列表或已知联系人在线状态。
  Future<void> refreshServerDirectory() async {
    final api = _api;
    if (_disposed || api == null) return;
    final seq = ++_directoryRefreshSeq;
    final config = await api.getServerConfig();
    if (_disposed || seq != _directoryRefreshSeq) return;
    _applyServerFeatures(config, triggerRefresh: false);
    if (_isLocked) return;

    if (config.showUsers) {
      try {
        final result = await api.fetchServerUsers();
        if (_disposed || _isLocked || seq != _directoryRefreshSeq) return;
        _applyServerFeatures(
          ServerFeatures(
            showUsers: result.features.showUsers,
            showOnline: result.features.showOnline,
            forcePreventScreenshot: result.features.forcePreventScreenshot,
            forcePreventScreenRecording:
                result.features.forcePreventScreenRecording,
          ),
          triggerRefresh: false,
        );
        _serverUsers
          ..clear()
          ..addAll(result.users);
        _peerOnline.clear();
        if (result.features.showOnline) {
          for (final u in result.users) {
            if (u.online != null) {
              _peerOnline[u.username] = u.online!;
            }
          }
        }
        notifyListeners();
      } on ApiException catch (e) {
        if (_disposed || _isLocked || seq != _directoryRefreshSeq) return;
        if (e.statusCode == 403) {
          _applyServerFeatures(
            ServerFeatures(
              showUsers: false,
              showOnline: _serverFeatures.showOnline,
              forcePreventScreenshot: config.forcePreventScreenshot,
              forcePreventScreenRecording: config.forcePreventScreenRecording,
            ),
            triggerRefresh: false,
          );
          if (_serverFeatures.showOnline) {
            await syncKnownPeersPresence();
          }
          return;
        }
        rethrow;
      }
    } else if (config.showOnline) {
      await syncKnownPeersPresence();
    }
  }

  /// 创建新群组。
  Future<GroupInfo> createGroup(String name, List<String> members) async {
    final g = await _api!.createGroup(name, members);
    _leftGroupIds.remove(g.id);
    _groups[g.id] = g;
    _bumpContact(g.conversationId);
    notifyListeners();
    if (!_isLocked &&
        _serverFeatures.showOnline &&
        !_serverFeatures.showUsers) {
      unawaited(syncKnownPeersPresence().catchError((_) {}));
    }
    return g;
  }

  /// 邀请新成员加入群组。
  Future<GroupInfo> addGroupMember(String groupId, String memberUsername) async {
    final g = await _api!.addGroupMember(groupId, memberUsername);
    _groups[g.id] = g;
    notifyListeners();
    if (!_isLocked &&
        _serverFeatures.showOnline &&
        !_serverFeatures.showUsers) {
      unawaited(syncKnownPeersPresence().catchError((_) {}));
    }
    return g;
  }

  /// 退出群组并彻底移除本地会话与历史消息，后续不再接收该群任何消息。
  Future<void> leaveGroup(String groupId) async {
    await _api!.leaveGroup(groupId);
    _leftGroupIds.add(groupId);
    await _purgeGroupLocally(groupId);
    notifyListeners();
  }

  /// 下载并端到端解密视频/文件附件（带 32MB LRU 内存缓存，后台 Isolate 解密，自动兼容 v1/v2）。
  Future<Uint8List> downloadAndDecryptAttachment(Message msg) async {
    final attId = msg.attachmentId;
    final key = msg.attachmentKey;
    final nonce = msg.attachmentNonce;
    if (attId == null || key == null || nonce == null) {
      throw Exception(appL10n.errAttachmentInfoIncomplete);
    }
    final cached = _attachmentCache.get(attId);
    if (cached != null) return cached;

    final generation = _sessionGeneration;
    _checkSession(generation);
    final ciphertext = await _api!.downloadAttachment(attId);
    _checkSession(generation);
    final plaintext = await decryptAttachmentBytesAutoAsync(
      ciphertext: ciphertext,
      keyBase64: key,
      nonceBase64: nonce,
    );
    if (_disposed || _isLocked || generation != _sessionGeneration) {
      plaintext.fillRange(0, plaintext.length, 0);
      throw StateError(appL10n.errSessionLockedOrSwitched);
    }
    _attachmentCache.put(attId, plaintext);
    return plaintext;
  }

  /// 流式下载并解密附件直接写入 [destination]（适合大视频与大文件，避免占满内存）。
  /// 入口与每次异步 I/O / Isolate 返回后均校验锁定状态与会话代次，锁屏时立即删除已写出的临时明文文件。
  Future<void> downloadAndDecryptAttachmentToFile(
    Message msg,
    File destination,
  ) async {
    final attId = msg.attachmentId;
    final key = msg.attachmentKey;
    final nonce = msg.attachmentNonce;
    if (attId == null || key == null || nonce == null) {
      throw Exception(appL10n.errAttachmentInfoIncomplete);
    }
    final generation = _sessionGeneration;
    _checkSession(generation);
    final cached = _attachmentCache.get(attId);
    if (cached != null) {
      await destination.writeAsBytes(cached, flush: true);
      if (_disposed || _isLocked || generation != _sessionGeneration) {
        await TempPreviewCleaner.deleteFileQuietly(destination);
        throw StateError(appL10n.errSessionLockedOrSwitched);
      }
      return;
    }
    final encTemp = await TempPreviewCleaner.createTempFile('enc_$attId.bin');
    var succeeded = false;
    try {
      _checkSession(generation);
      final api = _api;
      if (api == null) throw StateError(appL10n.errSessionLockedOrSwitched);
      await api.downloadAttachmentToFile(attId, encTemp);
      _checkSession(generation);
      await decryptAttachmentFileToFile(
        encryptedPath: encTemp.path,
        outputPath: destination.path,
        keyBase64: key,
        nonceBase64: nonce,
      );
      _checkSession(generation);
      succeeded = true;
    } finally {
      await TempPreviewCleaner.deleteFileQuietly(encTemp);
      if (!succeeded) {
        await TempPreviewCleaner.deleteFileQuietly(destination);
      }
    }
  }

  String _shortBytesHash(List<int> bytes) {
    final digest = const crypto_dart.DartSha256().hashSync(bytes).bytes;
    final buf = StringBuffer();
    for (final b in digest.take(12)) {
      buf.write(b.toRadixString(16).padLeft(2, '0'));
    }
    return buf.toString();
  }

  void _putPendingGroupDelivery(String key, _PendingGroupDelivery entry) {
    _pendingGroupDeliveries.remove(key);
    _pendingGroupDeliveries[key] = entry;
    while (_pendingGroupDeliveries.length > _maxPendingGroupDeliveries) {
      _pendingGroupDeliveries.remove(_pendingGroupDeliveries.keys.first);
    }
  }

  /// 发送文本消息（支持单聊与群聊，群聊重试自动跳过已送达成员）。
  Future<void> send(String target, String text) async {
    final group = groupOf(target);
    final wire = MessagePayload.encodeText(
      text,
      groupId: group?.id,
      groupName: group?.name,
    );
    final localRaw = group == null
        ? wire
        : MessagePayload.attachSender(wire, username);
    final msg = Message(
      peer: target,
      text: text,
      outgoing: true,
      time: DateTime.now(),
      kind: MessageKind.text,
      sender: username,
    );
    if (group == null) {
      await _encryptAndSend(target, wire, localRaw, msg);
      return;
    }
    final cacheKey = '$target|text|${_shortBytesHash(utf8.encode(text))}';
    final cached = _pendingGroupDeliveries[cacheKey] ?? _PendingGroupDelivery();
    _putPendingGroupDelivery(cacheKey, cached);
    try {
      await _encryptAndSend(
        target,
        wire,
        localRaw,
        msg,
        deliveredMembers: cached.delivered,
      );
      _pendingGroupDeliveries.remove(cacheKey);
    } on IdentityChangedException {
      rethrow;
    } catch (_) {
      if (cached.delivered.isEmpty) {
        _pendingGroupDeliveries.remove(cacheKey);
      }
      rethrow;
    }
  }

  /// 发送图片消息（支持单聊与群聊，群聊重试自动跳过已送达成员）。
  Future<void> sendImage(
    String target,
    Uint8List imageBytes, {
    String mime = 'image/jpeg',
    String? name,
  }) async {
    final group = groupOf(target);
    final wire = MessagePayload.encodeImage(
      bytes: imageBytes,
      mime: mime,
      name: name,
      groupId: group?.id,
      groupName: group?.name,
    );
    final localRaw = group == null
        ? wire
        : MessagePayload.attachSender(wire, username);
    final msg = Message(
      peer: target,
      text: appL10n.mediaPreviewImage,
      outgoing: true,
      time: DateTime.now(),
      kind: MessageKind.image,
      sender: username,
      imageBytes: imageBytes,
      imageMime: mime,
      imageName: name,
    );
    if (group == null) {
      await _encryptAndSend(target, wire, localRaw, msg);
      return;
    }
    final cacheKey =
        '$target|img|${imageBytes.length}|${_shortBytesHash(imageBytes)}';
    final cached = _pendingGroupDeliveries[cacheKey] ?? _PendingGroupDelivery();
    _putPendingGroupDelivery(cacheKey, cached);
    try {
      await _encryptAndSend(
        target,
        wire,
        localRaw,
        msg,
        deliveredMembers: cached.delivered,
      );
      _pendingGroupDeliveries.remove(cacheKey);
    } on IdentityChangedException {
      rethrow;
    } catch (_) {
      if (cached.delivered.isEmpty) {
        _pendingGroupDeliveries.remove(cacheKey);
      }
      rethrow;
    }
  }

  /// 发送视频消息（先在本地 AES-256-GCM-SIV 加密上传密文，再经 Signal 发送密钥与指针）。
  Future<void> sendVideo(
    String target,
    Uint8List videoBytes, {
    required String name,
    String mime = 'video/mp4',
  }) {
    return _sendEncryptedAttachment(
      target: target,
      bytes: videoBytes,
      isVideo: true,
      name: name,
      mime: mime,
    );
  }

  /// 发送通用文件消息（同样全链路端到端加密）。
  Future<void> sendFile(
    String target,
    Uint8List fileBytes, {
    required String name,
    String mime = 'application/octet-stream',
  }) {
    return _sendEncryptedAttachment(
      target: target,
      bytes: fileBytes,
      isVideo: false,
      name: name,
      mime: mime,
    );
  }

  /// 流式加密并发送视频/文件（v2 推荐路径：不把 50MB 大文件整块读入内存，且群发重试自动复用已上传密文与已送达记录）。
  Future<void> sendAttachmentFile(
    String target, {
    required String filePath,
    required bool isVideo,
    required String name,
    String mime = 'application/octet-stream',
  }) async {
    final generation = _sessionGeneration;
    await _ensureConnected();
    _checkSession(generation);
    final srcFile = File(filePath);
    final fileSize = await srcFile.length();
    if (fileSize <= 0) {
      throw Exception(appL10n.errFileEmptyCannotSend);
    }
    if (fileSize > MessagePayload.maxAttachmentBytes) {
      throw Exception(appL10n.errFileExceedsLimit);
    }

    final mtimeUs = (await srcFile.lastModified()).microsecondsSinceEpoch;
    final cacheKey = '$target|file|$filePath|$fileSize|$mtimeUs';
    final group = groupOf(target);
    var cached = _pendingGroupDeliveries[cacheKey];
    if (cached == null || cached.attId == null) {
      final encTmp = await TempPreviewCleaner.createTempFile(
        'up_${DateTime.now().microsecondsSinceEpoch}.bin',
      );
      try {
        final enc = await encryptAttachmentFileToTemp(
          inputPath: filePath,
          outputPath: encTmp.path,
        );
        _checkSession(generation);
        final api = _api;
        if (api == null) throw StateError(appL10n.errSessionLockedOrSwitched);
        final attId = await api.uploadAttachmentFile(
          encTmp,
          targetUsername: group == null ? target : null,
          targetGroupId: group?.id,
        );
        _checkSession(generation);
        cached = _PendingGroupDelivery(
          attId: attId,
          key: enc.keyBase64,
          nonce: enc.nonceBase64,
          size: fileSize,
          encVersion: enc.encVersion,
        );
        _putPendingGroupDelivery(cacheKey, cached);
      } finally {
        await TempPreviewCleaner.deleteFileQuietly(encTmp);
      }
    }

    _checkSession(generation);
    final wire = MessagePayload.encodeAttachment(
      isVideo: isVideo,
      attachmentId: cached.attId!,
      key: cached.key!,
      nonce: cached.nonce!,
      encVersion: cached.encVersion ?? 2,
      name: name,
      mime: mime,
      size: cached.size ?? fileSize,
      groupId: group?.id,
      groupName: group?.name,
    );
    final localRaw = group == null
        ? wire
        : MessagePayload.attachSender(wire, username);
    final msg = Message(
      peer: target,
      text: isVideo
          ? appL10n.mediaPreviewVideo(name)
          : appL10n.mediaPreviewFile(name),
      outgoing: true,
      time: DateTime.now(),
      kind: isVideo ? MessageKind.video : MessageKind.file,
      sender: username,
      imageMime: mime,
      imageName: name,
      attachmentId: cached.attId,
      attachmentKey: cached.key,
      attachmentNonce: cached.nonce,
      fileSize: cached.size,
    );
    try {
      await _encryptAndSend(
        target,
        wire,
        localRaw,
        msg,
        deliveredMembers: cached.delivered,
      );
      _pendingGroupDeliveries.remove(cacheKey);
    } on IdentityChangedException {
      rethrow;
    } catch (_) {
      // 群聊大附件已成功加密上传至服务端，故意保留群缓存以便弱网重试时复用已上传的 50MB 密文与已送达记录；
      // 单聊且尚未送达时可直接清理缓存。
      if (group == null && cached.delivered.isEmpty) {
        _pendingGroupDeliveries.remove(cacheKey);
      }
      rethrow;
    }
  }

  Future<void> _sendEncryptedAttachment({
    required String target,
    required Uint8List bytes,
    required bool isVideo,
    required String name,
    required String mime,
  }) async {
    final generation = _sessionGeneration;
    await _ensureConnected();
    _checkSession(generation);
    if (bytes.isEmpty) {
      throw Exception(appL10n.errFileEmptyCannotSend);
    }
    if (bytes.length > MessagePayload.maxAttachmentBytes) {
      throw Exception(appL10n.errFileExceedsLimit);
    }

    final api = _api;
    if (_disposed || _isLocked || api == null) {
      throw Exception(appL10n.errAppLocked);
    }
    final group = groupOf(target);
    final cacheKey =
        '$target|bytes|${isVideo ? "v" : "f"}|$name|${bytes.length}|${_shortBytesHash(bytes)}';
    var cached = group != null ? _pendingGroupDeliveries[cacheKey] : null;
    if (cached == null || cached.attId == null) {
      final enc = await encryptAttachmentBytesAsync(bytes);
      _checkSession(generation);
      final attId = await api.uploadAttachment(
        enc.ciphertext,
        targetUsername: group == null ? target : null,
        targetGroupId: group?.id,
      );
      _checkSession(generation);
      _attachmentCache.put(attId, bytes);
      cached = _PendingGroupDelivery(
        attId: attId,
        key: enc.keyBase64,
        nonce: enc.nonceBase64,
        size: bytes.length,
        encVersion: 1,
      );
      if (group != null) {
        _putPendingGroupDelivery(cacheKey, cached);
      }
    }
    _checkSession(generation);
    final wire = MessagePayload.encodeAttachment(
      isVideo: isVideo,
      attachmentId: cached.attId!,
      key: cached.key!,
      nonce: cached.nonce!,
      encVersion: cached.encVersion ?? 1,
      name: name,
      mime: mime,
      size: cached.size ?? bytes.length,
      groupId: group?.id,
      groupName: group?.name,
    );
    final localRaw = group == null
        ? wire
        : MessagePayload.attachSender(wire, username);
    final msg = Message(
      peer: target,
      text: isVideo
          ? appL10n.mediaPreviewVideo(name)
          : appL10n.mediaPreviewFile(name),
      outgoing: true,
      time: DateTime.now(),
      kind: isVideo ? MessageKind.video : MessageKind.file,
      sender: username,
      imageMime: mime,
      imageName: name,
      attachmentId: cached.attId,
      attachmentKey: cached.key,
      attachmentNonce: cached.nonce,
      fileSize: cached.size,
    );
    try {
      await _encryptAndSend(
        target,
        wire,
        localRaw,
        msg,
        deliveredMembers: group != null ? cached.delivered : null,
      );
      if (group != null) {
        _pendingGroupDeliveries.remove(cacheKey);
      }
    } on IdentityChangedException {
      rethrow;
    } catch (_) {
      if (group != null && cached.delivered.isEmpty) {
        _pendingGroupDeliveries.remove(cacheKey);
      }
      rethrow;
    }
  }

  Future<void> _encryptAndSend(
    String target,
    String wirePayload,
    String localRawForDb,
    Message localMsg, {
    Set<String>? deliveredMembers,
  }) async {
    await _ensureConnected();
    final startGen = _sessionGeneration;
    try {
      if (isGroupConversation(target)) {
        final gid = groupIdOf(target);
        // 发送群消息前先同步服务端最新成员列表，避免向已退群成员发送密文
        GroupInfo group;
        try {
          group = await _api!.getGroup(gid);
          if (_disposed || _isLocked || startGen != _sessionGeneration) {
            throw StateError(appL10n.errSessionLockedOrClosed);
          }
          if (!group.members.contains(username)) {
            _leftGroupIds.add(gid);
            await _purgeGroupLocally(gid);
            notifyListeners();
            throw Exception(appL10n.errNotInGroup);
          }
          _groups[gid] = group;
        } on ApiException catch (e) {
          if (_disposed || _isLocked || startGen != _sessionGeneration) {
            throw StateError(appL10n.errSessionLockedOrClosed);
          }
          if (e.statusCode == 403 || e.statusCode == 404) {
            _leftGroupIds.add(gid);
            await _purgeGroupLocally(gid);
            notifyListeners();
            throw Exception(appL10n.errNotInGroup);
          }
          rethrow;
        }
        final others = group.members.where((m) => m != username).toList();
        if (others.isEmpty) {
          throw Exception(appL10n.errGroupNoOtherMembers);
        }
        final failedPeers = <String>[];
        var sentCount = deliveredMembers?.length ?? 0;
        for (final member in others) {
          if (_disposed || _isLocked || startGen != _sessionGeneration) {
            throw StateError(appL10n.errSessionLockedOrClosed);
          }
          if (deliveredMembers != null && deliveredMembers.contains(member)) {
            continue;
          }
          try {
            await _sendToSinglePeer(member, wirePayload, groupId: gid);
            deliveredMembers?.add(member);
            sentCount++;
          } on IdentityChangedException {
            rethrow;
          } catch (e) {
            debugPrint('群消息发给 $member 失败: $e');
            failedPeers.add(member);
          }
        }
        if (_disposed || _isLocked || startGen != _sessionGeneration) {
          throw StateError(appL10n.errSessionLockedOrClosed);
        }
        final memberSep = AppLocaleController.instance.isChinese ? '、' : ', ';
        if (sentCount == 0) {
          throw Exception(
            appL10n.errGroupSendAllFailed(failedPeers.join(memberSep)),
          );
        }
        await _add(localMsg, rawForDb: localRawForDb);
        if (failedPeers.isNotEmpty &&
            !_disposed &&
            !_isLocked &&
            startGen == _sessionGeneration) {
          _addSystemNotice(
            target,
            appL10n.errGroupSendPartialFailed(failedPeers.join(memberSep)),
          );
        }
      } else {
        await _sendToSinglePeer(target, wirePayload);
        if (_disposed || _isLocked || startGen != _sessionGeneration) {
          throw StateError(appL10n.errSessionLockedOrClosed);
        }
        await _add(localMsg, rawForDb: localRawForDb);
      }
    } on IdentityChangedException catch (e) {
      // 记下待核对状态与对应公钥包，供 UI 弹窗核对与确认
      final crypto = _crypto;
      if (_disposed || _isLocked || crypto == null) rethrow;
      final rawIdentityPub = e.bundle['identity_pub'];
      if (rawIdentityPub is! String || rawIdentityPub.isEmpty) rethrow;
      final peerIdentity = PublicKey.deserialize(
        bytes: base64Decode(rawIdentityPub),
      );
      _pendingIdentityBundles[e.peer] = e.bundle;
      _pendingIdentityChange[e.peer] =
          await crypto.safetyNumberWithKey(e.peer, peerIdentity);
      if (!_disposed && !_isLocked) {
        notifyListeners();
      }
      rethrow;
    }
  }

  Future<void> _sendToSinglePeer(
    String to,
    String wirePayload, {
    String? groupId,
  }) async {
    final startGen = _sessionGeneration;
    final crypto = _crypto;
    final api = _api;
    if (_disposed || _isLocked || crypto == null || api == null) {
      throw Exception(appL10n.errAppLocked);
    }

    final hasSess = await crypto.hasSession(to);
    final lastChecked = _lastKeyChecked[to];
    final needKeyCheck = !hasSess ||
        lastChecked == null ||
        DateTime.now().difference(lastChecked) > _keyCheckTtl;

    if (needKeyCheck) {
      if (!hasSess) {
        final bundle = await api.fetchKeys(to);
        if (_disposed || _isLocked || startGen != _sessionGeneration) {
          throw Exception(appL10n.errAppLocked);
        }
        if (!await crypto.verifyIdentity(to, bundle)) {
          throw IdentityChangedException(to, bundle);
        }
        await crypto.establishSession(to, bundle);
      } else {
        // S-04: 已有会话时仅调用只读身份接口核验指纹，绝不消耗对方 OPK 池；
        // 若旧版服务端返回 null 或身份公钥变化，再拉取完整预钥包。
        final idInfo = await api.fetchIdentityOnly(to);
        if (_disposed || _isLocked || startGen != _sessionGeneration) {
          throw Exception(appL10n.errAppLocked);
        }
        if (idInfo != null) {
          if (!await crypto.verifyIdentity(to, idInfo)) {
            final fullBundle = await api.fetchKeys(to);
            if (_disposed || _isLocked || startGen != _sessionGeneration) {
              throw Exception(appL10n.errAppLocked);
            }
            throw IdentityChangedException(to, fullBundle);
          }
        }
      }
      _lastKeyChecked[to] = DateTime.now();
    }

    if (_disposed || _isLocked || startGen != _sessionGeneration) {
      throw Exception(appL10n.errAppLocked);
    }
    final b64 = await crypto.encrypt(to, wirePayload);
    final channel = _channel;
    if (_disposed ||
        _isLocked ||
        startGen != _sessionGeneration ||
        channel == null) {
      throw Exception(appL10n.errDisconnectedOrLocked);
    }

    final msgId = _genId();
    final sentCompleter = Completer<void>();
    _pendingSends[msgId] = sentCompleter;

    try {
      final frame = <String, dynamic>{
        'type': 'message',
        'to': to,
        'id': msgId,
        'ciphertext': b64,
      };
      if (groupId != null) {
        frame['group_id'] = groupId;
      }
      channel.sink.add(jsonEncode(frame));
      await sentCompleter.future.timeout(
        _sendAckTimeout,
        onTimeout: () {
          _pendingSends.remove(msgId);
          throw TimeoutException(appL10n.errServerNoResponse);
        },
      );
    } catch (e) {
      _pendingSends.remove(msgId);
      rethrow;
    }
  }

  /// 用户核对安全码后接受新身份钥并重建会话，同时通知服务端补发因未信任而暂留的离线密文。
  Future<void> acceptIdentityChange(String peer) async {
    final startGen = _sessionGeneration;
    final api = _api;
    final crypto = _crypto;
    if (_disposed || _isLocked || api == null || crypto == null) {
      throw Exception(appL10n.errAppLocked);
    }
    final bundle = _pendingIdentityBundles[peer] ?? await api.fetchKeys(peer);
    if (_disposed || _isLocked || startGen != _sessionGeneration) {
      throw Exception(appL10n.errAppLocked);
    }
    await crypto.acceptIdentityChange(peer, bundle);
    if (_disposed || _isLocked || startGen != _sessionGeneration) return;
    _pendingIdentityBundles.remove(peer);
    _pendingIdentityChange.remove(peer);
    _lastKeyChecked[peer] = DateTime.now();
    final channel = _channel;
    if (_connected && channel != null) {
      try {
        channel.sink.add(jsonEncode({'type': 'sync_pending'}));
      } catch (_) {}
    }
    notifyListeners();
  }

  /// 拒绝身份钥变化。
  void rejectIdentityChange(String peer) {
    _pendingIdentityBundles.remove(peer);
    _pendingIdentityChange.remove(peer);
    notifyListeners();
  }

  /// 某联系人的待核对安全码，无则 null。
  String? pendingSafetyNumber(String peer) => _pendingIdentityChange[peer];

  /// 手动添加联系人（会话列表用）。
  void addContact(String name) {
    if (!_contacts.contains(name)) {
      _contacts.insert(0, name);
      notifyListeners();
      if (!isGroupConversation(name) &&
          !_isLocked &&
          _serverFeatures.showOnline &&
          !_serverFeatures.showUsers) {
        unawaited(syncKnownPeersPresence().catchError((_) {}));
      }
    }
  }

  void _bumpContact(String peer) {
    final isNew = !_contacts.contains(peer);
    _contacts.remove(peer);
    _contacts.insert(0, peer);
    if (isNew &&
        !isGroupConversation(peer) &&
        !_isLocked &&
        _serverFeatures.showOnline &&
        !_serverFeatures.showUsers) {
      unawaited(syncKnownPeersPresence().catchError((_) {}));
    }
  }

  /// 仅供单元测试注入模拟的 WebSocket JSON 帧。
  @visibleForTesting
  void debugInjectWsFrame(String rawJson) {
    _handleIncoming(rawJson);
  }

  /// 与 [peer] 的安全码（60 位数字），需已建立会话（有对方身份钥）。
  Future<String> safetyNumber(String peer) async {
    final crypto = _crypto;
    if (_disposed || _isLocked || crypto == null) {
      throw Exception(appL10n.errAppLocked);
    }
    final peerIdentity = await crypto.identityStore.getIdentity(
      ProtocolAddress(name: peer, deviceId: 1),
    );
    if (peerIdentity == null) {
      throw Exception(appL10n.errNoSafetyNumberSession);
    }
    final fp = Fingerprint(
      iterations: 5200,
      version: 2,
      localIdentifier: Uint8List.fromList(utf8.encode(username)),
      localPublicKey: crypto.identity.publicKey,
      remoteIdentifier: Uint8List.fromList(utf8.encode(peer)),
      remotePublicKey: peerIdentity.serialize(),
    );
    return fp.displayString();
  }

  Future<void> _add(Message m, {String? rawForDb}) async {
    final db = _db;
    if (_disposed || _isLocked || db == null) return;
    final startGen = _sessionGeneration;
    final insertedId = await db.insertMessage(
      peer: m.peer,
      outgoing: m.outgoing,
      text: rawForDb ?? m.text,
    );
    if (_disposed || _isLocked || startGen != _sessionGeneration) return;
    final stored = Message(
      dbId: insertedId,
      peer: m.peer,
      text: m.text,
      outgoing: m.outgoing,
      time: m.time,
      kind: m.kind,
      sender: m.sender,
      imageBytes: m.imageBytes,
      imageMime: m.imageMime,
      imageName: m.imageName,
      attachmentId: m.attachmentId,
      attachmentKey: m.attachmentKey,
      attachmentNonce: m.attachmentNonce,
      fileSize: m.fileSize,
    );
    _conversations.putIfAbsent(m.peer, () => []).add(stored);
    _lastPreviews[m.peer] = _ConversationPreview(
      kind: stored.kind,
      text: stored.text,
      mediaName: stored.imageName,
      sender: stored.sender,
      outgoing: stored.outgoing,
      isGroup: isGroupConversation(m.peer),
    );
    _lastTimes[m.peer] = stored.time;
    final viewingThisChat = NotificationService.instance.isAppForeground &&
        NotificationService.instance.activeConversationId == m.peer;
    if (!stored.outgoing && !viewingThisChat) {
      _unreadCounts[m.peer] = (_unreadCounts[m.peer] ?? 0) + 1;
    }
    _bumpContact(m.peer);
    notifyListeners();
  }

  /// 启动时仅加载会话列表与每个联系人的最后一条摘要，避免把全部历史图片一次性读入内存。
  Future<void> _loadHistorySummary() async {
    final db = _db;
    if (_disposed || _isLocked || db == null) return;
    final startGen = _sessionGeneration;
    final peers = await db.getPeers();
    if (_disposed || _isLocked || startGen != _sessionGeneration) return;
    for (final peer in peers) {
      if (_disposed || _isLocked || startGen != _sessionGeneration) return;
      if (!_contacts.contains(peer)) _contacts.add(peer);
      final last = await db.loadLastMessage(peer);
      if (_disposed || _isLocked || startGen != _sessionGeneration) return;
      if (last != null) {
        final payload = MessagePayload.decode(last.text);
        if (payload.isGroup && !_groups.containsKey(payload.groupId!)) {
          _groups[payload.groupId!] = GroupInfo(
            id: payload.groupId!,
            name: payload.groupName ?? appL10n.chatDefaultGroupTitle,
            createdBy: '',
            members: [username],
          );
        }
        _lastPreviews[peer] = _ConversationPreview(
          kind: payload.kind,
          text: payload.text,
          mediaName: payload.imageName,
          sender: payload.sender,
          outgoing: last.outgoing,
          isGroup: isGroupConversation(peer),
        );
        _lastTimes[peer] = last.time;
      }
    }
  }

  /// 进入聊天页时按需加载最近一页历史消息。
  Future<void> ensureMessagesLoaded(String peer) async {
    final db = _db;
    if (_loadedPeers.contains(peer) || _disposed || _isLocked || db == null) {
      return;
    }
    final startGen = _sessionGeneration;
    _loadedPeers.add(peer);
    final stored = await db.loadMessages(peer, limit: _pageSize).catchError((Object error) {
      if (startGen == _sessionGeneration) _loadedPeers.remove(peer);
      throw error;
    });
    if (_disposed || _isLocked || startGen != _sessionGeneration) return;
    _hasMoreHistory[peer] = stored.length >= _pageSize;
    final loaded = stored
        .map((m) => Message.fromPayload(
              dbId: m.id,
              peer: m.peer,
              payload: MessagePayload.decode(m.text),
              outgoing: m.outgoing,
              time: m.time,
            ))
        .toList();
    // 合并加载前可能刚收到的内存新消息（去重）
    final existing = _conversations[peer] ?? const <Message>[];
    final loadedIds = loaded.map((e) => e.dbId).whereType<int>().toSet();
    final extra = existing
        .where((m) => m.dbId == null || !loadedIds.contains(m.dbId))
        .toList();
    _conversations[peer] = [...loaded, ...extra];
    notifyListeners();
  }

  /// 向上翻页加载更早的历史消息，返回是否还有更早消息。
  Future<bool> loadMoreMessages(String peer) async {
    final db = _db;
    if (_disposed || _isLocked || db == null) return false;
    final current = _conversations[peer];
    if (current == null || current.isEmpty) return false;
    final oldestId = current.map((m) => m.dbId).whereType<int>().fold<int?>(
          null,
          (minId, id) => minId == null || id < minId ? id : minId,
        );
    if (oldestId == null) return false;

    final startGen = _sessionGeneration;
    final older = await db.loadMessages(
      peer,
      limit: _pageSize,
      beforeId: oldestId,
    );
    if (_disposed || _isLocked || startGen != _sessionGeneration) return false;
    final prevHasMore = _hasMoreHistory[peer];
    final nextHasMore = older.length >= _pageSize;
    _hasMoreHistory[peer] = nextHasMore;
    var changed = prevHasMore != nextHasMore;
    if (older.isNotEmpty) {
      final decoded = older
          .map((m) => Message.fromPayload(
                dbId: m.id,
                peer: m.peer,
                payload: MessagePayload.decode(m.text),
                outgoing: m.outgoing,
                time: m.time,
              ))
          .toList();
      // H-2: 查询返回后重新读取最新内存列表并按 dbId 去重合并，防止丢弃加载期间新收发的消息
      final latest = _conversations[peer] ?? const <Message>[];
      final existingIds = latest.map((m) => m.dbId).whereType<int>().toSet();
      final prepended = decoded
          .where((m) => m.dbId == null || !existingIds.contains(m.dbId))
          .toList();
      if (prepended.isNotEmpty) {
        _conversations[peer] = [...prepended, ...latest];
        changed = true;
      }
    }
    if (changed) {
      notifyListeners();
    }
    return nextHasMore;
  }

  @override
  void notifyListeners() {
    if (_disposed) return;
    super.notifyListeners();
  }

  @override
  void dispose() {
    if (_disposed) return;
    _disposed = true;
    ScreenSecurity.setWatermarkSession(unlocked: false);
    if (!_autoLogin && _api != null) {
      unawaited(_api!.logout());
    }
    _api?.close();
    _heartbeatTimer?.cancel();
    _reconnectTimer?.cancel();
    _resumeProbeTimer?.cancel();
    _autoLockTimer?.cancel();
    _wsSub?.cancel();
    _channel?.sink.close();
    _db?.lock();
    _attachmentCache.clear();
    unawaited(TempPreviewCleaner.purgeAll());
    SignalStoreKeyRing.clearKey();
    _vaultSession?.lock();
    _vaultSession = null;
    for (final c in _pendingSends.values) {
      if (!c.isCompleted) {
        c.completeError(Exception(appL10n.errClientClosed));
      }
    }
    _pendingSends.clear();
    _lockedPendingMessages.clear();
    super.dispose();
  }

  String _genId() {
    final r = Random.secure();
    return '${DateTime.now().microsecondsSinceEpoch}-${r.nextInt(0xFFFFFF)}';
  }
}
