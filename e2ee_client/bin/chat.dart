import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:libsignal/libsignal.dart';

import 'package:e2ee_client/api.dart';
import 'package:e2ee_client/crypto.dart';

Future<void> main(List<String> args) async {
  if (args.length < 2) {
    stderr.writeln('用法: dart run bin/chat.dart <用户名> <密码> [服务器地址]');
    exit(1);
  }
  final username = args[0];
  final password = args[1];
  final base = args.length >= 3 ? args[2] : 'http://127.0.0.1:8000';
  final wsBase = base.replaceFirst('http', 'ws');

  await LibSignal.init();

  // 登录
  final api = await Api.login(base, username, password);
  stdout.writeln('[$username] 登录成功');

  // 生成密钥 + 上传公钥包
  final crypto = CryptoSession(username);
  final bundle = await crypto.generateBundle();
  await api.uploadKeys(bundle);
  stdout.writeln('[$username] 公钥包已上传');

  // 连接 WebSocket（通过 Authorization 头鉴权）
  final ws = await WebSocket.connect(
    '$wsBase/ws',
    headers: {'Authorization': 'Bearer ${api.token}'},
  );
  stdout.writeln('[$username] WebSocket 已连接');
  stdout.writeln('输入 "@<用户名> <消息>" 发送，例如 "@bob 你好"；输入 quit 退出');

  // 接收消息
  ws.listen((data) async {
    final msg = jsonDecode(data as String) as Map<String, dynamic>;
    if (msg['type'] == 'message') {
      try {
        final plaintext = await crypto.decrypt(
          msg['from'] as String,
          msg['ciphertext'] as String,
        );
        stdout.writeln('\n[${msg['from']}] $plaintext');
        if (msg['offline'] == true) {
          ws.add(jsonEncode({'type': 'ack', 'ids': [msg['id']]}));
        }
      } catch (e) {
        stdout.writeln('\n[解密失败] $e');
      }
    }
  });

  // 发送消息（交互循环）
  await for (final line in stdin
      .transform(utf8.decoder)
      .transform(const LineSplitter())) {
    final trimmed = line.trim();
    if (trimmed.isEmpty) continue;
    if (trimmed == 'quit' || trimmed == 'exit') break;
    if (trimmed.startsWith('@')) {
      final space = trimmed.indexOf(' ');
      if (space < 0) {
        stdout.writeln('格式: @用户名 消息');
        continue;
      }
      final to = trimmed.substring(1, space);
      final text = trimmed.substring(space + 1);
      try {
        if (!crypto.hasSession(to)) {
          final peerBundle = await api.fetchKeys(to);
          await crypto.establishSession(to, peerBundle);
        }
        final b64 = await crypto.encrypt(to, text);
        ws.add(jsonEncode({
          'type': 'message',
          'to': to,
          'id': _genId(),
          'ciphertext': b64,
        }));
        stdout.writeln('[我 → $to] $text');
      } catch (e) {
        stdout.writeln('[发送失败] $e');
      }
    } else {
      stdout.writeln('格式: @用户名 消息');
    }
  }

  await ws.close();
  LibSignal.cleanup();
  stdout.writeln('[$username] 已退出');
}

String _genId() {
  final r = Random.secure();
  return '${DateTime.now().microsecondsSinceEpoch}-${r.nextInt(0xFFFFFF)}';
}
