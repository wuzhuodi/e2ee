import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:libsignal/libsignal.dart';

import 'package:e2ee_client/api.dart';
import 'package:e2ee_client/crypto.dart';

/// 端到端加密聊天验证：alice/bob 两个独立加密会话，通过真实 HTTP + WebSocket 互通。
Future<void> main() async {
  await LibSignal.init();
  final base = 'http://127.0.0.1:8000';
  final wsBase = 'ws://127.0.0.1:8000';

  // 1. 双方登录 + 生成密钥 + 上传公钥包
  final aliceApi = await Api.login(base, 'alice', 'alice-pass-123');
  final bobApi = await Api.login(base, 'bob', 'bob-pass-123');
  final alice = CryptoSession('alice');
  final bob = CryptoSession('bob');
  await aliceApi.uploadKeys(await alice.generateBundle());
  await bobApi.uploadKeys(await bob.generateBundle());
  print('1. alice/bob 各自登录、生成密钥并上传公钥包');

  // 2. 双方连接 WebSocket（通过 Authorization 头鉴权，仅收集 type == 'message' 帧）
  final aliceWs = await WebSocket.connect(
    '$wsBase/ws',
    headers: {'Authorization': 'Bearer ${aliceApi.token}'},
  );
  final bobWs = await WebSocket.connect(
    '$wsBase/ws',
    headers: {'Authorization': 'Bearer ${bobApi.token}'},
  );
  final bobInbox = <Map<String, dynamic>>[];
  final aliceInbox = <Map<String, dynamic>>[];
  bobWs.listen((d) {
    final m = jsonDecode(d as String) as Map<String, dynamic>;
    if (m['type'] == 'message') bobInbox.add(m);
  });
  aliceWs.listen((d) {
    final m = jsonDecode(d as String) as Map<String, dynamic>;
    if (m['type'] == 'message') aliceInbox.add(m);
  });
  await Future.delayed(const Duration(milliseconds: 300));
  print('2. 双方 WebSocket 已连接');

  // 3. alice 获取 bob 公钥包 -> 建会话 -> 加密发送
  final bobBundle = await aliceApi.fetchKeys('bob');
  await alice.establishSession('bob', bobBundle);
  final msg1 = '你好 Bob，这是端到端加密的第一条消息';
  final c1 = await alice.encrypt('bob', msg1);
  aliceWs.add(jsonEncode({
    'type': 'message', 'to': 'bob', 'id': 'm1', 'ciphertext': c1,
  }));
  await Future.delayed(const Duration(milliseconds: 500));
  final got1 = bobInbox.last;
  final p1 = await bob.decrypt(got1['from'] as String, got1['ciphertext'] as String);
  final ok1 = p1 == msg1;
  print('3. bob 解密得到: "$p1"  ${ok1 ? '✓' : '✗ 不匹配!'}');

  // 4. bob 回复（此时 bob 已通过 PreKeySignalMessage 自动建会话）
  final msg2 = '收到！我是 Bob，回复也加密了';
  final c2 = await bob.encrypt('alice', msg2);
  bobWs.add(jsonEncode({
    'type': 'message', 'to': 'alice', 'id': 'm2', 'ciphertext': c2,
  }));
  await Future.delayed(const Duration(milliseconds: 500));
  final got2 = aliceInbox.last;
  final p2 = await alice.decrypt(got2['from'] as String, got2['ciphertext'] as String);
  final ok2 = p2 == msg2;
  print('4. alice 解密 bob 回复: "$p2"  ${ok2 ? '✓' : '✗ 不匹配!'}');

  // 5. 再来一轮验证 Double Ratchet 持续推进
  final msg3 = '第三条：连续 ratchet 验证';
  final c3 = await alice.encrypt('bob', msg3);
  aliceWs.add(jsonEncode({
    'type': 'message', 'to': 'bob', 'id': 'm3', 'ciphertext': c3,
  }));
  await Future.delayed(const Duration(milliseconds: 500));
  final got3 = bobInbox.last;
  final p3 = await bob.decrypt(got3['from'] as String, got3['ciphertext'] as String);
  final ok3 = p3 == msg3;
  print('5. bob 解密第三条: "$p3"  ${ok3 ? '✓' : '✗ 不匹配!'}');

  // 6. 抓包验证：服务端看到的是密文（ciphertext 不是明文 base64）
  final wire = got3['ciphertext'] as String;
  final wirePlain = utf8.decode(base64Decode(wire), allowMalformed: true);
  final isCiphertext = !wirePlain.contains('连续 ratchet');
  print('6. 服务端看到的密文不含明文: $isCiphertext ✓ (ciphertext 长度 ${wire.length})');

  final allOk = ok1 && ok2 && ok3 && isCiphertext;
  print('\n===== 端到端加密聊天验证 ${allOk ? '全部通过 ✓' : '存在失败 ✗'} =====');

  await aliceWs.close();
  await bobWs.close();
  LibSignal.cleanup();
  exit(allOk ? 0 : 1);
}
