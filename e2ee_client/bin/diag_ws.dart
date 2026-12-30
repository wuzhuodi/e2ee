import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:e2ee_client/api.dart';

/// 诊断脚本：直接通过 WebSocket 测试消息通道是否正常
/// 使用环境变量配置目标服务器与测试账号：
///   E2EE_BASE=https://your-server.example.com
///   E2EE_USER_A=alice  E2EE_PASS_A=...
///   E2EE_USER_B=bob    E2EE_PASS_B=...
Future<void> main() async {
  final env = Platform.environment;
  final base = (env['E2EE_BASE'] ?? 'http://127.0.0.1:8000')
      .trim()
      .replaceAll(RegExp(r'/+$'), '');
  final wsUri = Api.buildWsUri(base);
  final userA = env['E2EE_USER_A'] ?? '';
  final passA = env['E2EE_PASS_A'] ?? '';
  final userB = env['E2EE_USER_B'] ?? '';
  final passB = env['E2EE_PASS_B'] ?? '';
  if (userA.isEmpty || passA.isEmpty || userB.isEmpty || passB.isEmpty) {
    stderr.writeln(
      '请先通过环境变量 E2EE_USER_A / E2EE_PASS_A / E2EE_USER_B / E2EE_PASS_B 提供测试凭据',
    );
    exit(2);
  }

  Future<String> login(String u, String p) async {
    final client = HttpClient()..connectionTimeout = Api.defaultTimeout;
    try {
      final req = await client
          .postUrl(Uri.parse('$base/api/login'))
          .timeout(Api.defaultTimeout);
      req.headers.contentType = ContentType.json;
      for (final entry in Api.clientHeaders.entries) {
        req.headers.set(entry.key, entry.value);
      }
      req.write(jsonEncode({
        'username': u,
        'password': p,
        'client_caps': Api.clientCapabilities,
      }));
      final resp = await req.close().timeout(Api.defaultTimeout);
      final body =
          await resp.transform(utf8.decoder).join().timeout(Api.defaultTimeout);
      if (resp.statusCode == 426) {
        throw Exception('login $u failed (HTTP 426 需升级客户端): $body');
      }
      if (resp.statusCode != 200) {
        throw Exception('login $u failed HTTP ${resp.statusCode}: $body');
      }
      final dynamic decoded;
      try {
        decoded = jsonDecode(body);
      } catch (e) {
        throw Exception('login $u returned invalid JSON: $e');
      }
      if (decoded is! Map<String, dynamic> ||
          decoded['token'] is! String ||
          (decoded['token'] as String).isEmpty) {
        throw Exception('login $u response missing valid token');
      }
      return decoded['token'] as String;
    } finally {
      client.close(force: true);
    }
  }

  final tokenA = await login(userA, passA);
  final tokenB = await login(userB, passB);
  print('两个账号登录成功');

  final wsA = await WebSocket.connect(
    wsUri.toString(),
    headers: {
      'Authorization': 'Bearer $tokenA',
      ...Api.clientHeaders,
    },
  ).timeout(Api.defaultTimeout);
  final wsB = await WebSocket.connect(
    wsUri.toString(),
    headers: {
      'Authorization': 'Bearer $tokenB',
      ...Api.clientHeaders,
    },
  ).timeout(Api.defaultTimeout);
  print('两个 WebSocket 已连接（$userA 在线、$userB 在线）');

  final received = Completer<Map<String, dynamic>?>();
  wsB.listen(
    (data) {
      print('[$userB 收到] $data');
      try {
        final parsed = jsonDecode(data as String);
        if (parsed is Map<String, dynamic> && parsed['type'] == 'message') {
          if (parsed['id'] != null) {
            wsB.add(jsonEncode({'type': 'ack', 'ids': [parsed['id']]}));
          }
          if (!received.isCompleted) {
            received.complete(parsed);
          }
        }
      } catch (e) {
        stderr.writeln('[$userB 忽略非法 JSON 帧] $e');
      }
    },
    onError: (Object err) {
      stderr.writeln('[$userB WS 错误] $err');
      if (!received.isCompleted) received.complete(null);
    },
    onDone: () {
      if (wsB.closeCode == 4426) {
        stderr.writeln('[$userB WS 关闭 4426] 服务器强制要求升级客户端能力');
      }
      if (!received.isCompleted) received.complete(null);
    },
  );

  wsA.listen(
    (_) {},
    onError: (Object err) => stderr.writeln('[$userA WS 错误] $err'),
    onDone: () {
      if (wsA.closeCode == 4426) {
        stderr.writeln('[$userA WS 关闭 4426] 服务器强制要求升级客户端能力');
      }
    },
  );

  final testPayload = {
    'type': 'message',
    'to': userB,
    'id': 'diag-${DateTime.now().millisecondsSinceEpoch}',
    'ciphertext': base64Encode(utf8.encode('DIAGNOSTIC_TEST_MESSAGE')),
  };
  print('[$userA 发送] $testPayload');
  wsA.add(jsonEncode(testPayload));

  final res = await received.future.timeout(
    const Duration(seconds: 8),
    onTimeout: () => null,
  );

  if (res != null) {
    print('\n结果: 消息通道正常，$userB 成功收到消息');
  } else {
    print('\n结果: 8 秒内 $userB 未收到消息 —— 服务端转发有问题');
  }

  await wsA.close();
  await wsB.close();
  exit(res != null ? 0 : 1);
}
