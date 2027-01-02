import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import 'app_info.dart';
import 'l10n/app_locale.dart';
import 'message_payload.dart';

/// 服务器管理员配置的功能开关（各项独立控制）。
class ServerFeatures {
  const ServerFeatures({
    this.showUsers = false,
    this.showOnline = false,
    this.forcePreventScreenshot = false,
    this.forcePreventScreenRecording = false,
  });

  factory ServerFeatures.fromJson(Map<String, dynamic> j) {
    final legacy = j['force_screen_security'] == true;
    final forceSs = j.containsKey('force_prevent_screenshot')
        ? j['force_prevent_screenshot'] == true
        : legacy;
    final forceSr = j.containsKey('force_prevent_screen_recording')
        ? j['force_prevent_screen_recording'] == true
        : legacy;
    return ServerFeatures(
      showUsers: j['show_users'] == true,
      showOnline: j['show_online'] == true,
      forcePreventScreenshot: forceSs,
      forcePreventScreenRecording: forceSr,
    );
  }

  final bool showUsers;
  final bool showOnline;
  final bool forcePreventScreenshot;
  final bool forcePreventScreenRecording;

  bool get forceScreenSecurity =>
      forcePreventScreenshot && forcePreventScreenRecording;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ServerFeatures &&
          other.showUsers == showUsers &&
          other.showOnline == showOnline &&
          other.forcePreventScreenshot == forcePreventScreenshot &&
          other.forcePreventScreenRecording == forcePreventScreenRecording;

  @override
  int get hashCode => Object.hash(
    showUsers,
    showOnline,
    forcePreventScreenshot,
    forcePreventScreenRecording,
  );
}

/// 服务器成员条目（当管理员关闭「显示在线状态」时 [online] 为 null）。
class ServerUser {
  const ServerUser({required this.username, this.online});

  factory ServerUser.fromJson(Map<String, dynamic> j) {
    final rawOnline = j['online'];
    return ServerUser(
      username: j['username'] as String,
      online: rawOnline is bool ? rawOnline : null,
    );
  }

  final String username;
  final bool? online;

  ServerUser copyWith({bool? online, bool clearOnline = false}) {
    return ServerUser(
      username: username,
      online: clearOnline ? null : (online ?? this.online),
    );
  }
}

/// 群组信息（仅包含成员列表与群名元数据）。
class GroupInfo {
  const GroupInfo({
    required this.id,
    required this.name,
    required this.createdBy,
    required this.members,
  });

  factory GroupInfo.fromJson(Map<String, dynamic> j) {
    return GroupInfo(
      id: j['id'] as String,
      name: j['name'] as String,
      createdBy: j['created_by'] as String? ?? '',
      members: (j['members'] as List<dynamic>).cast<String>(),
    );
  }

  final String id;
  final String name;
  final String createdBy;
  final List<String> members;

  String get conversationId => 'group:$id';
}

/// HTTP 接口异常，携带状态码与服务端返回的 detail，以便区分认证失效（401）并展示友好提示。
class ApiException implements Exception {
  ApiException(this.statusCode, this.message, {this.serverDetail});

  final int statusCode;
  final String message;
  final String? serverDetail;

  bool get isUnauthorized => statusCode == 401;

  static ApiException fromResponse(
    int statusCode,
    String fallbackTitle,
    String body,
  ) {
    String? detail;
    try {
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) {
        final d = decoded['detail'];
        if (d is String && d.trim().isNotEmpty) {
          detail = d.trim();
        }
      }
    } catch (_) {}
    return ApiException(
      statusCode,
      '$fallbackTitle HTTP $statusCode: $body',
      serverDetail: detail,
    );
  }

  @override
  String toString() => serverDetail ?? message;
}

/// 服务端 HTTP 客户端：登录、登出、公钥包上传/获取。
class Api {
  Api(String base, this.token) : base = serverBase(base);

  final String base;
  final String token;
  Uri get socketUri => Uri.parse('$base/ws').replace(scheme: 'wss');

  static const Duration _timeout = Duration(seconds: 15);
  static const Duration _attachmentTimeout = Duration(seconds: 120);
  static final RegExp _safeAttachmentIdRe = RegExp(r'^[0-9a-f]{32}$');
  static const List<String> clientCapabilities = [];

  static Map<String, String> get clientHeaders => {
    'X-E2EE-Client-Version': kAppVersion,
    'X-E2EE-Client-Caps': clientCapabilities.join(','),
  };

  /// 校验对端传来的附件 ID（严格 32 位小写十六进制，防止 URL 路径穿越或 SSRF）。
  static String validateAttachmentId(String attachmentId) {
    final trimmed = attachmentId.trim();
    if (!_safeAttachmentIdRe.hasMatch(trimmed)) {
      throw FormatException(appL10n.errInvalidAttachmentId);
    }
    return trimmed;
  }

  /// 安全截取短 ID，避免长度不足 8 时抛出 RangeError。
  static String safeShortId(String id, {int maxLen = 8}) {
    if (id.length <= maxLen) return id;
    return id.substring(0, maxLen);
  }

  /// Normalize once so API, WebSocket and account storage use the same URL.
  /// 未填写协议前缀时（如 `chat.example.com`）默认补全 `https://`；
  /// 显式填写 `http://`、`ws://` 等非 HTTPS 协议仍会被拒绝。
  static String serverBase(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty ||
        trimmed.startsWith('://') ||
        trimmed.startsWith('//') ||
        RegExp(r'[\s\\]').hasMatch(trimmed)) {
      throw FormatException(appL10n.errInvalidServerUrl);
    }
    final hasScheme = RegExp(r'^[a-zA-Z][a-zA-Z0-9+.-]*://').hasMatch(trimmed);
    final candidate = hasScheme ? trimmed : 'https://$trimmed';
    final uri = Uri.tryParse(candidate);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.authority.contains('@') ||
        uri.hasQuery ||
        uri.hasFragment ||
        uri.port < 1 ||
        uri.port > 65535) {
      throw FormatException(appL10n.errInvalidServerUrl);
    }
    return uri.toString().replaceFirst(RegExp(r'/+$'), '');
  }

  http.Client? _sharedClient;
  static http.Client _newClient() => _DirectClient(http.Client());

  http.Client get _client => _sharedClient ??= _newClient();

  /// 前台恢复或网络切换时调用：主动关闭旧连接池，避免 iOS/Android 切后台后复用陈旧连接卡死。
  void resetHttpClient() {
    _sharedClient?.close();
    _sharedClient = null;
  }

  void close() => resetHttpClient();

  static Future<T> _runWithOneShotClient<T>(
    Future<T> Function(http.Client client) fn,
    String targetUrl,
    Duration timeout,
  ) async {
    final client = _newClient();
    try {
      return await fn(client).timeout(
        timeout,
        onTimeout: () => throw TimeoutException(appL10n.errTimeout, timeout),
      );
    } finally {
      client.close();
    }
  }

  Future<T> _runWithClient<T>(
    Future<T> Function(http.Client client) fn,
    String targetUrl,
    Duration timeout,
  ) async {
    return fn(_client).timeout(
      timeout,
      onTimeout: () => throw TimeoutException(appL10n.errTimeout, timeout),
    );
  }

  static Future<Api> login(
    String base,
    String username,
    String password,
  ) async {
    base = serverBase(base);
    final url = '$base/api/login';
    final resp = await _runWithOneShotClient(
      (c) => c.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json', ...clientHeaders},
        body: jsonEncode({
          'username': username,
          'password': password,
          'client_version': kAppVersion,
          'client_caps': clientCapabilities,
        }),
      ),
      url,
      _timeout,
    );
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(
        resp.statusCode,
        appL10n.errApiLoginFailed,
        resp.body,
      );
    }
    final token = jsonDecode(resp.body)['token'] as String;
    return Api(base, token);
  }

  Map<String, String> get _auth => {
    'Authorization': 'Bearer $token',
    ...clientHeaders,
  };

  Future<void> logout() async {
    try {
      final url = '$base/api/logout';
      final headers = _auth;
      // 使用独立一次性 HTTP 客户端，确保 ChatClient.dispose() 立即 close() 时不中断登出吊销请求
      await _runWithOneShotClient(
        (c) => c.post(Uri.parse(url), headers: headers),
        url,
        const Duration(seconds: 3),
      );
    } catch (_) {
      // 登出吊销尽力而为，不阻断本地清理
    }
  }

  Future<void> uploadKeys(Map<String, dynamic> bundle) async {
    final url = '$base/api/keys';
    final resp = await _runWithClient(
      (c) => c.post(
        Uri.parse(url),
        headers: {..._auth, 'Content-Type': 'application/json'},
        body: jsonEncode(bundle),
      ),
      url,
      _timeout,
    );
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(
        resp.statusCode,
        appL10n.errApiUploadKeysFailed,
        resp.body,
      );
    }
  }

  Future<Map<String, dynamic>> fetchKeys(
    String username, {
    bool allowEmptyOpk = true,
  }) async {
    final encodedUser = Uri.encodeComponent(username);
    final url = allowEmptyOpk
        ? '$base/api/keys/$encodedUser?v=2'
        : '$base/api/keys/$encodedUser';
    final resp = await _runWithClient(
      (c) => c.get(Uri.parse(url), headers: _auth),
      url,
      _timeout,
    );
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(
        resp.statusCode,
        appL10n.errApiFetchKeysFailed,
        resp.body,
      );
    }
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  /// 只读检查对方身份公钥与能力声明，绝不消耗对方的一次性预钥（兼容旧版服务端 404 返回 null）。
  Future<Map<String, dynamic>?> fetchIdentityOnly(String username) async {
    final encodedUser = Uri.encodeComponent(username);
    final url = '$base/api/keys/$encodedUser/identity';
    final resp = await _runWithClient(
      (c) => c.get(Uri.parse(url), headers: _auth),
      url,
      _timeout,
    );
    if (resp.statusCode == 404) return null;
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(
        resp.statusCode,
        appL10n.errApiCheckIdentityFailed,
        resp.body,
      );
    }
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  /// 查询当前账号在服务端剩余的一次性预钥数量（兼容旧版服务端 404）。
  Future<({int ecPrekeyCount, int kyberPrekeyCount})?> getPreKeyCount() async {
    final url = '$base/api/keys-count';
    final resp = await _runWithClient(
      (c) => c.get(Uri.parse(url), headers: _auth),
      url,
      _timeout,
    );
    if (resp.statusCode == 404) return null;
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(
        resp.statusCode,
        appL10n.errApiPreKeyCountFailed,
        resp.body,
      );
    }
    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    final ec =
        (body['opk_remaining'] as int?) ??
        (body['ec_prekey_count'] as int?) ??
        0;
    final kyber =
        (body['kyber_opk_remaining'] as int?) ??
        (body['kyber_prekey_count'] as int?) ??
        0;
    return (ecPrekeyCount: ec, kyberPrekeyCount: kyber);
  }

  /// 上传客户端已加密的附件密文（内存态，兼容 v1），返回服务端分配的 attachment_id。
  Future<String> uploadAttachment(
    Uint8List ciphertext, {
    String? targetUsername,
    String? targetGroupId,
  }) async {
    final url = '$base/api/attachments';
    final resp = await _runWithClient(
      (c) => c.post(
        Uri.parse(url),
        headers: {
          ..._auth,
          'Content-Type': 'application/octet-stream',
          if (targetUsername != null && targetUsername.isNotEmpty)
            'X-Attachment-Target-User': targetUsername,
          if (targetGroupId != null && targetGroupId.isNotEmpty)
            'X-Attachment-Target-Group': targetGroupId,
        },
        body: ciphertext,
      ),
      url,
      _attachmentTimeout,
    );
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(
        resp.statusCode,
        appL10n.errApiUploadFileFailed,
        resp.body,
      );
    }
    return jsonDecode(resp.body)['id'] as String;
  }

  /// 下载加密附件密文（内存态）。
  Future<Uint8List> downloadAttachment(String attachmentId) async {
    final safeId = validateAttachmentId(attachmentId);
    final url = '$base/api/attachments/${Uri.encodeComponent(safeId)}';
    return _runWithOneShotClient((client) async {
      final request = http.Request('GET', Uri.parse(url))..headers.addAll(_auth);
      final response = await client.send(request);
      if (response.statusCode != 200) {
        final errBytes = BytesBuilder(copy: false);
        const maxErrBytes = 8192;
        await for (final chunk in response.stream) {
          final remaining = maxErrBytes - errBytes.length;
          if (remaining <= 0) break;
          if (chunk.length <= remaining) {
            errBytes.add(chunk);
          } else {
            errBytes.add(chunk.sublist(0, remaining));
            break;
          }
        }
        final errBody = utf8.decode(errBytes.takeBytes(), allowMalformed: true);
        throw ApiException.fromResponse(
          response.statusCode,
          appL10n.errApiDownloadFileFailed,
          errBody,
        );
      }
      const limit = MessagePayload.maxAttachmentBytes;
      if ((response.contentLength ?? 0) > limit) {
        throw FormatException(appL10n.mediaErrAttachmentTooLarge);
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in response.stream) {
        if (chunk.length > limit - bytes.length) {
          throw FormatException(appL10n.mediaErrAttachmentTooLarge);
        }
        bytes.add(chunk);
      }
      return bytes.takeBytes();
    }, url, _attachmentTimeout);
  }

  Future<GroupInfo> createGroup(String name, List<String> members) async {
    final url = '$base/api/groups';
    final resp = await _runWithClient(
      (c) => c.post(
        Uri.parse(url),
        headers: {..._auth, 'Content-Type': 'application/json'},
        body: jsonEncode({'name': name, 'members': members}),
      ),
      url,
      _timeout,
    );
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(
        resp.statusCode,
        appL10n.errApiCreateGroupFailed,
        resp.body,
      );
    }
    return GroupInfo.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<List<GroupInfo>> listGroups() async {
    final url = '$base/api/groups';
    final resp = await _runWithClient(
      (c) => c.get(Uri.parse(url), headers: _auth),
      url,
      _timeout,
    );
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(
        resp.statusCode,
        appL10n.errApiListGroupsFailed,
        resp.body,
      );
    }
    final list = jsonDecode(resp.body) as List<dynamic>;
    return list
        .map((e) => GroupInfo.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<GroupInfo> getGroup(String groupId) async {
    final url = '$base/api/groups/${Uri.encodeComponent(groupId)}';
    final resp = await _runWithClient(
      (c) => c.get(Uri.parse(url), headers: _auth),
      url,
      _timeout,
    );
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(
        resp.statusCode,
        appL10n.errApiGetGroupFailed,
        resp.body,
      );
    }
    return GroupInfo.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<GroupInfo> addGroupMember(String groupId, String username) async {
    final url = '$base/api/groups/${Uri.encodeComponent(groupId)}/members';
    final resp = await _runWithClient(
      (c) => c.post(
        Uri.parse(url),
        headers: {..._auth, 'Content-Type': 'application/json'},
        body: jsonEncode({'username': username}),
      ),
      url,
      _timeout,
    );
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(
        resp.statusCode,
        appL10n.errApiInviteMemberFailed,
        resp.body,
      );
    }
    return GroupInfo.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<void> leaveGroup(String groupId) async {
    final url = '$base/api/groups/${Uri.encodeComponent(groupId)}/members/me';
    final resp = await _runWithClient(
      (c) => c.delete(Uri.parse(url), headers: _auth),
      url,
      _timeout,
    );
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(
        resp.statusCode,
        appL10n.errApiLeaveGroupFailed,
        resp.body,
      );
    }
  }

  /// 清除聊天记录时同步清理服务端会话元数据：退出所有已加入群聊并清空未投递离线密文队列。
  /// 兼容旧版服务端（若无 `/api/me/conversations` 返回 404，则降级逐个退出已加入群聊）。
  Future<void> clearServerConversations() async {
    final url = '$base/api/me/conversations';
    final resp = await _runWithClient(
      (c) => c.delete(Uri.parse(url), headers: _auth),
      url,
      const Duration(seconds: 8),
    );
    if (resp.statusCode == 200) return;
    if (resp.statusCode == 404) {
      final groups = await listGroups();
      for (final g in groups) {
        try {
          await leaveGroup(g.id);
        } catch (_) {}
      }
      return;
    }
    throw ApiException.fromResponse(
      resp.statusCode,
      appL10n.errApiClearConversationsFailed,
      resp.body,
    );
  }

  /// 获取服务器功能开关配置（兼容无此接口的旧版服务端，404 时两项均视为关闭）。
  Future<ServerFeatures> getServerConfig() async {
    final url = '$base/api/server-config';
    final resp = await _runWithClient(
      (c) => c.get(Uri.parse(url), headers: _auth),
      url,
      _timeout,
    );
    if (resp.statusCode == 200) {
      return ServerFeatures.fromJson(
        jsonDecode(resp.body) as Map<String, dynamic>,
      );
    }
    if (resp.statusCode == 404) {
      return const ServerFeatures();
    }
    throw ApiException.fromResponse(
      resp.statusCode,
      appL10n.errApiServerConfigFailed,
      resp.body,
    );
  }

  Future<void> verifyWebScreenPolicy() async {
    final policy = await getServerConfig();
    if (policy.forcePreventScreenshot || policy.forcePreventScreenRecording) {
      throw ApiException(426, appL10n.errScreenPolicyWebUnsupported);
    }
  }

  /// 获取服务器内人员列表（需管理员开启 `show_users`；在线字段由 `show_online` 独立决定）。
  Future<({ServerFeatures features, List<ServerUser> users})>
  fetchServerUsers() async {
    final url = '$base/api/users';
    final resp = await _runWithClient(
      (c) => c.get(Uri.parse(url), headers: _auth),
      url,
      _timeout,
    );
    if (resp.statusCode == 200) {
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      final features = ServerFeatures.fromJson(body);
      final rawUsers = body['users'] as List<dynamic>? ?? const [];
      final users = rawUsers
          .map((e) => ServerUser.fromJson(e as Map<String, dynamic>))
          .toList();
      return (features: features, users: users);
    }
    if (resp.statusCode == 404) {
      return (features: const ServerFeatures(), users: const <ServerUser>[]);
    }
    throw ApiException.fromResponse(
      resp.statusCode,
      appL10n.errApiFetchUsersFailed,
      resp.body,
    );
  }

  /// 查询已知联系人的在线状态（受 `show_online` 独立控制，即使关闭 `show_users` 也可查询已知联系人）。
  Future<({bool showOnline, Map<String, bool> presence})> fetchPresence(
    List<String> usernames,
  ) async {
    final url = '$base/api/users/presence';
    final resp = await _runWithClient(
      (c) => c.post(
        Uri.parse(url),
        headers: {..._auth, 'Content-Type': 'application/json'},
        body: jsonEncode({'usernames': usernames}),
      ),
      url,
      _timeout,
    );
    if (resp.statusCode == 200) {
      final body = jsonDecode(resp.body) as Map<String, dynamic>;
      final showOnline = body['show_online'] == true;
      final rawMap = body['presence'];
      final map = <String, bool>{};
      if (rawMap is Map) {
        rawMap.forEach((k, v) {
          if (k is String && v is bool) {
            map[k] = v;
          }
        });
      }
      return (showOnline: showOnline, presence: map);
    }
    if (resp.statusCode == 404) {
      return (showOnline: false, presence: const <String, bool>{});
    }
    throw ApiException.fromResponse(
      resp.statusCode,
      appL10n.errApiFetchPresenceFailed,
      resp.body,
    );
  }
}

/// Reject HTTP redirects, including redirects that would forward a login body.
class _DirectClient extends http.BaseClient {
  _DirectClient(this._client);
  final http.Client _client;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) {
    request.followRedirects = false;
    return _client.send(request);
  }

  @override
  void close() => _client.close();
}
