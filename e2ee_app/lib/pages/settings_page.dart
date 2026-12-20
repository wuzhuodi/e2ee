import 'package:flutter/material.dart';

import '../chat_client.dart';
import 'login_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.client});

  final ChatClient client;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _loggingOut = false;

  Future<void> _logout() async {
    if (_loggingOut) return;
    setState(() => _loggingOut = true);

    final client = widget.client;
    await client.logout();
    if (!mounted) return;

    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
    // 等旧页面树（HomePage / SettingsPage）卸载后再 dispose ChangeNotifier
    WidgetsBinding.instance.addPostFrameCallback((_) {
      client.dispose();
    });
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('设置')),
      body: ListView(
        children: [
          ListTile(
            leading: const Icon(Icons.person),
            title: const Text('用户名'),
            trailing: Text(widget.client.username),
          ),
          const Divider(),
          const ListTile(
            leading: Icon(Icons.info_outline),
            title: Text('关于'),
            subtitle: Text(
              '端到端加密聊天 · 个人学习版\n'
              'Signal 协议 (X3DH + Double Ratchet)\n'
              '服务器不保存明文与聊天历史',
            ),
          ),
          const Divider(),
          ListTile(
            enabled: !_loggingOut,
            leading: const Icon(Icons.logout, color: Colors.red),
            title: Text(
              _loggingOut ? '正在登出...' : '登出',
              style: const TextStyle(color: Colors.red),
            ),
            onTap: _logout,
          ),
        ],
      ),
    );
  }
}
