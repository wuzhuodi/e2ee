import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:libsignal/libsignal.dart';
import 'package:web_socket_channel/web_socket_channel.dart';

import 'api.dart';
import 'attachment_crypto.dart';
import 'crypto.dart';
import 'db.dart';
import 'message_payload.dart';
import 'notifications.dart';
import 'stores.dart';
import 'vault.dart';

/// 已持久化的服务端登录凭据（不含本地解密密钥，冷启动先据此进入解锁页）。
class SavedSessionInfo {
  const SavedSessionInfo({
    required this.base,
    required this.username,
    required this.token,
  });

  final String base;
  final String username;
  final String token;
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
    if (isImage) return '[图片]';
    if (isVideo) return '[视频] ${imageName ?? ''}';
    if (isFile) return '[文件] ${imageName ?? ''}';
    return text;
  }
}

/// 核心业务：登录、密钥、WebSocket、收发消息、会话管理。
///
/// 聊天记录持久化到本地加密库（SQLCipher），密钥存 flutter_secure_storage。
class ChatClient extends ChangeNotifier {
  ChatClient(this.base, this.username);

  final String base;
  final String username;

  static const _storage = FlutterSecureStorage();
  static const _tokenKey = 'session_token';
  static const _userKey = 'session_user';
  static const _baseKey = 'server_base';

  static const Duration _heartbeatInterval = Duration(seconds: 25);
  static const Duration _heartbeatTimeout = Duration(seconds: 60);
  static const Duration _resumeProbeTimeout = Duration(seconds: 3);
  static const Duration _sendAckTimeout = Duration(seconds: 10);
  static const Duration _keyCheckTtl = Duration(seconds: 60);
  static const int _pageSize = 50;

  Api? _api;
  CryptoSession? _crypto;
  WebSocketChannel? _channel;
  StreamSubscription<dynamic>? _wsSub;
  ChatDatabase? _db;
  VaultSession? _vaultSession;
  VaultPrefs _prefs = const VaultPrefs();

  Timer? _heartbeatTimer;
  Timer? _reconnectTimer;
  Timer? _resumeProbeTimer;
  Timer? _autoLockTimer;
  DateTime? _lastPongAt;
  DateTime? _pausedAt;
  Completer<void>? _authOkCompleter;
  int _reconnectAttempt = 0;
  bool _disposed = false;
  bool _isLocked = false;
  bool _reconnecting = false;
  bool _kickedByOtherDevice = false;
  bool _keysUploaded = false;

  final Map<String, List<Message>> _conversations = {};
  final Map<String, String> _lastPreviews = {};
  final Set<String> _loadedPeers = {};
  final Map<String, bool> _hasMoreHistory = {};
  final List<String> _contacts = [];
  final Map<String, GroupInfo> _groups = {};
  final Map<String, Uint8List> _attachmentCache = {};
  final Map<String, DateTime> _lastKeyChecked = {};
  final Map<String, Completer<void>> _pendingSends = {};
  /// 锁屏期间通过 WebSocket 收到的未解密密文包（不解密、不 ACK，仅弹隐私通知；解锁后立即补解密并 ACK）。
  final Map<String, Map<String, dynamic>> _lockedPendingMessages = {};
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
  bool get isLocked => _isLocked;
  VaultPrefs get prefs => _prefs;
  String? get error => _error;
  List<String> get contacts => List.unmodifiable(_contacts);
  List<Message> messagesOf(String peer) => _conversations[peer] ?? const [];
  bool hasMoreHistory(String peer) => _hasMoreHistory[peer] ?? false;

  GroupInfo? groupOf(String convId) {
    if (!isGroupConversation(convId)) return null;
    return _groups[groupIdOf(convId)];
  }

  String conversationTitle(String convId) {
    if (isGroupConversation(convId)) {
      return _groups[groupIdOf(convId)]?.name ?? '群聊';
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
    return _lastPreviews[peer] ?? '';
  }

  /// 读取本地保存的服务端会话（不打开加密库，冷启动先引导解锁）。
  static Future<SavedSessionInfo?> readSavedSession() async {
    final token = await _storage.read(key: _tokenKey);
    final username = await _storage.read(key: _userKey);
    final base = await _storage.read(key: _baseKey);
    if (token == null || username == null || base == null) return null;
    return SavedSessionInfo(base: base, username: username, token: token);
  }

  /// 仅向服务端认证并保存 token，随后由上层引导创建/解锁本地保险库。
  static Future<SavedSessionInfo> authenticateAndSave(
    String base,
    String username,
    String password,
  ) async {
    final api = await Api.login(base, username, password);
    await _storage.write(key: _tokenKey, value: api.token);
    await _storage.write(key: _userKey, value: username);
    await _storage.write(key: _baseKey, value: base);
    return SavedSessionInfo(base: base, username: username, token: api.token);
  }

  /// 以锁定态创建客户端（冷启动用）：不触碰本地密钥与数据库，仅保持 WebSocket 监听以在锁屏期间弹出无内容泄露的新消息通知。
  static Future<ChatClient> createLocked({
    required String base,
    required String username,
    required String token,
  }) async {
    final client = ChatClient(base, username);
    client._api = Api(base, token);
    client._isLocked = true;
    client._prefs = await VaultManager.instance.loadPrefs(username);
    NotificationService.instance.enabled = client._prefs.notificationsEnabled;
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
  }) async {
    final client = ChatClient(base, username);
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
    _api = api;
    _vaultSession = vaultSession;
    _isLocked = false;
    SignalStoreKeyRing.setKey(vaultSession.signalSubkey);
    await migrateUserSignalKeys(username);

    _prefs = await VaultManager.instance.loadPrefs(username);
    NotificationService.instance.enabled = _prefs.notificationsEnabled;
    unawaited(NotificationService.instance.init());

    _crypto = await CryptoSession.create(username);
    _db = await ChatDatabase.open(
      username,
      dbSubkey: vaultSession.dbSubkey,
      dbSubkeyHex: vaultSession.dbSubkeyHex,
    );
    await _loadHistorySummary();
    await _drainLockedPendingMessages();
    if (allowOffline) {
      // 本地解锁完成后立即进入主页，公钥同步与群组拉取在后台异步执行，避免网络不通时卡在解锁页
      unawaited(_syncInitialOnline());
      if (!_connected || _channel == null) {
        unawaited(_connectWs());
      }
    } else {
      await _syncKeys();
      unawaited(refreshGroups().catchError((Object e) {
        debugPrint('初始化刷新群组失败: $e');
      }));
      if (!_connected || _channel == null) {
        await _connectWs();
      }
    }
    notifyListeners();
  }

  Future<void> _drainLockedPendingMessages() async {
    if (_lockedPendingMessages.isEmpty || _isLocked) return;
    final pending = _lockedPendingMessages.values.toList();
    _lockedPendingMessages.clear();
    for (final msg in pending) {
      final from = msg['from'] as String?;
      final ct = msg['ciphertext'] as String?;
      if (from == null || ct == null) continue;
      await _decryptAndStore(from, ct, msg, suppressNotification: true);
    }
  }

  Future<void> _syncInitialOnline() async {
    try {
      await _syncKeys();
      await refreshGroups();
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        await clearSavedSession();
        _reconnecting = false;
        _error = '登录已过期，请重新登录';
        notifyListeners();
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
    await VaultManager.instance.savePrefs(username, next);
    notifyListeners();
  }

  /// 锁定客户端：关闭数据库连接并擦除内存密钥；
  /// 默认保持 WebSocket 连接存活（仅持服务端 token、无任何本地解密密钥），以便锁屏期间仍可收到无内容泄露的新消息通知。
  /// 登出、清除数据或销毁客户端时传 [disconnectWs] = true 彻底断开连接。
  Future<void> lock({bool disconnectWs = false}) async {
    if (_isLocked && _vaultSession == null && _db == null && !disconnectWs) {
      return;
    }
    _isLocked = true;
    _autoLockTimer?.cancel();

    if (disconnectWs) {
      _heartbeatTimer?.cancel();
      _reconnectTimer?.cancel();
      _resumeProbeTimer?.cancel();
      _connected = false;
      _reconnecting = false;
      _lockedPendingMessages.clear();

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
        c.completeError(Exception('应用已锁定'));
      }
    }
    _pendingSends.clear();

    final db = _db;
    _db = null;
    if (db != null) {
      try {
        await db.lock().timeout(const Duration(seconds: 2));
      } catch (_) {}
    }

    _crypto = null;
    _conversations.clear();
    _loadedPeers.clear();
    _hasMoreHistory.clear();
    _attachmentCache.clear();
    _lastKeyChecked.clear();

    SignalStoreKeyRing.clearKey();
    _vaultSession?.lock();
    _vaultSession = null;
    notifyListeners();
  }

  /// 从锁定态使用新解包出的 [VaultSession] 恢复运行。
  Future<void> unlockWithSession(VaultSession session) async {
    if (_disposed || _api == null) return;
    await _setupUnlocked(_api!, session, allowOffline: true);
  }

  /// App 进入后台/失焦时调用：标记后台态并按自动锁定超时调度锁屏。
  void onAppPaused() {
    if (_disposed) return;
    NotificationService.instance.isAppForeground = false;
    _pausedAt = DateTime.now();
    _autoLockTimer?.cancel();
    if (_isLocked) return;
    final secs = _prefs.autoLockSeconds;
    if (secs == 0) {
      unawaited(lock());
    } else if (secs > 0) {
      _autoLockTimer = Timer(Duration(seconds: secs), () {
        if (!_disposed && !_isLocked && !NotificationService.instance.isAppForeground) {
          unawaited(lock());
        }
      });
    }
  }

  /// App 回到前台时调用：
  /// 1. 若离开时长超过自动锁定超时，立即锁定；
  /// 2. 否则自动检测网络状态：未连接立即重连；看似已连接则发 ping 探活，3 秒无响应视为半开死连接并立即重连。
  Future<void> onAppResumed() async {
    if (_disposed) return;
    NotificationService.instance.isAppForeground = true;
    _autoLockTimer?.cancel();

    final pausedAt = _pausedAt;
    _pausedAt = null;
    if (!_isLocked && pausedAt != null && _prefs.autoLockSeconds >= 0) {
      final elapsed = DateTime.now().difference(pausedAt).inSeconds;
      if (elapsed >= _prefs.autoLockSeconds) {
        await lock();
      }
    }

    if (_kickedByOtherDevice) return;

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
      if (_disposed || _kickedByOtherDevice) return;
      if (!identical(_channel, activeCh)) return;
      final last = _lastPongAt;
      if (last == null || last.isBefore(probeSentAt)) {
        debugPrint('切回前台探活超时，判定为半开连接并自动重连');
        _reconnectAttempt = 0;
        _handleDisconnect(activeCh!);
      }
    });
  }

  Future<void> _syncKeys() async {
    if (_isLocked || _crypto == null || _api == null) return;
    final bundle = await _crypto!.generateBundle();
    await _api!.uploadKeys(bundle);
    _keysUploaded = true;
  }

  /// 登出：仅吊销服务端令牌、清理登录态并锁定擦除内存密钥；保留加密后的本地记录与密钥。
  Future<void> logout() async {
    final api = _api;
    if (api != null) {
      unawaited(api.logout());
    }
    await lock(disconnectWs: true);
    try {
      await clearSavedSession();
    } catch (e) {
      debugPrint('清理登录态失败: $e');
    }
  }

  /// 危险操作：彻底物理删除该用户的本地聊天数据库、保险库元数据、快捷解锁槽和全部 Signal 密钥。
  Future<void> wipeLocalData() async {
    final api = _api;
    if (api != null) {
      unawaited(api.logout());
    }
    await lock(disconnectWs: true);
    await ChatDatabase.deleteDatabaseFiles(username);
    await VaultManager.instance.wipeVault(username);
    await wipeUserKeys(username);
    try {
      await clearSavedSession();
    } catch (e) {
      debugPrint('清理登录态失败: $e');
    }
  }

  /// 清除保存的登录状态（登出）。
  static Future<void> clearSavedSession() async {
    await _storage.delete(key: _tokenKey);
    await _storage.delete(key: _userKey);
    await _storage.delete(key: _baseKey);
  }

  /// 立即触发重连（UI 手动重试、切回前台恢复或重新接管用）。
  Future<void> reconnectNow() async {
    if (_disposed || _connected) return;
    _reconnectTimer?.cancel();
    _resumeProbeTimer?.cancel();
    _reconnectAttempt = 0;
    _kickedByOtherDevice = false;
    _reconnecting = true;
    _error = null;
    notifyListeners();
    await _connectWs();
  }

  /// 发送前若未连接（且非被踢/锁定），自动尝试重连并短暂等待 auth_ok。
  Future<void> _ensureConnected() async {
    if (_isLocked) {
      throw Exception('应用已锁定，请先解锁');
    }
    if (_connected && _channel != null) return;
    if (_kickedByOtherDevice) {
      throw Exception('该账号已在其他设备登录，请先点击顶部横幅重新接管');
    }
    final waiter = Completer<void>();
    _authOkCompleter = waiter;
    await reconnectNow();
    if (_connected && _channel != null) return;
    try {
      await waiter.future.timeout(const Duration(seconds: 5));
    } catch (_) {
      if (!_connected || _channel == null) {
        throw Exception('当前未连接到服务器，自动重连未成功，请检查网络后重试');
      }
    }
  }

  Future<void> _connectWs() async {
    if (_disposed || _api == null) return;
    _reconnectTimer?.cancel();
    _heartbeatTimer?.cancel();
    _resumeProbeTimer?.cancel();
    await _wsSub?.cancel();
    _wsSub = null;
    try {
      await _channel?.sink.close();
    } catch (_) {}
    _channel = null;

    final wsBase = base.replaceFirst(RegExp(r'^http'), 'ws');
    try {
      // 不再把 token 放在 URL query 中，避免落入 Nginx / CDN 访问日志
      final channel = WebSocketChannel.connect(Uri.parse('$wsBase/ws'));
      _channel = channel;
      _lastPongAt = DateTime.now();

      _wsSub = channel.stream.listen(
        _handleIncoming,
        onDone: () => _handleDisconnect(channel),
        onError: (_) => _handleDisconnect(channel),
      );

      // 首帧鉴权
      channel.sink.add(jsonEncode({'type': 'auth', 'token': _api!.token}));
    } catch (e) {
      debugPrint('WebSocket 连接失败: $e');
      _connected = false;
      _scheduleReconnect();
      notifyListeners();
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
    for (final c in _pendingSends.values) {
      if (!c.isCompleted) {
        c.completeError(Exception('连接已断开，请重试'));
      }
    }
    _pendingSends.clear();

    if (!_disposed) {
      if (closeCode == 4000) {
        _kickedByOtherDevice = true;
        _reconnecting = false;
        _error = '账号已在其他设备登录';
      } else if (closeCode == 4401) {
        _reconnecting = false;
        _error = '登录已过期，请重新登录';
      } else {
        _scheduleReconnect();
      }
    }
    notifyListeners();
  }

  void _scheduleReconnect() {
    if (_disposed) return;
    _reconnectTimer?.cancel();
    _reconnecting = true;
    final delaySec = min(30, 1 << min(_reconnectAttempt + 1, 5));
    _reconnectAttempt++;
    _reconnectTimer = Timer(Duration(seconds: delaySec), () async {
      if (_disposed || _connected) return;
      if (!_isLocked && !_keysUploaded) {
        try {
          await _syncKeys();
        } on ApiException catch (e) {
          if (e.isUnauthorized) {
            _reconnecting = false;
            _error = '登录已过期，请重新登录';
            notifyListeners();
            return;
          }
        } catch (_) {}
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
      _reconnectAttempt = 0;
      _error = null;
      _startHeartbeat();
      final waiter = _authOkCompleter;
      _authOkCompleter = null;
      if (waiter != null && !waiter.isCompleted) {
        waiter.complete();
      }
      if (!_isLocked) {
        unawaited(_syncKeys().catchError((Object e) {
          debugPrint('重连后同步公钥失败: $e');
        }));
        unawaited(refreshGroups().catchError((Object e) {
          debugPrint('重连后刷新群组失败: $e');
        }));
      }
      notifyListeners();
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
      final id = msg['id'] as String?;
      final detail = msg['detail']?.toString() ?? '服务端错误';
      if (id != null) {
        final c = _pendingSends.remove(id);
        if (c != null && !c.isCompleted) c.completeError(Exception(detail));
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
      if (_isLocked) {
        // 锁定态：不解密、不 ACK，仅记录待解锁后处理，并弹出无发送者/无内容的隐私通知
        final msgKey = msg['id']?.toString() ?? _genId();
        final isNew = !_lockedPendingMessages.containsKey(msgKey);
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
      _decryptAndStore(
        msg['from'] as String,
        msg['ciphertext'] as String,
        msg,
      );
    }
  }

  void _sendAck(dynamic msgId) {
    if (msgId == null || !_connected) return;
    try {
      _channel?.sink.add(jsonEncode({'type': 'ack', 'ids': [msgId]}));
    } catch (_) {}
  }

  Future<void> _decryptAndStore(
    String from,
    String ciphertext,
    Map<String, dynamic> raw, {
    bool suppressNotification = false,
  }) async {
    if (_isLocked || _crypto == null) return;
    try {
      final plaintext = await _crypto!.decrypt(from, ciphertext);
      final payload = MessagePayload.decode(plaintext);
      if (payload.isGroup) {
        final gid = payload.groupId!;
        final convId = 'group:$gid';
        if (!_groups.containsKey(gid)) {
          _groups[gid] = GroupInfo(
            id: gid,
            name: payload.groupName ?? '群聊',
            createdBy: '',
            members: [from, username],
          );
          unawaited(_fetchGroupQuietly(gid));
        }
        final dbRaw = MessagePayload.attachSender(plaintext, from);
        final incomingMsg = Message.fromPayload(
          peer: convId,
          payload: payload,
          outgoing: false,
          time: DateTime.now(),
          senderOverride: from,
        );
        await _add(incomingMsg, rawForDb: dbRaw);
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
        await _add(incomingMsg, rawForDb: plaintext);
        if (!suppressNotification) {
          unawaited(
            NotificationService.instance.showMessageNotification(
              conversationId: from,
            ),
          );
        }
      }
      // 统一 ACK，通知服务端删除已落盘密文
      _sendAck(raw['id']);
      // 若一次性预钥被消费，后台补充上传新预钥
      unawaited(_replenishPreKeyIfNeeded());
    } on LibSignalException catch (e) {
      debugPrint('解密失败 code=${e.code}: ${e.message}');
      if (e.code == LibSignalErrorCode.duplicatedMessage) {
        // 重复投递的消息：忽略并 ACK，不破坏现有会话
        _sendAck(raw['id']);
        return;
      }
      if (e.code == LibSignalErrorCode.untrustedIdentity) {
        // 对方身份钥变了：重置旧会话，拉取服务端最新公钥包比对
        await _crypto!.resetSession(from);
        final hasNewServerKey = await _preparePendingIdentityChange(from);
        if (hasNewServerKey) {
          _addSystemNotice(from, '⚠ 对方安全码已变更，会话已重置。请核对安全码后重新建立连接。');
        } else {
          _addSystemNotice(
            from,
            '⚠ 对方消息的身份钥与服务器当前公钥不一致（可能是对方切换设备后尚未同步公钥），请让对方重新登录后再试。',
          );
        }
        _sendAck(raw['id']);
      } else if (e.code == LibSignalErrorCode.invalidSession ||
          e.code == LibSignalErrorCode.sessionNotFound) {
        await _crypto!.resetSession(from);
        _addSystemNotice(from, '⚠ 收到无法解密的消息（${e.code}），会话已重置，请让对方重发。');
        _sendAck(raw['id']);
      } else {
        _addSystemNotice(from, '⚠ 收到无法解密的消息（${e.code}），请让对方重发。');
        _sendAck(raw['id']);
      }
    } catch (e) {
      debugPrint('解密异常: $e');
      _addSystemNotice(from, '⚠ 消息解密异常，无法显示。');
      _sendAck(raw['id']);
    }
  }

  Future<void> _replenishPreKeyIfNeeded() async {
    if (_disposed || _api == null || _crypto == null) return;
    try {
      final before = await _crypto!.identityStore.loadBundleMeta();
      final after = await _crypto!.generateBundle();
      if (before == null || before['prekey_id'] != after['prekey_id']) {
        await _api!.uploadKeys(after);
      }
    } catch (e) {
      debugPrint('补充预钥失败: $e');
    }
  }

  /// 拉取对方公钥包；若服务端公钥确实与本地已存的不同，则记录待核对状态并返回 true；
  /// 若服务端仍是旧公钥（对方新设备未同步公钥），返回 false 避免无限核对旧钥。
  Future<bool> _preparePendingIdentityChange(String peer) async {
    try {
      final bundle = await _api!.fetchKeys(peer);
      if (await _crypto!.verifyIdentity(peer, bundle)) {
        return false;
      }
      final peerIdentity = PublicKey.deserialize(
        bytes: base64Decode(bundle['identity_pub'] as String),
      );
      _pendingIdentityBundles[peer] = bundle;
      _pendingIdentityChange[peer] =
          await _crypto!.safetyNumberWithKey(peer, peerIdentity);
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
    _lastPreviews[peer] = text;
    _bumpContact(peer);
    notifyListeners();
  }

  /// 刷新当前用户所在的群组列表。
  Future<void> refreshGroups() async {
    if (_disposed || _api == null) return;
    final list = await _api!.listGroups();
    for (final g in list) {
      _groups[g.id] = g;
      if (!_contacts.contains(g.conversationId)) {
        _contacts.add(g.conversationId);
      }
    }
    notifyListeners();
  }

  Future<void> _fetchGroupQuietly(String groupId) async {
    if (_disposed || _api == null) return;
    try {
      final g = await _api!.getGroup(groupId);
      _groups[g.id] = g;
      if (!_contacts.contains(g.conversationId)) {
        _contacts.insert(0, g.conversationId);
      }
      notifyListeners();
    } catch (e) {
      debugPrint('拉取群组信息失败($groupId): $e');
    }
  }

  /// 创建新群组。
  Future<GroupInfo> createGroup(String name, List<String> members) async {
    final g = await _api!.createGroup(name, members);
    _groups[g.id] = g;
    _bumpContact(g.conversationId);
    notifyListeners();
    return g;
  }

  /// 邀请新成员加入群组。
  Future<GroupInfo> addGroupMember(String groupId, String memberUsername) async {
    final g = await _api!.addGroupMember(groupId, memberUsername);
    _groups[g.id] = g;
    notifyListeners();
    return g;
  }

  /// 退出群组并从会话列表移除。
  Future<void> leaveGroup(String groupId) async {
    await _api!.leaveGroup(groupId);
    final convId = 'group:$groupId';
    _groups.remove(groupId);
    _contacts.remove(convId);
    _conversations.remove(convId);
    notifyListeners();
  }

  /// 下载并端到端解密视频/文件附件（带内存缓存）。
  Future<Uint8List> downloadAndDecryptAttachment(Message msg) async {
    final attId = msg.attachmentId;
    final key = msg.attachmentKey;
    final nonce = msg.attachmentNonce;
    if (attId == null || key == null || nonce == null) {
      throw Exception('附件元信息缺失');
    }
    final cached = _attachmentCache[attId];
    if (cached != null) return cached;

    final ciphertext = await _api!.downloadAttachment(attId);
    final plaintext = decryptAttachmentBytes(
      ciphertext: ciphertext,
      keyBase64: key,
      nonceBase64: nonce,
    );
    if (plaintext.length <= 20 * 1024 * 1024) {
      _attachmentCache[attId] = plaintext;
    }
    return plaintext;
  }

  /// 发送文本消息（支持单聊与群聊）。
  Future<void> send(String target, String text) {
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
    return _encryptAndSend(target, wire, localRaw, msg);
  }

  /// 发送图片消息（支持单聊与群聊）。
  Future<void> sendImage(
    String target,
    Uint8List imageBytes, {
    String mime = 'image/jpeg',
    String? name,
  }) {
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
      text: '[图片]',
      outgoing: true,
      time: DateTime.now(),
      kind: MessageKind.image,
      sender: username,
      imageBytes: imageBytes,
      imageMime: mime,
      imageName: name,
    );
    return _encryptAndSend(target, wire, localRaw, msg);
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

  Future<void> _sendEncryptedAttachment({
    required String target,
    required Uint8List bytes,
    required bool isVideo,
    required String name,
    required String mime,
  }) async {
    await _ensureConnected();
    if (bytes.isEmpty) {
      throw Exception('文件为空，无法发送');
    }
    if (bytes.length > MessagePayload.maxAttachmentBytes) {
      throw Exception('文件超过 50 MB 限制');
    }

    final enc = encryptAttachmentBytes(bytes);
    final attId = await _api!.uploadAttachment(enc.ciphertext);
    if (bytes.length <= 20 * 1024 * 1024) {
      _attachmentCache[attId] = bytes;
    }

    final group = groupOf(target);
    final wire = MessagePayload.encodeAttachment(
      isVideo: isVideo,
      attachmentId: attId,
      key: enc.keyBase64,
      nonce: enc.nonceBase64,
      name: name,
      mime: mime,
      size: bytes.length,
      groupId: group?.id,
      groupName: group?.name,
    );
    final localRaw = group == null
        ? wire
        : MessagePayload.attachSender(wire, username);
    final msg = Message(
      peer: target,
      text: isVideo ? '[视频] $name' : '[文件] $name',
      outgoing: true,
      time: DateTime.now(),
      kind: isVideo ? MessageKind.video : MessageKind.file,
      sender: username,
      imageMime: mime,
      imageName: name,
      attachmentId: attId,
      attachmentKey: enc.keyBase64,
      attachmentNonce: enc.nonceBase64,
      fileSize: bytes.length,
    );
    await _encryptAndSend(target, wire, localRaw, msg);
  }

  Future<void> _encryptAndSend(
    String target,
    String wirePayload,
    String localRawForDb,
    Message localMsg,
  ) async {
    await _ensureConnected();
    try {
      if (isGroupConversation(target)) {
        final gid = groupIdOf(target);
        var group = _groups[gid];
        if (group == null) {
          group = await _api!.getGroup(gid);
          _groups[gid] = group;
        }
        final others = group.members.where((m) => m != username).toList();
        if (others.isEmpty) {
          throw Exception('群内没有其他成员');
        }
        final failedPeers = <String>[];
        var sentCount = 0;
        for (final member in others) {
          try {
            await _sendToSinglePeer(member, wirePayload);
            sentCount++;
          } on IdentityChangedException {
            rethrow;
          } catch (e) {
            debugPrint('群消息发给 $member 失败: $e');
            failedPeers.add(member);
          }
        }
        if (sentCount == 0) {
          throw Exception(
            '群内所有成员均发送失败（可能尚未登录初始化密钥）: ${failedPeers.join(", ")}',
          );
        }
        await _add(localMsg, rawForDb: localRawForDb);
        if (failedPeers.isNotEmpty) {
          _addSystemNotice(
            target,
            '⚠ 以下成员暂未初始化密钥，本次未送达: ${failedPeers.join(", ")}',
          );
        }
      } else {
        await _sendToSinglePeer(target, wirePayload);
        await _add(localMsg, rawForDb: localRawForDb);
      }
    } on IdentityChangedException catch (e) {
      // 记下待核对状态与对应公钥包，供 UI 弹窗核对与确认
      final peerIdentity = PublicKey.deserialize(
        bytes: base64Decode(e.bundle['identity_pub'] as String),
      );
      _pendingIdentityBundles[e.peer] = e.bundle;
      _pendingIdentityChange[e.peer] =
          await _crypto!.safetyNumberWithKey(e.peer, peerIdentity);
      notifyListeners();
      rethrow;
    }
  }

  Future<void> _sendToSinglePeer(String to, String wirePayload) async {
    final hasSess = await _crypto!.hasSession(to);
    final lastChecked = _lastKeyChecked[to];
    final needKeyCheck = !hasSess ||
        lastChecked == null ||
        DateTime.now().difference(lastChecked) > _keyCheckTtl;

    if (needKeyCheck) {
      final bundle = await _api!.fetchKeys(to);
      if (!await _crypto!.verifyIdentity(to, bundle)) {
        throw IdentityChangedException(to, bundle);
      }
      if (!hasSess) {
        await _crypto!.establishSession(to, bundle);
      }
      _lastKeyChecked[to] = DateTime.now();
    }

    final b64 = await _crypto!.encrypt(to, wirePayload);
    final msgId = _genId();
    final sentCompleter = Completer<void>();
    _pendingSends[msgId] = sentCompleter;

    try {
      _channel!.sink.add(jsonEncode({
        'type': 'message',
        'to': to,
        'id': msgId,
        'ciphertext': b64,
      }));
      await sentCompleter.future.timeout(
        _sendAckTimeout,
        onTimeout: () {
          _pendingSends.remove(msgId);
          throw TimeoutException('服务器未响应，请检查网络');
        },
      );
    } catch (e) {
      _pendingSends.remove(msgId);
      rethrow;
    }
  }

  /// 用户核对安全码后接受新身份钥并重建会话。
  Future<void> acceptIdentityChange(String peer) async {
    final bundle = _pendingIdentityBundles[peer] ?? await _api!.fetchKeys(peer);
    await _crypto!.acceptIdentityChange(peer, bundle);
    _pendingIdentityBundles.remove(peer);
    _pendingIdentityChange.remove(peer);
    _lastKeyChecked[peer] = DateTime.now();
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
    }
  }

  void _bumpContact(String peer) {
    _contacts.remove(peer);
    _contacts.insert(0, peer);
  }

  /// 与 [peer] 的安全码（60 位数字），需已建立会话（有对方身份钥）。
  Future<String> safetyNumber(String peer) async {
    final crypto = _crypto!;
    final peerIdentity = await crypto.identityStore.getIdentity(
      ProtocolAddress(name: peer, deviceId: 1),
    );
    if (peerIdentity == null) {
      throw Exception('尚未与该联系人建立会话，无法计算安全码');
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
    final insertedId = await _db?.insertMessage(
      peer: m.peer,
      outgoing: m.outgoing,
      text: rawForDb ?? m.text,
    );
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
    _lastPreviews[m.peer] =
        (isGroupConversation(m.peer) && !stored.outgoing && stored.sender != null)
            ? '${stored.sender}: ${stored.previewText}'
            : stored.previewText;
    _bumpContact(m.peer);
    notifyListeners();
  }

  /// 启动时仅加载会话列表与每个联系人的最后一条摘要，避免把全部历史图片一次性读入内存。
  Future<void> _loadHistorySummary() async {
    final peers = await _db!.getPeers();
    for (final peer in peers) {
      if (!_contacts.contains(peer)) _contacts.add(peer);
      final last = await _db!.loadLastMessage(peer);
      if (last != null) {
        final payload = MessagePayload.decode(last.text);
        if (payload.isGroup && !_groups.containsKey(payload.groupId!)) {
          _groups[payload.groupId!] = GroupInfo(
            id: payload.groupId!,
            name: payload.groupName ?? '群聊',
            createdBy: '',
            members: [username],
          );
        }
        final preview = payload.isImage
            ? '[图片]'
            : payload.isVideo
                ? '[视频] ${payload.imageName ?? ''}'
                : payload.isFile
                    ? '[文件] ${payload.imageName ?? ''}'
                    : payload.text;
        _lastPreviews[peer] =
            (isGroupConversation(peer) && !last.outgoing && payload.sender != null)
                ? '${payload.sender}: $preview'
                : preview;
      }
    }
  }

  /// 进入聊天页时按需加载最近一页历史消息。
  Future<void> ensureMessagesLoaded(String peer) async {
    if (_loadedPeers.contains(peer) || _db == null) return;
    _loadedPeers.add(peer);
    final stored = await _db!.loadMessages(peer, limit: _pageSize);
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
    if (_db == null) return false;
    final current = _conversations[peer];
    if (current == null || current.isEmpty) return false;
    final oldestId = current.map((m) => m.dbId).whereType<int>().fold<int?>(
          null,
          (minId, id) => minId == null || id < minId ? id : minId,
        );
    if (oldestId == null) return false;

    final older = await _db!.loadMessages(
      peer,
      limit: _pageSize,
      beforeId: oldestId,
    );
    _hasMoreHistory[peer] = older.length >= _pageSize;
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
      _conversations[peer] = [...decoded, ...current];
      notifyListeners();
    }
    return _hasMoreHistory[peer] ?? false;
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
    _heartbeatTimer?.cancel();
    _reconnectTimer?.cancel();
    _resumeProbeTimer?.cancel();
    _autoLockTimer?.cancel();
    _wsSub?.cancel();
    _channel?.sink.close();
    _db?.lock();
    SignalStoreKeyRing.clearKey();
    _vaultSession?.lock();
    _vaultSession = null;
    for (final c in _pendingSends.values) {
      if (!c.isCompleted) {
        c.completeError(Exception('客户端已关闭'));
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
