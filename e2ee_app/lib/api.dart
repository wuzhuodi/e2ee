import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:http/http.dart' as http;
import 'package:http/io_client.dart';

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

  /// 创建带连接超时与短空闲超时的 HTTP 客户端，避免 iOS 切后台后复用陈旧连接卡死。
  static http.Client _newClient() {
    if (kIsWeb) return http.Client();
    final inner = HttpClient()
      ..connectionTimeout = const Duration(seconds: 10)
      ..idleTimeout = const Duration(seconds: 5);
    return IOClient(inner);
  }

  static Future<T> _runWithClient<T>(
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

  static Future<Api> login(String base, String username, String password) async {
    final url = '$base/api/login';
    final resp = await _runWithClient(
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

  Future<Map<String, dynamic>> fetchKeys(String username) async {
    final url = '$base/api/keys/$username';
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

  /// 上传客户端已加密的附件密文，返回服务端分配的 attachment_id。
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

  /// 下载加密附件密文。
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

  /// 获取所有已上传公钥包的用户（会话列表用）。
  /// 第一版：服务器暂不提供用户列表接口，直接返回空，由上层维护已知联系人。
  Future<List<String>> listUsers() async => const [];
}
