import 'dart:convert';

import 'package:http/http.dart' as http;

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

  /// 获取所有已上传公钥包的用户（会话列表用）。
  /// 第一版：服务器暂不提供用户列表接口，直接返回空，由上层维护已知联系人。
  Future<List<String>> listUsers() async => const [];
}
