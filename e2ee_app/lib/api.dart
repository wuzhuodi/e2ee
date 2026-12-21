import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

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

/// HTTP 接口异常，携带状态码以便区分认证失效（401）与网络故障。
class ApiException implements Exception {
  ApiException(this.statusCode, this.message);

  final int statusCode;
  final String message;

  bool get isUnauthorized => statusCode == 401;

  @override
  String toString() => message;
}

/// 服务端 HTTP 客户端：登录、登出、公钥包上传/获取。
class Api {
  Api(this.base, this.token);

  final String base;
  final String token;

  static const Duration _timeout = Duration(seconds: 15);
  static const Duration _attachmentTimeout = Duration(seconds: 120);

  static Future<Api> login(String base, String username, String password) async {
    final resp = await http
        .post(
          Uri.parse('$base/api/login'),
          headers: {'Content-Type': 'application/json'},
          body: jsonEncode({'username': username, 'password': password}),
        )
        .timeout(_timeout);
    if (resp.statusCode != 200) {
      throw ApiException(
        resp.statusCode,
        '登录失败 HTTP ${resp.statusCode}: ${resp.body}',
      );
    }
    final token = jsonDecode(resp.body)['token'] as String;
    return Api(base, token);
  }

  Map<String, String> get _auth => {'Authorization': 'Bearer $token'};

  Future<void> logout() async {
    try {
      await http
          .post(Uri.parse('$base/api/logout'), headers: _auth)
          .timeout(const Duration(seconds: 3));
    } catch (_) {
      // 登出吊销尽力而为，不阻断本地清理
    }
  }

  Future<void> uploadKeys(Map<String, dynamic> bundle) async {
    final resp = await http
        .post(
          Uri.parse('$base/api/keys'),
          headers: {..._auth, 'Content-Type': 'application/json'},
          body: jsonEncode(bundle),
        )
        .timeout(_timeout);
    if (resp.statusCode != 200) {
      throw ApiException(
        resp.statusCode,
        '上传公钥失败 HTTP ${resp.statusCode}: ${resp.body}',
      );
    }
  }

  Future<Map<String, dynamic>> fetchKeys(String username) async {
    final resp = await http
        .get(
          Uri.parse('$base/api/keys/$username'),
          headers: _auth,
        )
        .timeout(_timeout);
    if (resp.statusCode != 200) {
      throw ApiException(
        resp.statusCode,
        '获取 $username 公钥失败 HTTP ${resp.statusCode}: ${resp.body}',
      );
    }
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }

  /// 上传客户端已加密的附件密文，返回服务端分配的 attachment_id。
  Future<String> uploadAttachment(Uint8List ciphertext) async {
    final resp = await http
        .post(
          Uri.parse('$base/api/attachments'),
          headers: {
            ..._auth,
            'Content-Type': 'application/octet-stream',
          },
          body: ciphertext,
        )
        .timeout(_attachmentTimeout);
    if (resp.statusCode != 200) {
      throw ApiException(
        resp.statusCode,
        '上传附件失败 HTTP ${resp.statusCode}: ${resp.body}',
      );
    }
    return jsonDecode(resp.body)['id'] as String;
  }

  /// 下载加密附件密文。
  Future<Uint8List> downloadAttachment(String attachmentId) async {
    final resp = await http
        .get(
          Uri.parse('$base/api/attachments/$attachmentId'),
          headers: _auth,
        )
        .timeout(_attachmentTimeout);
    if (resp.statusCode != 200) {
      throw ApiException(
        resp.statusCode,
        '下载附件失败 HTTP ${resp.statusCode}: ${resp.body}',
      );
    }
    return resp.bodyBytes;
  }

  Future<GroupInfo> createGroup(String name, List<String> members) async {
    final resp = await http
        .post(
          Uri.parse('$base/api/groups'),
          headers: {..._auth, 'Content-Type': 'application/json'},
          body: jsonEncode({'name': name, 'members': members}),
        )
        .timeout(_timeout);
    if (resp.statusCode != 200) {
      throw ApiException(
        resp.statusCode,
        '创建群组失败 HTTP ${resp.statusCode}: ${resp.body}',
      );
    }
    return GroupInfo.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<List<GroupInfo>> listGroups() async {
    final resp = await http
        .get(Uri.parse('$base/api/groups'), headers: _auth)
        .timeout(_timeout);
    if (resp.statusCode != 200) {
      throw ApiException(
        resp.statusCode,
        '获取群组列表失败 HTTP ${resp.statusCode}: ${resp.body}',
      );
    }
    final list = jsonDecode(resp.body) as List<dynamic>;
    return list
        .map((e) => GroupInfo.fromJson(e as Map<String, dynamic>))
        .toList();
  }

  Future<GroupInfo> getGroup(String groupId) async {
    final resp = await http
        .get(Uri.parse('$base/api/groups/$groupId'), headers: _auth)
        .timeout(_timeout);
    if (resp.statusCode != 200) {
      throw ApiException(
        resp.statusCode,
        '获取群组信息失败 HTTP ${resp.statusCode}: ${resp.body}',
      );
    }
    return GroupInfo.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<GroupInfo> addGroupMember(String groupId, String username) async {
    final resp = await http
        .post(
          Uri.parse('$base/api/groups/$groupId/members'),
          headers: {..._auth, 'Content-Type': 'application/json'},
          body: jsonEncode({'username': username}),
        )
        .timeout(_timeout);
    if (resp.statusCode != 200) {
      throw ApiException(
        resp.statusCode,
        '邀请成员失败 HTTP ${resp.statusCode}: ${resp.body}',
      );
    }
    return GroupInfo.fromJson(jsonDecode(resp.body) as Map<String, dynamic>);
  }

  Future<void> leaveGroup(String groupId) async {
    final resp = await http
        .delete(Uri.parse('$base/api/groups/$groupId/members/me'), headers: _auth)
        .timeout(_timeout);
    if (resp.statusCode != 200) {
      throw ApiException(
        resp.statusCode,
        '退出群组失败 HTTP ${resp.statusCode}: ${resp.body}',
      );
    }
  }

  /// 获取所有已上传公钥包的用户（会话列表用）。
  /// 第一版：服务器暂不提供用户列表接口，直接返回空，由上层维护已知联系人。
  Future<List<String>> listUsers() async => const [];
}
