import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:e2ee_client/api.dart';
import 'package:e2ee_client/crypto.dart';
import 'package:libsignal/libsignal.dart';

String _readPasswordSecurely(String username) {
  final fromEnv = Platform.environment['E2EE_PASSWORD'];
  if (fromEnv != null && fromEnv.isNotEmpty) {
    return fromEnv;
  }
  if (!stdin.hasTerminal) {
    return (stdin.readLineSync(encoding: utf8) ?? '').trim();
  }
  stdout.write('请输入 $username 的密码（不会回显）: ');
  final prevEcho = stdin.echoMode;
  try {
    stdin.echoMode = false;
    final line = stdin.readLineSync(encoding: utf8) ?? '';
    stdout.writeln();
    return line;
  } finally {
    stdin.echoMode = prevEcho;
  }
}

Future<void> main(List<String> args) async {
  if (args.isEmpty) {
    stderr.writeln(
      '用法: dart run bin/chat.dart <用户名> [服务器地址]\n'
      '密码请通过交互式隐藏输入或环境变量 E2EE_PASSWORD 提供（禁止在命令行参数传入明文密码）。',
    );
    exit(1);
  }
  final username = args[0].trim();
  final base = (args.length >= 2
          ? args[1]
          : (Platform.environment['E2EE_BASE'] ?? 'http://127.0.0.1:8000'))
      .trim()
      .replaceAll(RegExp(r'/+$'), '');
  final password = _readPasswordSecurely(username);
  if (password.isEmpty) {
    stderr.writeln('密码不能为空');
    exit(1);
  }

  final wsUri = Api.buildWsUri(base);
  await LibSignal.init();

  try {
    final api = await Api.login(base, username, password);
    stdout.writeln('[$username] 登录成功');

    final crypto = CryptoSession(username);
    final bundle = await crypto.generateBundle();
    await api.uploadKeys(bundle);
    stdout.writeln('[$username] 公钥包已上传');

    final ws = await WebSocket.connect(
      wsUri.toString(),
      headers: api.wsHeaders,
    ).timeout(Api.defaultTimeout);
    stdout.writeln('[$username] WebSocket 已连接 ($wsUri)');
    stdout.writeln('输入 "@<用户名> <消息>" 发送，例如 "@bob 你好"；输入 quit 退出');

    var wsClosed = false;
    var inboundQueue = Future<void>.value();
    ws.listen(
      (data) {
        inboundQueue = inboundQueue.then((_) async {
          try {
            final decoded = jsonDecode(data as String);
            if (decoded is! Map<String, dynamic>) return;
            final msg = decoded;
            if (msg['type'] == 'error') {
              stdout.writeln('\n[服务端提示] ${msg['detail'] ?? msg}');
              return;
            }
            if (msg['type'] == 'message') {
              final from = msg['from'] as String?;
              final ct = msg['ciphertext'] as String?;
              final fromDeviceId = (msg['from_device_id'] as num?)?.toInt();
              if (from == null || ct == null) return;
              try {
                final plaintext = await crypto.decrypt(
                  from,
                  ct,
                  peerDeviceId: fromDeviceId,
                );
                stdout.writeln('\n[$from] $plaintext');
                if (msg['id'] != null) {
                  ws.add(jsonEncode({'type': 'ack', 'ids': [msg['id']]}));
                }
              } on LibSignalException catch (e) {
                stdout.writeln('\n[解密失败(${e.code})，已跳过损坏或过期消息]');
                if (e.code != LibSignalErrorCode.untrustedIdentity &&
                    msg['id'] != null) {
                  ws.add(jsonEncode({'type': 'ack', 'ids': [msg['id']]}));
                }
              } catch (e) {
                stdout.writeln('\n[处理消息失败，已确认跳过] $e');
                if (msg['id'] != null) {
                  ws.add(jsonEncode({'type': 'ack', 'ids': [msg['id']]}));
                }
              }
            }
          } catch (e) {
            stdout.writeln('\n[处理消息失败] $e');
          }
        });
      },
      onError: (Object err) {
        wsClosed = true;
        stderr.writeln('\n[WebSocket 错误] $err');
      },
      onDone: () {
        wsClosed = true;
        if (ws.closeCode == 4426) {
          stderr.writeln('\n[连接关闭 4426] 服务器已开启强制屏幕保护，客户端版本/能力不足');
        } else {
          stdout.writeln('\n[WebSocket 已断开] code=${ws.closeCode}');
        }
      },
    );

    await for (final line in stdin
        .transform(utf8.decoder)
        .transform(const LineSplitter())) {
      if (wsClosed) break;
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
          if (!await crypto.hasSession(to)) {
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
          stdout.writeln('[我 -> $to] $text');
        } catch (e) {
          stdout.writeln('[发送失败] $e');
        }
      } else {
        stdout.writeln('格式: @用户名 消息');
      }
    }

    await ws.close();
    stdout.writeln('[$username] 已退出');
  } finally {
    LibSignal.cleanup();
  }
}

String _genId() {
  final r = Random.secure();
  return '${DateTime.now().microsecondsSinceEpoch}-${r.nextInt(0xFFFFFF)}';
}
