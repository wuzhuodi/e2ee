import 'package:flutter/material.dart';

import '../chat_client.dart';
import 'chat_page.dart';
import 'login_page.dart';
import 'settings_page.dart';
import 'unlock_page.dart';

class HomePage extends StatefulWidget {
  const HomePage({super.key, required this.client});

  final ChatClient client;

  @override
  State<HomePage> createState() => _HomePageState();
}

class _HomePageState extends State<HomePage> with WidgetsBindingObserver {
  bool _wasLocked = false;

  @override
  void initState() {
    super.initState();
    _wasLocked = widget.client.isLocked;
    WidgetsBinding.instance.addObserver(this);
    widget.client.addListener(_onClientChanged);
  }

  @override
  void dispose() {
    widget.client.removeListener(_onClientChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onClientChanged() {
    final nowLocked = widget.client.isLocked;
    if (nowLocked && !_wasLocked && mounted) {
      // 若锁定发生时栈顶还有聊天页/设置页/弹窗，自动退回根路由以立即展示解锁页
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !widget.client.isLocked) return;
        Navigator.of(context).popUntil((route) => route.isFirst);
      });
    }
    _wasLocked = nowLocked;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      widget.client.onAppPaused();
    } else if (state == AppLifecycleState.resumed) {
      widget.client.onAppResumed();
    }
  }

  Future<void> _showCreateMenu() async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person_add_outlined),
              title: const Text('发起单聊'),
              onTap: () => Navigator.pop(ctx, 'dm'),
            ),
            ListTile(
              leading: const Icon(Icons.group_add_outlined),
              title: const Text('创建群聊'),
              onTap: () => Navigator.pop(ctx, 'group'),
            ),
          ],
        ),
      ),
    );
    if (!mounted || choice == null) return;
    if (choice == 'dm') {
      await _newChat();
    } else if (choice == 'group') {
      await _newGroup();
    }
  }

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

  Future<void> _newGroup() async {
    final nameCtrl = TextEditingController();
    final membersCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('创建加密群聊'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: nameCtrl,
              autofocus: true,
              decoration: const InputDecoration(
                labelText: '群名称',
                hintText: '例如：测试群',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: membersCtrl,
              decoration: const InputDecoration(
                labelText: '成员用户名（逗号或空格分隔）',
                hintText: '例如：2, 3（自动包含自己）',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('创建'),
          ),
        ],
      ),
    );
    final groupName = nameCtrl.text.trim();
    final rawMembers = membersCtrl.text;
    nameCtrl.dispose();
    membersCtrl.dispose();

    if (ok != true || !mounted) return;
    final members = rawMembers
        .split(RegExp(r'[,，\s]+'))
        .map((e) => e.trim())
        .where((e) => e.isNotEmpty)
        .toList();
    if (groupName.isEmpty || members.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('请填写群名称和至少一位其他成员')),
      );
      return;
    }

    try {
      final group = await widget.client.createGroup(groupName, members);
      if (!mounted) return;
      Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ChatPage(
            client: widget.client,
            peer: group.conversationId,
          ),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('创建群聊失败: $e')),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.client,
      builder: (context, _) {
        if (widget.client.isLocked) {
          return UnlockPage(
            username: widget.client.username,
            title: '应用已锁定',
            onUnlocked: (_, session) => widget.client.unlockWithSession(session),
            onSwitchAccount: (unlockContext) async {
              final client = widget.client;
              await client.logout();
              if (!unlockContext.mounted) return;
              Navigator.of(unlockContext).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => const LoginPage()),
                (route) => false,
              );
              WidgetsBinding.instance.addPostFrameCallback((_) {
                client.dispose();
              });
            },
          );
        }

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
              IconButton(
                icon: const Icon(Icons.lock_outline),
                tooltip: '立即锁定',
                onPressed: () => widget.client.lock(),
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: connected ? '刷新群组' : '重新连接',
                onPressed: () {
                  if (!connected) {
                    widget.client.reconnectNow();
                  } else {
                    widget.client.refreshGroups();
                  }
                },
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
                            color:
                                Theme.of(context).colorScheme.onErrorContainer,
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
                                color: Theme.of(context)
                                    .colorScheme
                                    .onErrorContainer,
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
                    ? const Center(child: Text('暂无会话，点右下角 + 开始单聊或群聊'))
                    : ListView.builder(
                        itemCount: contacts.length,
                        itemBuilder: (context, i) {
                          final peer = contacts[i];
                          final isGroup = ChatClient.isGroupConversation(peer);
                          final group = widget.client.groupOf(peer);
                          final title = widget.client.conversationTitle(peer);
                          final last = widget.client.lastPreviewOf(peer);
                          final hasKeyWarn = !isGroup &&
                              widget.client.pendingSafetyNumber(peer) != null;
                          return ListTile(
                            leading: CircleAvatar(
                              child: Icon(isGroup ? Icons.group : Icons.person),
                            ),
                            title: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    isGroup && group != null
                                        ? '$title (${group.members.length})'
                                        : title,
                                  ),
                                ),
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
            onPressed: _showCreateMenu,
            child: const Icon(Icons.add),
          ),
        );
      },
    );
  }
}
