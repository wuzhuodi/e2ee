import 'dart:async';
import 'dart:convert';

import 'package:http/http.dart' as http;

/// 服务端 HTTP 客户端：登录、公钥包上传/获取，附带能力声明、超时控制与 426 升级提示。
class Api {
  Api(this.base, this.token);

  final String base;
  final String token;

  static const Duration defaultTimeout = Duration(seconds: 15);
  static const List<String> clientCapabilities = [
    'split_force_screen_security',
    'implicit_watermark',
  ];

  static Map<String, String> get clientHeaders => {
        'X-E2EE-Client-Caps': clientCapabilities.join(','),
      };

  /// 安全将 http(s) 基础地址转换为对应的 ws(s) /ws 地址，避免字符串 replaceFirst 误伤路径。
  static Uri buildWsUri(String base) {
    final parsed = Uri.parse(base.trim().replaceAll(RegExp(r'/+$'), ''));
    final wsScheme = switch (parsed.scheme.toLowerCase()) {
      'https' || 'wss' => 'wss',
      'http' || 'ws' => 'ws',
      _ => throw FormatException('不支持的服务器协议: ${parsed.scheme}'),
    };
    final basePath = parsed.path.replaceAll(RegExp(r'/+$'), '');
    return parsed.replace(scheme: wsScheme, path: '$basePath/ws');
  }

  static Never _throwHttpError(String action, http.Response resp) {
    if (resp.statusCode == 426) {
      throw Exception(
        '$action失败 (HTTP 426): 服务端已开启强制屏幕保护，当前 CLI 客户端需声明支持新策略或请使用官方桌面/移动客户端 (${resp.body})',
      );
    }
    throw Exception('$action失败 HTTP ${resp.statusCode}: ${resp.body}');
  }

  static Future<Api> login(String base, String username, String password) async {
    final cleanBase = base.trim().replaceAll(RegExp(r'/+$'), '');
    final resp = await http
        .post(
          Uri.parse('$cleanBase/api/login'),
          headers: {
            'Content-Type': 'application/json',
            ...clientHeaders,
          },
          body: jsonEncode({
            'username': username,
            'password': password,
            'client_caps': clientCapabilities,
          }),
        )
        .timeout(defaultTimeout);
    if (resp.statusCode != 200) {
      _throwHttpError('登录', resp);
    }
    final token = jsonDecode(resp.body)['token'] as String;
    return Api(cleanBase, token);
  }

  Map<String, String> get _auth => {
        'Authorization': 'Bearer $token',
        ...clientHeaders,
      };

  Map<String, String> get wsHeaders => _auth;

  Future<void> uploadKeys(Map<String, dynamic> bundle) async {
    final resp = await http
        .post(
          Uri.parse('$base/api/keys'),
          headers: {..._auth, 'Content-Type': 'application/json'},
          body: jsonEncode(bundle),
        )
        .timeout(defaultTimeout);
    if (resp.statusCode != 200) {
      _throwHttpError('上传公钥', resp);
    }
  }

  Future<Map<String, dynamic>> fetchKeys(String username) async {
    final encodedUser = Uri.encodeComponent(username);
    final resp = await http
        .get(
          Uri.parse('$base/api/keys/$encodedUser?v=2'),
          headers: _auth,
        )
        .timeout(defaultTimeout);
    if (resp.statusCode != 200) {
      _throwHttpError('获取 $username 公钥', resp);
    }
    return jsonDecode(resp.body) as Map<String, dynamic>;
  }
}
