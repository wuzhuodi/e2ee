import 'dart:async';
import 'dart:convert';
import 'dart:io';

/// 诊断脚本：直接通过 WebSocket 测试消息通道是否正常
/// 使用环境变量配置目标服务器与测试账号：
///   E2EE_BASE=https://your-server.example.com
///   E2EE_USER_A=alice  E2EE_PASS_A=...
///   E2EE_USER_B=bob    E2EE_PASS_B=...
Future<void> main() async {
  final env = Platform.environment;
  final base = (env['E2EE_BASE'] ?? 'http://127.0.0.1:8000').replaceAll(RegExp(r'/+$'), '');
  final wsBase = base.replaceFirst(RegExp(r'^http'), 'ws');
  final userA = env['E2EE_USER_A'] ?? '';
  final passA = env['E2EE_PASS_A'] ?? '';
  final userB = env['E2EE_USER_B'] ?? '';
  final passB = env['E2EE_PASS_B'] ?? '';
  if (userA.isEmpty || passA.isEmpty || userB.isEmpty || passB.isEmpty) {
    stderr.writeln('请先通过环境变量 E2EE_USER_A / E2EE_PASS_A / E2EE_USER_B / E2EE_PASS_B 提供测试凭据');
    exit(2);
  }

  Future<String> login(String u, String p) async {
    final client = HttpClient();
    final req = await client.postUrl(Uri.parse('$base/api/login'));
    req.headers.contentType = ContentType.json;
    req.write(jsonEncode({'username': u, 'password': p}));
    final resp = await req.close();
    final body = await resp.transform(utf8.decoder).join();
    client.close();
    if (resp.statusCode != 200) throw Exception('login $u failed: $body');
    return jsonDecode(body)['token'] as String;
  }

  final tokenA = await login(userA, passA);
  final tokenB = await login(userB, passB);
  print('两个账号登录成功');

  // 建立 WebSocket（通过 Authorization 头鉴权，避免 ?token= 泄露到访问日志）
  final wsA = await WebSocket.connect(
    '$wsBase/ws',
    headers: {'Authorization': 'Bearer $tokenA'},
  );
  final wsB = await WebSocket.connect(
    '$wsBase/ws',
    headers: {'Authorization': 'Bearer $tokenB'},
  );
  print('两个 WebSocket 已连接（$userA 在线、$userB 在线）');

  // 监听 B 收到的消息（过滤 auth_ok / presence / server_config 等控制帧）
  final received = Completer<Map<String, dynamic>?>();
  wsB.listen((data) {
    print('[$userB 收到] $data');
    final parsed = jsonDecode(data as String);
    if (parsed is Map<String, dynamic> &&
        parsed['type'] == 'message' &&
        !received.isCompleted) {
      received.complete(parsed);
    }
  });

  await Future.delayed(const Duration(milliseconds: 500));

  // A 发送消息（密文用假数据，只测通道）
  final testPayload = {
    'type': 'message',
    'to': userB,
    'id': 'diag-${DateTime.now().millisecondsSinceEpoch}',
    'ciphertext': base64Encode(utf8.encode('DIAGNOSTIC_TEST_MESSAGE')),
  };
  print('[$userA 发送] $testPayload');
  wsA.add(jsonEncode(testPayload));

  // 等待 B 收到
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
