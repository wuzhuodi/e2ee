import 'package:flutter/material.dart';

import '../chat_client.dart';
import 'chat_page.dart';
import 'settings_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.client});

  final ChatClient client;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> {
  Future<void> _newChat() async {
    final ctrl = TextEditingController();
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('新聊天'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          decoration: const InputDecoration(labelText: '对方用户名'),
          onSubmitted: (_) => Navigator.pop(ctx, ctrl.text.trim()),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, ctrl.text.trim()),
            child: const Text('确定'),
          ),
        ],
      ),
    );
    ctrl.dispose();
    if (name != null && name.isNotEmpty) {
      widget.client.addContact(name);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.client,
      builder: (context, _) {
        final contacts = widget.client.contacts;
        final connected = widget.client.connected;
        final reconnecting = widget.client.reconnecting;
        final kicked = widget.client.kickedByOtherDevice;
        return Scaffold(
          appBar: AppBar(
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.client.username),
                const SizedBox(width: 8),
                Icon(
                  Icons.circle,
                  size: 10,
                  color: connected ? Colors.green : Colors.orange,
                ),
              ],
            ),
            actions: [
              if (!connected)
                IconButton(
                  icon: const Icon(Icons.refresh),
                  tooltip: '重新连接',
                  onPressed: () => widget.client.reconnectNow(),
                ),
              IconButton(
                icon: const Icon(Icons.settings),
                onPressed: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => SettingsPage(client: widget.client),
                  ),
                ),
              ),
            ],
          ),
          body: Column(
            children: [
              if (!connected)
                Material(
                  color: Theme.of(context).colorScheme.errorContainer,
                  child: InkWell(
                    onTap: () => widget.client.reconnectNow(),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 8,
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.cloud_off,
                            size: 16,
                            color: Theme.of(context).colorScheme.onErrorContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              kicked
                                  ? '该账号已在其他设备登录（点此重新接管）'
                                  : reconnecting
                                      ? '连接已断开，正在重连（点此重试）'
                                      : '未连接到服务器（点此重试）',
                              style: TextStyle(
                                color: Theme.of(context).colorScheme.onErrorContainer,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: contacts.isEmpty
                    ? const Center(child: Text('暂无会话，点右下角 + 开始新聊天'))
                    : ListView.builder(
                        itemCount: contacts.length,
                        itemBuilder: (context, i) {
                          final peer = contacts[i];
                          final last = widget.client.lastPreviewOf(peer);
                          final hasKeyWarn =
                              widget.client.pendingSafetyNumber(peer) != null;
                          return ListTile(
                            leading: const CircleAvatar(child: Icon(Icons.person)),
                            title: Row(
                              children: [
                                Expanded(child: Text(peer)),
                                if (hasKeyWarn)
                                  const Icon(
                                    Icons.warning_amber,
                                    size: 18,
                                    color: Colors.orange,
                                  ),
                              ],
                            ),
                            subtitle: Text(
                              last,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            onTap: () => Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ChatPage(
                                  client: widget.client,
                                  peer: peer,
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            onPressed: _newChat,
            child: const Icon(Icons.add),
          ),
        );
      },
    );
  }
}
