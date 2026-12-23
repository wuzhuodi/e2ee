import 'dart:ui';

import 'package:flutter/material.dart';

import '../api.dart';
import '../app_info.dart';
import '../chat_client.dart';
import '../error_utils.dart';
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
  bool _privacyBlurActive = false;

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
    if (nowLocked != _wasLocked && _privacyBlurActive && mounted) {
      setState(() => _privacyBlurActive = false);
    }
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
    if (state == AppLifecycleState.inactive) {
      // 仅在已解锁展示聊天内容时盖上隐私模糊遮罩，防止多任务缩略图泄露；
      // 锁定态的 UnlockPage 弹出 Face ID 也会触发 inactive，不得遮挡解锁页。
      if (!widget.client.isLocked && !_privacyBlurActive && mounted) {
        setState(() => _privacyBlurActive = true);
      }
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden) {
      if (!widget.client.isLocked && !_privacyBlurActive && mounted) {
        setState(() => _privacyBlurActive = true);
      }
      widget.client.onAppPaused();
    } else if (state == AppLifecycleState.detached) {
      widget.client.onAppDetached();
    } else if (state == AppLifecycleState.resumed) {
      if (_privacyBlurActive && mounted) {
        setState(() => _privacyBlurActive = false);
      }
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
    String? inlineError;
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final cs = Theme.of(ctx).colorScheme;
          void submit() {
            final v = ctrl.text.trim();
            if (v.isEmpty) {
              setDialogState(() => inlineError = '请输入对方用户名');
              return;
            }
            Navigator.pop(ctx, v);
          }

          return AlertDialog(
            title: const Text('新聊天'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: ctrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: '对方用户名',
                    border: OutlineInputBorder(),
                  ),
                  onSubmitted: (_) => submit(),
                ),
                if (inlineError != null) ...[
                  const SizedBox(height: 8),
                  Text(
                    inlineError!,
                    style: TextStyle(color: cs.error, fontSize: 13),
                  ),
                ],
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: submit,
                child: const Text('确定'),
              ),
            ],
          );
        },
      ),
    );
    ctrl.dispose();
    if (name != null && name.isNotEmpty) {
      widget.client.addContact(name);
    }
  }

  /// 创建加密群聊：表单校验与网络请求均在弹窗内完成，出错时不关闭弹窗。
  Future<void> _newGroup() async {
    final nameCtrl = TextEditingController();
    final membersCtrl = TextEditingController();
    var submitting = false;
    String? inlineError;

    final group = await showDialog<GroupInfo>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final cs = Theme.of(ctx).colorScheme;
          Future<void> submit() async {
            if (submitting) return;
            final groupName = nameCtrl.text.trim();
            final members = membersCtrl.text
                .split(RegExp(r'[,，\s]+'))
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList();
            if (groupName.isEmpty) {
              setDialogState(() => inlineError = '请填写群名称');
              return;
            }
            if (members.isEmpty) {
              setDialogState(() => inlineError = '请至少填写一位其他成员用户名');
              return;
            }
            setDialogState(() {
              submitting = true;
              inlineError = null;
            });
            try {
              final created = await widget.client.createGroup(groupName, members);
              if (ctx.mounted) Navigator.pop(ctx, created);
            } catch (e) {
              debugPrint('创建群聊失败: $e');
              if (ctx.mounted) {
                setDialogState(() {
                  submitting = false;
                  inlineError =
                      friendlyErrorMessage(e, fallback: '创建群聊失败，请检查网络或成员用户名');
                });
              }
            }
          }

          return AlertDialog(
            title: const Text('创建加密群聊'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    autofocus: true,
                    enabled: !submitting,
                    decoration: const InputDecoration(
                      labelText: '群名称',
                      hintText: '例如：测试群',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: membersCtrl,
                    enabled: !submitting,
                    decoration: const InputDecoration(
                      labelText: '成员用户名（逗号或空格分隔）',
                      hintText: '例如：2, 3（自动包含自己）',
                      border: OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => submit(),
                  ),
                  if (inlineError != null) ...[
                    const SizedBox(height: 8),
                    Text(
                      inlineError!,
                      style: TextStyle(color: cs.error, fontSize: 13),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: submitting ? null : () => Navigator.pop(ctx),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: submitting ? null : submit,
                child: submitting
                    ? const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('创建'),
              ),
            ],
          );
        },
      ),
    );
    nameCtrl.dispose();
    membersCtrl.dispose();

    if (group == null || !mounted) return;
    Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => ChatPage(
          client: widget.client,
          peer: group.conversationId,
        ),
      ),
    );
  }

  String _formatLastTime(DateTime? t) {
    if (t == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(t.year, t.month, t.day);
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    if (msgDay == today) return '$hh:$mm';
    if (today.difference(msgDay).inDays == 1) return '昨天 $hh:$mm';
    final mon = t.month.toString().padLeft(2, '0');
    final day = t.day.toString().padLeft(2, '0');
    return '$mon-$day';
  }

  Widget _wrapWithPrivacyBlur(Widget child) {
    if (!_privacyBlurActive) return child;
    final cs = Theme.of(context).colorScheme;
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
          child: Container(
            color: cs.surface.withValues(alpha: 0.72),
            alignment: Alignment.center,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.lock_outline, size: 48, color: cs.primary),
                const SizedBox(height: 12),
                Text(
                  kAppName,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: widget.client,
      builder: (context, _) {
        if (widget.client.isLocked) {
          return UnlockPage(
            username: widget.client.username,
            storageId: widget.client.storageId,
            onUnlocked: (_, session) =>
                widget.client.unlockWithSession(session),
            onBeforeResetLocalData: () =>
                widget.client.clearServerConversationsQuietly(),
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
        final statusLabel = connected
            ? '在线'
            : reconnecting
                ? '重连中'
                : '离线';
        final statusColor = connected ? cs.primary : cs.tertiary;

        final scaffold = Scaffold(
          appBar: AppBar(
            title: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: Text(
                    widget.client.username,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                const SizedBox(width: 8),
                Semantics(
                  label: connected ? '已连接服务器' : '未连接服务器',
                  child: Tooltip(
                    message: connected ? '服务器已连接' : '服务器未连接',
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.circle, size: 8, color: statusColor),
                          const SizedBox(width: 4),
                          Text(
                            statusLabel,
                            style: TextStyle(
                              fontSize: 11,
                              color: statusColor,
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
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
                tooltip: '设置',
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
                  color: cs.errorContainer,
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
                            color: cs.onErrorContainer,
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
                                color: cs.onErrorContainer,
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
                          final lastTime =
                              _formatLastTime(widget.client.lastTimeOf(peer));
                          final unread = widget.client.unreadCountOf(peer);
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
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (hasKeyWarn)
                                  Tooltip(
                                    message: '对方安全码已变更，待核对',
                                    child: Icon(
                                      Icons.warning_amber,
                                      size: 18,
                                      color: cs.tertiary,
                                    ),
                                  ),
                              ],
                            ),
                            subtitle: Text(
                              last,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                if (lastTime.isNotEmpty)
                                  Text(
                                    lastTime,
                                    style: Theme.of(context)
                                        .textTheme
                                        .labelSmall
                                        ?.copyWith(color: cs.onSurfaceVariant),
                                  ),
                                if (unread > 0) ...[
                                  const SizedBox(height: 4),
                                  Semantics(
                                    label: '$unread 条未读消息',
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: cs.primary,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Text(
                                        unread > 99 ? '99+' : '$unread',
                                        style: TextStyle(
                                          fontSize: 11,
                                          color: cs.onPrimary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            onTap: () {
                              widget.client.markConversationRead(peer);
                              Navigator.push(
                                context,
                                MaterialPageRoute(
                                  builder: (_) => ChatPage(
                                    client: widget.client,
                                    peer: peer,
                                  ),
                                ),
                              );
                            },
                          );
                        },
                      ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            tooltip: '新建单聊或群聊',
            onPressed: _showCreateMenu,
            child: const Icon(Icons.add),
          ),
        );

        return _wrapWithPrivacyBlur(scaffold);
      },
    );
  }
}
