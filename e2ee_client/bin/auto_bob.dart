import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:e2ee_client/api.dart';
import 'package:e2ee_client/crypto.dart';
import 'package:libsignal/libsignal.dart';

/// 自动化回复客户端（通过环境变量配置目标服务器与凭据，绝不硬编码明文密码）：
///   E2EE_BASE=http://127.0.0.1:8000
///   E2EE_USER=bob
///   E2EE_PASS=...
Future<void> main() async {
  final env = Platform.environment;
  final base = (env['E2EE_BASE'] ?? 'http://127.0.0.1:8000')
      .trim()
      .replaceAll(RegExp(r'/+$'), '');
  final username = (env['E2EE_USER'] ?? '').trim();
  final password = env['E2EE_PASS'] ?? '';
  if (username.isEmpty || password.isEmpty) {
    stderr.writeln('请先通过环境变量 E2EE_USER 和 E2EE_PASS 提供登录凭据（可选 E2EE_BASE）');
    exit(2);
  }

  await LibSignal.init();
  final api = await Api.login(base, username, password);
  final crypto = CryptoSession(username);
  await api.uploadKeys(await crypto.generateBundle());

  final ws = await WebSocket.connect(
    Api.buildWsUri(base).toString(),
    headers: api.wsHeaders,
  ).timeout(Api.defaultTimeout);
  print('[$username] 已登录并连接，等待消息...');

  final done = Completer<void>();
  var n = 0;
  var inboundQueue = Future<void>.value();
  ws.listen(
    (data) {
      // 串行化入站消息处理，防止批量离线消息并发触发 untrustedIdentity 会话重置与 OPK 误耗
      inboundQueue = inboundQueue.then((_) async {
        try {
          final decoded = jsonDecode(data as String);
          if (decoded is! Map<String, dynamic>) return;
          final msg = decoded;
          if (msg['type'] == 'error') {
            stderr.writeln('[$username] 服务端错误: ${msg['detail'] ?? msg}');
            return;
          }
          if (msg['type'] != 'message') return;
          final from = msg['from'] as String?;
          final ct = msg['ciphertext'] as String?;
          final fromDeviceId = (msg['from_device_id'] as num?)?.toInt();
          if (from == null || from.isEmpty || ct == null || ct.isEmpty) return;

          String plaintext;
          try {
            plaintext = await crypto.decrypt(
              from,
              ct,
              peerDeviceId: fromDeviceId,
            );
          } on LibSignalException catch (e) {
            if (e.code == LibSignalErrorCode.untrustedIdentity) {
              print('[$username] 警告: $from 身份钥已变化，重置本地会话并用最新公钥重建后重试解密');
              await crypto.resetSession(from);
              final bundle = await api.fetchKeys(from);
              await crypto.establishSession(from, bundle);
              try {
                plaintext = await crypto.decrypt(
                  from,
                  ct,
                  peerDeviceId: fromDeviceId,
                );
              } catch (retryErr) {
                print('[$username] 重建会话后重试解密仍失败，确认跳过该旧消息: $retryErr');
                if (msg['id'] != null) {
                  ws.add(jsonEncode({'type': 'ack', 'ids': [msg['id']]}));
                }
                return;
              }
            } else {
              print('[$username] 不可恢复解密失败(${e.code})，确认丢弃毒丸消息');
              if (msg['id'] != null) {
                ws.add(jsonEncode({'type': 'ack', 'ids': [msg['id']]}));
              }
              return;
            }
          } catch (e) {
            print('[$username] 不可恢复解密异常($e)，确认丢弃毒丸消息');
            if (msg['id'] != null) {
              ws.add(jsonEncode({'type': 'ack', 'ids': [msg['id']]}));
            }
            return;
          }

          print('[$username] 收到 $from: $plaintext');
          if (msg['id'] != null) {
            ws.add(jsonEncode({'type': 'ack', 'ids': [msg['id']]}));
          }

          n++;
          if (!await crypto.hasSession(from, peerDeviceId: fromDeviceId)) {
            final bundle = await api.fetchKeys(from);
            await crypto.establishSession(from, bundle);
          }
          final reply = await crypto.encrypt(
            from,
            '收到！这是自动回复 #$n',
            peerDeviceId: fromDeviceId,
          );
          ws.add(jsonEncode({
            'type': 'message',
            'to': from,
            'id': 'auto-${DateTime.now().microsecondsSinceEpoch}',
            'ciphertext': reply,
          }));
        } catch (e) {
          stderr.writeln('[$username] 处理入站帧异常已忽略: $e');
        }
      });
    },
    onError: (Object err) {
      stderr.writeln('[$username] WebSocket 连接错误: $err');
      if (!done.isCompleted) done.complete();
    },
    onDone: () {
      if (ws.closeCode == 4426) {
        stderr.writeln('[$username] 服务端拒绝连接 (4426)：需要支持最新强制屏幕保护与水印能力');
      } else {
        stderr.writeln('[$username] WebSocket 已关闭 (code=${ws.closeCode})');
      }
      if (!done.isCompleted) done.complete();
    },
  );

  await done.future;
  LibSignal.cleanup();
}
