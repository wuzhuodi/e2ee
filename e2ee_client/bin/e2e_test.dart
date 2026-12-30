import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:e2ee_client/api.dart';
import 'package:e2ee_client/crypto.dart';
import 'package:libsignal/libsignal.dart';

/// 端到端加密聊天验证：两个独立加密会话通过真实 HTTP + WebSocket 互通。
/// 使用环境变量配置目标服务器与测试账号：
///   E2EE_BASE=http://127.0.0.1:8000
///   E2EE_USER_A=alice  E2EE_PASS_A=...
///   E2EE_USER_B=bob    E2EE_PASS_B=...
Future<void> main() async {
  final env = Platform.environment;
  final base = (env['E2EE_BASE'] ?? 'http://127.0.0.1:8000')
      .trim()
      .replaceAll(RegExp(r'/+$'), '');
  final userA = (env['E2EE_USER_A'] ?? '').trim();
  final passA = env['E2EE_PASS_A'] ?? '';
  final userB = (env['E2EE_USER_B'] ?? '').trim();
  final passB = env['E2EE_PASS_B'] ?? '';
  if (userA.isEmpty || passA.isEmpty || userB.isEmpty || passB.isEmpty) {
    stderr.writeln(
      '请先通过环境变量 E2EE_USER_A / E2EE_PASS_A / E2EE_USER_B / E2EE_PASS_B 提供测试凭据',
    );
    exit(2);
  }

  final wsUri = Api.buildWsUri(base);
  await LibSignal.init();

  WebSocket? aliceWs;
  WebSocket? bobWs;
  try {
    final aliceApi = await Api.login(base, userA, passA);
    final bobApi = await Api.login(base, userB, passB);
    final alice = CryptoSession(userA);
    final bob = CryptoSession(userB);
    await aliceApi.uploadKeys(await alice.generateBundle());
    await bobApi.uploadKeys(await bob.generateBundle());
    print('1. $userA/$userB 各自登录、生成密钥并上传公钥包');

    aliceWs = await WebSocket.connect(
      wsUri.toString(),
      headers: aliceApi.wsHeaders,
    ).timeout(Api.defaultTimeout);
    bobWs = await WebSocket.connect(
      wsUri.toString(),
      headers: bobApi.wsHeaders,
    ).timeout(Api.defaultTimeout);

    final bobWaiters = <String, Completer<Map<String, dynamic>>>{};
    final aliceWaiters = <String, Completer<Map<String, dynamic>>>{};
    final bobInbox = <String, Map<String, dynamic>>{};
    final aliceInbox = <String, Map<String, dynamic>>{};

    void attachListener(
      WebSocket ws,
      String who,
      Map<String, Map<String, dynamic>> inbox,
      Map<String, Completer<Map<String, dynamic>>> waiters,
    ) {
      ws.listen(
        (d) {
          try {
            final decoded = jsonDecode(d as String);
            if (decoded is! Map<String, dynamic>) return;
            if (decoded['type'] == 'message') {
              final id = decoded['id'] as String? ?? '';
              if (id.isNotEmpty) {
                ws.add(jsonEncode({'type': 'ack', 'ids': [id]}));
              }
              inbox[id] = decoded;
              final c = waiters.remove(id);
              if (c != null && !c.isCompleted) c.complete(decoded);
            }
          } catch (e) {
            stderr.writeln('[$who 忽略非法 JSON 帧] $e');
          }
        },
        onError: (Object err) {
          stderr.writeln('[$who WS 错误] $err');
          for (final c in waiters.values) {
            if (!c.isCompleted) c.completeError(err);
          }
          waiters.clear();
        },
        onDone: () {
          final msg = ws.closeCode == 4426
              ? '[$who WS 关闭 4426] 服务器要求升级客户端'
              : '[$who WS 关闭] code=${ws.closeCode}';
          for (final c in waiters.values) {
            if (!c.isCompleted) c.completeError(StateError(msg));
          }
          waiters.clear();
        },
      );
    }

    Future<Map<String, dynamic>> waitForMsg(
      String id,
      Map<String, Map<String, dynamic>> inbox,
      Map<String, Completer<Map<String, dynamic>>> waiters,
    ) {
      final existing = inbox.remove(id);
      if (existing != null) return Future.value(existing);
      final c = Completer<Map<String, dynamic>>();
      waiters[id] = c;
      return c.future.timeout(
        const Duration(seconds: 10),
        onTimeout: () {
          waiters.remove(id);
          throw TimeoutException('等待消息 $id 超时');
        },
      );
    }

    attachListener(bobWs, userB, bobInbox, bobWaiters);
    attachListener(aliceWs, userA, aliceInbox, aliceWaiters);
    print('2. 双方 WebSocket 已连接');

    final bobBundle = await aliceApi.fetchKeys(userB);
    await alice.establishSession(userB, bobBundle);
    const msg1 = '你好 Bob，这是端到端加密的第一条消息';
    final c1 = await alice.encrypt(userB, msg1);
    final id1 = 'm1-${DateTime.now().microsecondsSinceEpoch}';
    aliceWs.add(jsonEncode({
      'type': 'message',
      'to': userB,
      'id': id1,
      'ciphertext': c1,
    }));
    final got1 = await waitForMsg(id1, bobInbox, bobWaiters);
    final p1 = await bob.decrypt(
      got1['from'] as String,
      got1['ciphertext'] as String,
      peerDeviceId: (got1['from_device_id'] as num?)?.toInt(),
    );
    final ok1 = p1 == msg1;
    print('3. $userB 解密得到: "$p1"  ${ok1 ? 'OK' : 'MISMATCH'}');

    const msg2 = '收到！回复也加密了';
    final c2 = await bob.encrypt(userA, msg2);
    final id2 = 'm2-${DateTime.now().microsecondsSinceEpoch}';
    bobWs.add(jsonEncode({
      'type': 'message',
      'to': userA,
      'id': id2,
      'ciphertext': c2,
    }));
    final got2 = await waitForMsg(id2, aliceInbox, aliceWaiters);
    final p2 = await alice.decrypt(
      got2['from'] as String,
      got2['ciphertext'] as String,
      peerDeviceId: (got2['from_device_id'] as num?)?.toInt(),
    );
    final ok2 = p2 == msg2;
    print('4. $userA 解密回复: "$p2"  ${ok2 ? 'OK' : 'MISMATCH'}');

    const msg3 = '第三条：连续 ratchet 验证';
    final c3 = await alice.encrypt(userB, msg3);
    final id3 = 'm3-${DateTime.now().microsecondsSinceEpoch}';
    aliceWs.add(jsonEncode({
      'type': 'message',
      'to': userB,
      'id': id3,
      'ciphertext': c3,
    }));
    final got3 = await waitForMsg(id3, bobInbox, bobWaiters);
    final p3 =
        await bob.decrypt(got3['from'] as String, got3['ciphertext'] as String);
    final ok3 = p3 == msg3;
    print('5. $userB 解密第三条: "$p3"  ${ok3 ? 'OK' : 'MISMATCH'}');

    final wire = got3['ciphertext'] as String;
    final wirePlain = utf8.decode(base64Decode(wire), allowMalformed: true);
    final isCiphertext = !wirePlain.contains('连续 ratchet');
    print('6. 服务端看到的密文不含明文: $isCiphertext (ciphertext 长度 ${wire.length})');

    final allOk = ok1 && ok2 && ok3 && isCiphertext;
    print('\n===== 端到端加密聊天验证 ${allOk ? '全部通过' : '存在失败'} =====');
    exitCode = allOk ? 0 : 1;
  } finally {
    await aliceWs?.close();
    await bobWs?.close();
    LibSignal.cleanup();
  }
}
