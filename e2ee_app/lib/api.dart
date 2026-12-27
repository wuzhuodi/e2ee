import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

/// 服务器管理员配置的功能开关（两项独立控制）。
class ServerFeatures {
  const ServerFeatures({
    this.showUsers = false,
    this.showOnline = false,
  });

  factory ServerFeatures.fromJson(Map<String, dynamic> j) {
    return ServerFeatures(
      showUsers: j['show_users'] == true,
      showOnline: j['show_online'] == true,
    );
  }

  final bool showUsers;
  final bool showOnline;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ServerFeatures &&
          other.showUsers == showUsers &&
          other.showOnline == showOnline;

  @override
  int get hashCode => Object.hash(showUsers, showOnline);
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
          '连接服务器超时，请检查网络、服务器地址或本地网络权限',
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
        '连接服务器超时，请检查网络、服务器地址或本地网络权限',
        timeout,
      ),
    );
  }

  static Future<Api> login(String base, String username, String password) async {
    final url = '$base/api/login';
    final resp = await _runWithOneShotClient(
      (c) => c.post(
        Uri.parse(url),
        headers: {'Content-Type': 'application/json'},
        body: jsonEncode({'username': username, 'password': password}),
      ),
      url,
      _timeout,
    );
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(resp.statusCode, '登录失败', resp.body);
    }
    final token = jsonDecode(resp.body)['token'] as String;
    return Api(base, token);
  }

  Map<String, String> get _auth => {'Authorization': 'Bearer $token'};

  Future<void> logout() async {
    try {
      final url = '$base/api/logout';
      await _runWithClient(
        (c) => c.post(Uri.parse(url), headers: _auth),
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
      throw ApiException.fromResponse(resp.statusCode, '上传公钥失败', resp.body);
    }
  }

  Future<Map<String, dynamic>> fetchKeys(
    String username, {
    bool allowEmptyOpk = true,
  }) async {
    final url = allowEmptyOpk
        ? '$base/api/keys/$username?v=2'
        : '$base/api/keys/$username';
    final resp = await _runWithClient(
      (c) => c.get(Uri.parse(url), headers: _auth),
      url,
      _timeout,
    );
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(
        resp.statusCode,
        '获取对方公钥失败',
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
      throw ApiException.fromResponse(resp.statusCode, '查询预钥余量失败', resp.body);
    }
    final body = jsonDecode(resp.body) as Map<String, dynamic>;
    return (
      ecPrekeyCount: (body['ec_prekey_count'] as int?) ?? 0,
      kyberPrekeyCount: (body['kyber_prekey_count'] as int?) ?? 0,
    );
  }

  /// 上传客户端已加密的附件密文（内存态，兼容 v1），返回服务端分配的 attachment_id。
  Future<String> uploadAttachment(Uint8List ciphertext) async {
    final url = '$base/api/attachments';
    final resp = await _runWithClient(
      (c) => c.post(
        Uri.parse(url),
        headers: {
          ..._auth,
          'Content-Type': 'application/octet-stream',
        },
        body: ciphertext,
      ),
      url,
      _attachmentTimeout,
    );
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(resp.statusCode, '上传文件失败', resp.body);
    }
    return jsonDecode(resp.body)['id'] as String;
  }

  /// 流式上传已加密的附件密文文件（v2 推荐路径，避免大附件整块读入内存）。
  Future<String> uploadAttachmentFile(File encryptedFile) async {
    final url = '$base/api/attachments';
    final length = await encryptedFile.length();
    final resp = await _runWithClient((c) async {
      final req = http.StreamedRequest('POST', Uri.parse(url));
      req.headers.addAll({
        ..._auth,
        'Content-Type': 'application/octet-stream',
      });
      req.contentLength = length;
      final sendFuture = c.send(req);
      await encryptedFile.openRead().pipe(req.sink);
      final streamed = await sendFuture;
      return http.Response.fromStream(streamed);
    }, url, _attachmentTimeout);
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(resp.statusCode, '上传文件失败', resp.body);
    }
    return jsonDecode(resp.body)['id'] as String;
  }

  /// 下载加密附件密文（内存态）。
  Future<Uint8List> downloadAttachment(String attachmentId) async {
    final url = '$base/api/attachments/$attachmentId';
    final resp = await _runWithClient(
      (c) => c.get(Uri.parse(url), headers: _auth),
      url,
      _attachmentTimeout,
    );
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(resp.statusCode, '下载文件失败', resp.body);
    }
    return resp.bodyBytes;
  }

  /// 流式下载加密附件密文直接落盘，避免大文件占满内存。
  Future<void> downloadAttachmentToFile(
    String attachmentId,
    File destination,
  ) async {
    final url = '$base/api/attachments/$attachmentId';
    await _runWithClient((c) async {
      final req = http.Request('GET', Uri.parse(url));
      req.headers.addAll(_auth);
      final streamed = await c.send(req);
      if (streamed.statusCode != 200) {
        final body = await streamed.stream.bytesToString();
        throw ApiException.fromResponse(streamed.statusCode, '下载文件失败', body);
      }
      final sink = destination.openWrite();
      try {
        await streamed.stream.pipe(sink);
      } finally {
        await sink.close();
      }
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
      throw ApiException.fromResponse(resp.statusCode, '创建群聊失败', resp.body);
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
      throw ApiException.fromResponse(resp.statusCode, '获取群聊列表失败', resp.body);
    }
    final list = jsonDecode(resp.body) as List<dynamic>;
    return list
        .map((e) => GroupInfo.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<GroupInfo> getGroup(String groupId) async {
    final url = '$base/api/groups/$groupId';
    final resp = await _runWithClient(
      (c) => c.get(Uri.parse(url), headers: _auth),
      url,
      _timeout,
    );
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(resp.statusCode, '获取群聊信息失败', resp.body);
    }
    return GroupInfo.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<GroupInfo> addGroupMember(String groupId, String username) async {
    final url = '$base/api/groups/$groupId/members';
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
      throw ApiException.fromResponse(resp.statusCode, '邀请成员失败', resp.body);
    }
    return GroupInfo.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<void> leaveGroup(String groupId) async {
    final url = '$base/api/groups/$groupId/members/me';
    final resp = await _runWithClient(
      (c) => c.delete(Uri.parse(url), headers: _auth),
      url,
      _timeout,
    );
    if (resp.statusCode != 200) {
      throw ApiException.fromResponse(resp.statusCode, '退出群聊失败', resp.body);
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
    throw ApiException.fromResponse(resp.statusCode, '清理服务端会话失败', resp.body);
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
    throw ApiException.fromResponse(resp.statusCode, '获取服务器配置失败', resp.body);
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
    throw ApiException.fromResponse(resp.statusCode, '获取成员列表失败', resp.body);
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
    throw ApiException.fromResponse(resp.statusCode, '查询在线状态失败', resp.body);
  }
}
