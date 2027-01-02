import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

import 'app_info.dart';
import 'attachment_crypto.dart';
import 'l10n/app_locale.dart';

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
  const ServerUser({
    required this.username,
    this.online,
  });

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

  static ApiException fromResponse(int statusCode, String fallbackTitle, String body) {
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
  Api(this.base, this.token);

  final String base;
  final String token;

  static const Duration _timeout = Duration(seconds: 15);
  static const Duration _attachmentTimeout = Duration(seconds: 120);
  static final RegExp _safeAttachmentIdRe = RegExp(r'^[0-9a-f]{32}$');
  static const List<String> clientCapabilities = [
    'split_force_screen_security',
    'implicit_watermark',
  ];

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

  /// 判断给定主机是否为本机回环或 RFC1918/IPv6 本地私有地址（允许明文 http://）。
  static bool isLocalOrPrivateHost(String rawHost) {
    final host = rawHost.trim().toLowerCase();
    if (host.isEmpty) return false;
    if (host == 'localhost' || host == '127.0.0.1' || host == '::1') {
      return true;
    }
    final cleanHost = host.startsWith('[') && host.endsWith(']')
        ? host.substring(1, host.length - 1)
        : host;
    final ip = InternetAddress.tryParse(cleanHost);
    if (ip != null && ip.type == InternetAddressType.IPv4) {
      final b = ip.rawAddress;
      return b[0] == 127 ||
          b[0] == 10 ||
          (b[0] == 172 && b[1] >= 16 && b[1] <= 31) ||
          (b[0] == 192 && b[1] == 168) ||
          (b[0] == 169 && b[1] == 254);
    }
    if (ip != null && ip.type == InternetAddressType.IPv6) {
      final b = ip.rawAddress;
      final isUniqueLocal = (b[0] & 0xfe) == 0xfc;
      final isLinkLocal = b[0] == 0xfe && (b[1] & 0xc0) == 0x80;
      final isV4Mapped = b[0] == 0 &&
          b[1] == 0 &&
          b[2] == 0 &&
          b[3] == 0 &&
          b[4] == 0 &&
          b[5] == 0 &&
          b[6] == 0 &&
          b[7] == 0 &&
          b[8] == 0 &&
          b[9] == 0 &&
          b[10] == 0xff &&
          b[11] == 0xff &&
          (b[12] == 127 ||
              b[12] == 10 ||
              (b[12] == 172 && b[13] >= 16 && b[13] <= 31) ||
              (b[12] == 192 && b[13] == 168) ||
              (b[12] == 169 && b[13] == 254));
      return isUniqueLocal || isLinkLocal || isV4Mapped;
    }
    return false;
  }

  /// 规范化并校验服务器基础地址：
  /// - 未填写协议前缀时（如 `chat.example.com` 或 `chat.example.com:8443`）默认补全 `https://`；
  /// - 显式填写 `https://` 直接使用；
  /// - 显式填写 `http://` 仅允许本机回环或私有局域网 IP，公网地址强制拒绝；
  /// - 拒绝其他协议（如 `ws://`、`ftp://`）、空白字符、反斜杠、凭据、查询参数与片段，并移除末尾斜杠。
  static String normalizeServerBaseUrl(String rawBase) {
    final trimmed = rawBase.trim();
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
        !uri.hasScheme ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.authority.contains('@') ||
        uri.hasQuery ||
        uri.hasFragment ||
        (uri.hasPort && (uri.port < 1 || uri.port > 65535))) {
      throw FormatException(appL10n.errInvalidServerUrl);
    }
    final scheme = uri.scheme.toLowerCase();
    if (scheme == 'https') {
      return uri.toString().replaceFirst(RegExp(r'/+$'), '');
    }
    if (scheme != 'http') {
      throw FormatException(appL10n.errUnsupportedUrlScheme);
    }
    if (isLocalOrPrivateHost(uri.host)) {
      return uri.toString().replaceFirst(RegExp(r'/+$'), '');
    }
    throw FormatException(appL10n.errPublicServerMustHttps);
  }

  /// 校验服务器基础地址：公网域名强制使用 https://，仅本机回环或私有局域网 IP 允许明文 http://。
  static void validateServerBaseUrl(String rawBase) {
    normalizeServerBaseUrl(rawBase);
  }

  http.Client? _sharedClient;

  /// 创建带连接超时与空闲超时的 HTTP 客户端，复用 TCP/TLS 连接池。
  static http.Client _newClient() {
    if (kIsWeb) return http.Client();
    final inner = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..idleTimeout = const Duration(seconds: 15);
    return IOClient(inner);
  }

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
        onTimeout: () => throw TimeoutException(
          appL10n.errTimeout,
          timeout,
        ),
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
      onTimeout: () => throw TimeoutException(
        appL10n.errTimeout,
        timeout,
      ),
    );
  }

  static Future<Api> login(String base, String username, String password) async {
    final normalizedBase = normalizeServerBaseUrl(base);
    final url = '$normalizedBase/api/login';
    final resp = await _runWithOneShotClient(
      (c) => c.post(
        Uri.parse(url),
        headers: {
          'Content-Type': 'application/json',
          ...clientHeaders,
        },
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
      throw ApiException.fromResponse(resp.statusCode, 'Login failed', resp.body);
    }
    final token = jsonDecode(resp.body)['token'] as String;
    return Api(normalizedBase, token);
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
      throw ApiException.fromResponse(resp.statusCode, 'Upload keys failed', resp.body);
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
        'Fetch keys failed',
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
        'Fetch identity failed',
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
      throw ApiException.fromResponse(resp.statusCode, 'Fetch prekey count failed', resp.body);
    }
    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    final ec = (body['opk_remaining'] as int?) ??
        (body['ec_prekey_count'] as int?) ??
        0;
    final kyber = (body['kyber_opk_remaining'] as int?) ??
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
      throw ApiException.fromResponse(resp.statusCode, 'Upload attachment failed', resp.body);
    }
    return jsonDecode(resp.body)['id'] as String;
  }

  /// 流式上传已加密的附件密文文件（v2 推荐路径，避免大附件整块读入内存）。
  Future<String> uploadAttachmentFile(
    File encryptedFile, {
    String? targetUsername,
    String? targetGroupId,
  }) async {
    final url = '$base/api/attachments';
    final length = await encryptedFile.length();
    final resp = await _runWithClient((c) async {
      final req = http.StreamedRequest('POST', Uri.parse(url));
      req.headers.addAll({
        ..._auth,
        'Content-Type': 'application/octet-stream',
        if (targetUsername != null && targetUsername.isNotEmpty)
          'X-Attachment-Target-User': targetUsername,
        if (targetGroupId != null && targetGroupId.isNotEmpty)
          'X-Attachment-Target-Group': targetGroupId,
      });
      req.contentLength = length;
      final sendFuture = c.send(req);
      // 提前挂接错误处理器，防止 pipe 抛出异常时 sendFuture 成为未捕获的异步异常
      unawaited(sendFuture.catchError((Object _) => http.StreamedResponse(const Stream.empty(), 599)));
      try {
        await encryptedFile.openRead().pipe(req.sink);
      } catch (pipeErr) {
        try {
          await req.sink.close();
        } catch (_) {}
        rethrow;
      }
      final streamed = await sendFuture;
      return http.Response.fromStream(streamed);
    }, url, _attachmentTimeout);
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(resp.statusCode, 'Upload attachment failed', resp.body);
    }
    return jsonDecode(resp.body)['id'] as String;
  }

  Future<String> _readBoundedErrorBody(
    Stream<List<int>> stream, {
    int maxErrBytes = 8192,
  }) async {
    final errBytes = BytesBuilder(copy: false);
    await for (final chunk in stream) {
      final remaining = maxErrBytes - errBytes.length;
      if (remaining <= 0) break;
      if (chunk.length <= remaining) {
        errBytes.add(chunk);
      } else {
        errBytes.add(chunk.sublist(0, remaining));
        break;
      }
    }
    return utf8.decode(errBytes.takeBytes(), allowMalformed: true);
  }

  /// 下载加密附件密文（内存态，严格限制单次缓冲上限以防 OOM；大附件请使用 `downloadAttachmentToFile`）。
  Future<Uint8List> downloadAttachment(
    String attachmentId, {
    int maxBytes = kMaxV1InMemoryDecryptBytes + 1024 * 1024,
  }) async {
    final safeId = validateAttachmentId(attachmentId);
    final url = '$base/api/attachments/${Uri.encodeComponent(safeId)}';
    return _runWithClient((c) async {
      final req = http.Request('GET', Uri.parse(url));
      req.headers.addAll(_auth);
      final streamed = await c.send(req);
      if (streamed.statusCode != 200) {
        final errBody = await _readBoundedErrorBody(streamed.stream);
        throw ApiException.fromResponse(streamed.statusCode, 'Download attachment failed', errBody);
      }
      if ((streamed.contentLength ?? 0) > maxBytes) {
        throw FormatException(appL10n.errAttachmentExceedsMemoryDownload);
      }
      final bytes = BytesBuilder(copy: false);
      await for (final chunk in streamed.stream) {
        if (chunk.length > maxBytes - bytes.length) {
          throw FormatException(appL10n.errAttachmentExceedsMemoryDownload);
        }
        bytes.add(chunk);
      }
      return bytes.takeBytes();
    }, url, _attachmentTimeout);
  }

  /// 流式下载加密附件密文直接落盘，避免大文件占满内存；写入中途失败时自动清理半成品文件。
  Future<void> downloadAttachmentToFile(
    String attachmentId,
    File destination,
  ) async {
    final safeId = validateAttachmentId(attachmentId);
    final url = '$base/api/attachments/${Uri.encodeComponent(safeId)}';
    var completed = false;
    try {
      await _runWithClient((c) async {
        final req = http.Request('GET', Uri.parse(url));
        req.headers.addAll(_auth);
        final streamed = await c.send(req);
        if (streamed.statusCode != 200) {
          final body = await _readBoundedErrorBody(streamed.stream);
          throw ApiException.fromResponse(streamed.statusCode, 'Download attachment failed', body);
        }
        final sink = destination.openWrite();
        try {
          await streamed.stream.pipe(sink);
          completed = true;
        } finally {
          await sink.close();
        }
      }, url, _attachmentTimeout);
    } finally {
      if (!completed) {
        try {
          if (await destination.exists()) {
            await destination.delete();
          }
        } catch (_) {}
      }
    }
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
      throw ApiException.fromResponse(resp.statusCode, 'Create group failed', resp.body);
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
      throw ApiException.fromResponse(resp.statusCode, 'List groups failed', resp.body);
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
      throw ApiException.fromResponse(resp.statusCode, 'Get group failed', resp.body);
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
      throw ApiException.fromResponse(resp.statusCode, 'Add group member failed', resp.body);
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
      throw ApiException.fromResponse(resp.statusCode, 'Leave group failed', resp.body);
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
    throw ApiException.fromResponse(resp.statusCode, 'Clear server conversations failed', resp.body);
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
    throw ApiException.fromResponse(resp.statusCode, 'Get server config failed', resp.body);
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
    throw ApiException.fromResponse(resp.statusCode, 'Fetch server users failed', resp.body);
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
    throw ApiException.fromResponse(resp.statusCode, 'Fetch presence failed', resp.body);
  }
}
