import 'package:flutter/material.dart';

import '../api.dart';
import '../chat_client.dart';
import 'home_page.dart';
import 'unlock_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _server = TextEditingController(text: 'http://127.0.0.1:8000');
  bool _loading = false;
  bool _restoring = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _tryRestore();
  }

  /// 冷启动检查已保存的登录态：以锁定态创建客户端并进入解锁页，
  /// 在不触碰本地密钥与数据库的前提下保持 WebSocket 监听，以便锁屏期间也能收到无内容泄露的新消息通知。
  Future<void> _tryRestore() async {
    final saved = await ChatClient.readSavedSession();
    if (!mounted) return;
    if (saved != null) {
      final client = await ChatClient.createLocked(
        base: saved.base,
        username: saved.username,
        token: saved.token,
      );
      if (!mounted) {
        client.dispose();
        return;
      }
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => HomePage(client: client)),
      );
    } else {
      setState(() => _restoring = false);
    }
  }

  void _goToUnlock(SavedSessionInfo sessionInfo, {required bool allowOffline}) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => UnlockPage(
          username: sessionInfo.username,
          onUnlocked: (unlockContext, vaultSession) async {
            try {
              final client = await ChatClient.openUnlocked(
                base: sessionInfo.base,
                username: sessionInfo.username,
                token: sessionInfo.token,
                vaultSession: vaultSession,
                allowOffline: allowOffline,
              );
              if (!unlockContext.mounted) {
                client.dispose();
                return;
              }
              Navigator.of(unlockContext).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => HomePage(client: client)),
                (route) => false,
              );
            } on ApiException catch (e) {
              if (e.isUnauthorized) {
                await ChatClient.clearSavedSession();
                if (!unlockContext.mounted) return;
                Navigator.of(unlockContext).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const LoginPage()),
                  (route) => false,
                );
                return;
              }
              rethrow;
            }
          },
          onSwitchAccount: (unlockContext) async {
            await ChatClient.clearSavedSession();
            if (!unlockContext.mounted) return;
            Navigator.of(unlockContext).pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const LoginPage()),
              (route) => false,
            );
          },
        ),
      ),
    );
  }

  @override
  void dispose() {
    _username.dispose();
    _password.dispose();
    _server.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final saved = await ChatClient.authenticateAndSave(
        _server.text.trim(),
        _username.text.trim(),
        _password.text,
      );
      if (!mounted) return;
      _goToUnlock(saved, allowOffline: false);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_restoring) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    return Scaffold(
      appBar: AppBar(title: const Text('端到端加密聊天')),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextField(
                  controller: _server,
                  decoration: const InputDecoration(
                    labelText: '服务器地址',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _username,
                  decoration: const InputDecoration(
                    labelText: '用户名',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  obscureText: true,
                  decoration: const InputDecoration(
                    labelText: '密码',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => _login(),
                ),
                const SizedBox(height: 24),
                if (_error != null) ...[
                  Text(
                    _error!,
                    style: TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                  const SizedBox(height: 12),
                ],
                FilledButton(
                  onPressed: _loading ? null : _login,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                  ),
                  child: _loading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('登录'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
