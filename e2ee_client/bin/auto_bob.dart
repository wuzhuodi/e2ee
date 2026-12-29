import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:libsignal/libsignal.dart';

import 'package:e2ee_client/api.dart';
import 'package:e2ee_client/crypto.dart';

/// 自动化 bob 客户端：登录、连接，收到消息后自动回复。
///
/// 处理要点：
/// - 捕获 LibSignalException，不因单条消息解密失败而崩溃
/// - 身份钥变化（untrustedIdentity）时：打印提示并清除本地旧会话，
///   下次收到消息会重新用新公钥建会话（开发测试用的「自动接受」策略）
Future<void> main() async {
  await LibSignal.init();
  final base = 'http://127.0.0.1:8000';
  final wsBase = 'ws://127.0.0.1:8000';

  final api = await Api.login(base, 'bob', 'bob-pass-123');
  final crypto = CryptoSession('bob');
  await api.uploadKeys(await crypto.generateBundle());

  final ws = await WebSocket.connect(
    '$wsBase/ws',
    headers: {'Authorization': 'Bearer ${api.token}'},
  );
  print('[bob] 已登录并连接，等待消息...');

  var n = 0;
  ws.listen((data) async {
    final msg = jsonDecode(data as String) as Map<String, dynamic>;
    if (msg['type'] != 'message') return;
    final from = msg['from'] as String;

    String plaintext;
    try {
      plaintext = await crypto.decrypt(from, msg['ciphertext'] as String);
    } on LibSignalException catch (e) {
      if (e.code == LibSignalErrorCode.untrustedIdentity) {
        print('[bob] ⚠ $from 身份钥已变化，清除旧会话，等待重新建会话');
        await crypto.sessionStore.deleteAllSessions(from);
        // 重新用对方最新公钥建会话
        final bundle = await api.fetchKeys(from);
        await crypto.establishSession(from, bundle);
      }
      // 忽略这条无法解密的消息，继续运行
      print('[bob] 解密失败已忽略: ${e.code}');
      return;
    } catch (e) {
      print('[bob] 解密异常已忽略: $e');
      return;
    }

    print('[bob] 收到 $from: $plaintext');
    if (msg['offline'] == true) {
      ws.add(jsonEncode({'type': 'ack', 'ids': [msg['id']]}));
    }

    // 自动回复
    n++;
    if (!await crypto.hasSession(from)) {
      final bundle = await api.fetchKeys(from);
      await crypto.establishSession(from, bundle);
    }
    final reply = await crypto.encrypt(from, '收到！这是自动回复 #$n');
    ws.add(jsonEncode({
      'type': 'message',
      'to': from,
      'id': 'auto-${DateTime.now().microsecondsSinceEpoch}',
      'ciphertext': reply,
    }));
  });

  await Completer<void>().future;
}
