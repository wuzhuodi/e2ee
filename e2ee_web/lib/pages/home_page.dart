import 'dart:async';
import 'dart:ui';

import 'package:material_ui/material_ui.dart';

import '../api.dart';
import '../app_info.dart';
import '../chat_client.dart';
import '../error_utils.dart';
import '../l10n/app_locale.dart';
import '../notifications.dart';
import '../update_checker.dart';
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
  static const double _wideBreakpoint = 840;

  final _searchCtrl = TextEditingController();
  String? _active;
  String _search = '';
  bool get _wide => MediaQuery.sizeOf(context).width >= _wideBreakpoint;

  Future<void> _openChat(String peer) async {
    if (!mounted) return;
    widget.client.markConversationRead(peer);
    if (_wide) {
      setState(() => _active = peer);
      return;
    }
    final promoted = await Navigator.push<bool>(
      context,
      MaterialPageRoute(
        builder: (_) => ChatPage(
          client: widget.client,
          peer: peer,
          promoteToWideBreakpoint: _wideBreakpoint,
        ),
      ),
    );
    if (!mounted) return;
    if (promoted == true) {
      if (_wide) {
        setState(() => _active = peer);
      } else if (NotificationService.instance.activeConversationId == peer) {
        NotificationService.instance.activeConversationId = null;
      }
    }
  }

  bool _wasLocked = false;
  bool _privacyBlurActive = false;

  @override
  void initState() {
    super.initState();
    _wasLocked = widget.client.isLocked;
    WidgetsBinding.instance.addObserver(this);
    widget.client.addListener(_onClientChanged);
    if (!widget.client.isLocked) {
      _scheduleStartupUpdateCheck();
    }
  }

  void _scheduleStartupUpdateCheck() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || widget.client.isLocked) return;
      unawaited(
        UpdateChecker.checkOnStartupIfNeeded(
          context,
          canShowDialog: () => mounted && !widget.client.isLocked,
        ),
      );
    });
  }

  @override
  void dispose() {
    _searchCtrl.dispose();
    widget.client.removeListener(_onClientChanged);
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  void _onClientChanged() {
    final nowLocked = widget.client.isLocked;
    if (nowLocked) {
      _active = null;
      _search = '';
      if (_searchCtrl.text.isNotEmpty) {
        _searchCtrl.clear();
      }
    }
    if (nowLocked != _wasLocked && _privacyBlurActive && mounted) {
      setState(() => _privacyBlurActive = false);
    }
    if (nowLocked && !_wasLocked && mounted) {
      // 若锁定发生时栈顶还有聊天页/设置页/弹窗，自动退回根路由以立即展示解锁页
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !widget.client.isLocked) return;
        Navigator.of(context).popUntil((route) => route.isFirst);
      });
    } else if (!nowLocked && _wasLocked && mounted) {
      _scheduleStartupUpdateCheck();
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
    final l10n = context.l10n;
    final choice = await showModalBottomSheet<String>(
      context: context,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.person_add_outlined),
              title: Text(l10n.homeMenuNewDm),
              onTap: () => Navigator.pop(ctx, 'dm'),
            ),
            ListTile(
              leading: const Icon(Icons.group_add_outlined),
              title: Text(l10n.homeMenuNewGroup),
              onTap: () => Navigator.pop(ctx, 'group'),
            ),
            if (widget.client.canShowServerUsers)
              ListTile(
                leading: const Icon(Icons.people_outline),
                title: Text(l10n.homeMenuServerMembers),
                onTap: () => Navigator.pop(ctx, 'members'),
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
    } else if (choice == 'members') {
      await _showServerMembers();
    }
  }

  Widget _buildPresenceDot(
    BuildContext context,
    bool online, {
    double size = 10,
    bool withBorder = false,
  }) {
    final cs = Theme.of(context).colorScheme;
    final color = online ? Colors.green : cs.outline;
    return Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: color,
        shape: BoxShape.circle,
        border: withBorder ? Border.all(color: cs.surface, width: 2) : null,
      ),
    );
  }

  Widget _buildAvatarWithPresence(
    BuildContext context, {
    required IconData icon,
    required bool? online,
  }) {
    final avatar = CircleAvatar(child: Icon(icon));
    if (online == null) return avatar;
    final l10n = context.l10n;
    final label = online ? l10n.commonOnline : l10n.commonOffline;
    return Semantics(
      label: label,
      child: Tooltip(
        message: label,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            avatar,
            Positioned(
              right: -1,
              bottom: -1,
              child: _buildPresenceDot(
                context,
                online,
                size: 13,
                withBorder: true,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showServerMembers() async {
    if (widget.client.connected) {
      widget.client.refreshServerDirectory().catchError((Object e) {
        debugPrint('刷新服务器成员列表失败: $e');
      });
    }
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => ListenableBuilder(
        listenable: widget.client,
        builder: (ctx, _) {
          final cs = Theme.of(ctx).colorScheme;
          final l10n = ctx.l10n;
          if (!widget.client.canShowServerUsers) {
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.visibility_off_outlined,
                      size: 40,
                      color: cs.outline,
                    ),
                    const SizedBox(height: 12),
                    Text(l10n.homeMembersDisabled),
                    const SizedBox(height: 12),
                    TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: Text(l10n.commonClose),
                    ),
                  ],
                ),
              ),
            );
          }

          final showOnline =
              widget.client.canShowOnlineStatus && widget.client.connected;
          final users = List<ServerUser>.of(widget.client.serverUsers);
          users.sort((a, b) {
            if (showOnline) {
              final aOn = widget.client.isPeerOnline(a.username) == true;
              final bOn = widget.client.isPeerOnline(b.username) == true;
              if (aOn != bOn) return aOn ? -1 : 1;
            }
            return a.username.toLowerCase().compareTo(b.username.toLowerCase());
          });
          final onlineCount = showOnline
              ? users
                    .where(
                      (u) => widget.client.isPeerOnline(u.username) == true,
                    )
                    .length
              : 0;
          final headerTitle = showOnline
              ? l10n.homeMembersHeaderOnline(onlineCount, users.length)
              : l10n.homeMembersHeaderTotal(users.length);

          return SafeArea(
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: MediaQuery.of(ctx).size.height * 0.72,
              ),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.people_outline),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            headerTitle,
                            style: Theme.of(ctx).textTheme.titleMedium,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.refresh, size: 20),
                          tooltip: l10n.homeMembersRefreshTooltip,
                          onPressed: !widget.client.connected
                              ? null
                              : () async {
                                  try {
                                    await widget.client
                                        .refreshServerDirectory();
                                  } catch (e) {
                                    if (!ctx.mounted) return;
                                    ScaffoldMessenger.of(ctx).showSnackBar(
                                      SnackBar(
                                        content: Text(
                                          friendlyErrorMessage(
                                            e,
                                            fallback:
                                                l10n.homeMembersRefreshFailed,
                                          ),
                                        ),
                                      ),
                                    );
                                  }
                                },
                        ),
                      ],
                    ),
                    const Divider(),
                    if (users.isEmpty)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 24),
                        child: Center(
                          child: Text(
                            widget.client.connected
                                ? l10n.homeMembersLoading
                                : l10n.homeMembersOfflineHint,
                            style: TextStyle(color: cs.onSurfaceVariant),
                          ),
                        ),
                      )
                    else
                      Flexible(
                        child: ListView.builder(
                          shrinkWrap: true,
                          itemCount: users.length,
                          itemBuilder: (ctx, i) {
                            final u = users[i];
                            final isMe = u.username == widget.client.username;
                            final online = widget.client.isPeerOnline(
                              u.username,
                            );
                            return ListTile(
                              leading: _buildAvatarWithPresence(
                                ctx,
                                icon: Icons.person_outline,
                                online: online,
                              ),
                              title: Text(
                                isMe
                                    ? l10n.commonMeSuffix(u.username)
                                    : u.username,
                              ),
                              subtitle: online == null
                                  ? null
                                  : Text(
                                      online
                                          ? l10n.commonOnline
                                          : l10n.commonOffline,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: online
                                            ? Colors.green
                                            : cs.onSurfaceVariant,
                                      ),
                                    ),
                              trailing: isMe
                                  ? null
                                  : const Icon(
                                      Icons.chat_bubble_outline,
                                      size: 18,
                                    ),
                              onTap: isMe
                                  ? null
                                  : () {
                                      Navigator.pop(ctx);
                                      widget.client.addContact(u.username);
                                      _openChat(u.username);
                                    },
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _newChat() async {
    final ctrl = TextEditingController();
    String? inlineError;
    final name = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final cs = Theme.of(ctx).colorScheme;
          final l10n = ctx.l10n;
          void submit() {
            final v = ctrl.text.trim();
            if (v.isEmpty) {
              setDialogState(() => inlineError = l10n.homeErrEmptyPeer);
              return;
            }
            Navigator.pop(ctx, v);
          }

          final candidates = widget.client.canShowServerUsers
              ? widget.client.serverUsers
                    .where((u) => u.username != widget.client.username)
                    .toList()
              : const <ServerUser>[];

          return AlertDialog(
            title: Text(l10n.homeNewChatTitle),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: ctrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: l10n.homePeerUsernameLabel,
                      border: const OutlineInputBorder(),
                    ),
                    onSubmitted: (_) => submit(),
                  ),
                  if (candidates.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Text(
                      l10n.homeSelectFromServerMembers,
                      style: Theme.of(ctx).textTheme.labelMedium,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: candidates.map((u) {
                        final online = widget.client.isPeerOnline(u.username);
                        return ActionChip(
                          avatar: online == null
                              ? null
                              : _buildPresenceDot(ctx, online, size: 8),
                          label: Text(u.username),
                          onPressed: () => Navigator.pop(ctx, u.username),
                        );
                      }).toList(),
                    ),
                  ],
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
                onPressed: () => Navigator.pop(ctx),
                child: Text(l10n.commonCancel),
              ),
              FilledButton(onPressed: submit, child: Text(l10n.commonOk)),
            ],
          );
        },
      ),
    );
    ctrl.dispose();
    if (mounted && name != null && name.isNotEmpty) {
      widget.client.addContact(name);
      _openChat(name);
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
          final l10n = ctx.l10n;
          Future<void> submit() async {
            if (submitting) return;
            final groupName = nameCtrl.text.trim();
            final members = membersCtrl.text
                .split(RegExp(r'[,，\s]+'))
                .map((e) => e.trim())
                .where((e) => e.isNotEmpty)
                .toList();
            if (groupName.isEmpty) {
              setDialogState(() => inlineError = l10n.groupErrEmptyName);
              return;
            }
            if (members.isEmpty) {
              setDialogState(() => inlineError = l10n.groupErrEmptyMembers);
              return;
            }
            setDialogState(() {
              submitting = true;
              inlineError = null;
            });
            try {
              final created = await widget.client.createGroup(
                groupName,
                members,
              );
              if (ctx.mounted) Navigator.pop(ctx, created);
            } catch (e) {
              debugPrint('创建群聊失败: $e');
              if (ctx.mounted) {
                setDialogState(() {
                  submitting = false;
                  inlineError = friendlyErrorMessage(
                    e,
                    fallback: l10n.groupErrCreateFailed,
                  );
                });
              }
            }
          }

          final candidates = widget.client.canShowServerUsers
              ? widget.client.serverUsers
                    .where((u) => u.username != widget.client.username)
                    .toList()
              : const <ServerUser>[];
          final selectedMembers = membersCtrl.text
              .split(RegExp(r'[,，\s]+'))
              .map((e) => e.trim())
              .where((e) => e.isNotEmpty)
              .toSet();

          return AlertDialog(
            title: Text(l10n.groupCreateTitle),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: nameCtrl,
                    autofocus: true,
                    enabled: !submitting,
                    decoration: InputDecoration(
                      labelText: l10n.groupNameLabel,
                      hintText: l10n.groupNameHint,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: membersCtrl,
                    enabled: !submitting,
                    decoration: InputDecoration(
                      labelText: l10n.groupMembersLabel,
                      hintText: l10n.groupMembersHint,
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) => setDialogState(() {}),
                    onSubmitted: (_) => submit(),
                  ),
                  if (candidates.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Text(
                      l10n.groupPickMembersLabel,
                      style: Theme.of(ctx).textTheme.labelMedium,
                    ),
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: candidates.map((u) {
                        final isSelected = selectedMembers.contains(u.username);
                        final online = widget.client.isPeerOnline(u.username);
                        return FilterChip(
                          selected: isSelected,
                          avatar: online == null
                              ? null
                              : _buildPresenceDot(ctx, online, size: 8),
                          label: Text(u.username),
                          onSelected: submitting
                              ? null
                              : (sel) {
                                  final next = Set<String>.of(selectedMembers);
                                  if (sel) {
                                    next.add(u.username);
                                  } else {
                                    next.remove(u.username);
                                  }
                                  setDialogState(() {
                                    membersCtrl.text = next.join(', ');
                                    membersCtrl.selection =
                                        TextSelection.collapsed(
                                          offset: membersCtrl.text.length,
                                        );
                                  });
                                },
                        );
                      }).toList(),
                    ),
                  ],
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
                child: Text(l10n.commonCancel),
              ),
              FilledButton(
                onPressed: submitting ? null : submit,
                child: submitting
                    ? const SizedBox(
                        height: 16,
                        width: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.commonCreate),
              ),
            ],
          );
        },
      ),
    );
    nameCtrl.dispose();
    membersCtrl.dispose();

    if (group == null || !mounted) return;
    _openChat(group.conversationId);
  }

  String _formatLastTime(BuildContext context, DateTime? t) {
    if (t == null) return '';
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final msgDay = DateTime(t.year, t.month, t.day);
    final hh = t.hour.toString().padLeft(2, '0');
    final mm = t.minute.toString().padLeft(2, '0');
    if (msgDay == today) return '$hh:$mm';
    if (today.difference(msgDay).inDays == 1) {
      return context.l10n.homeYesterdayTime('$hh:$mm');
    }
    final mon = t.month.toString().padLeft(2, '0');
    final day = t.day.toString().padLeft(2, '0');
    return '$mon-$day';
  }

  Widget _wrapWithPrivacyBlur(Widget child) {
    final cs = Theme.of(context).colorScheme;
    // 文件选择器可能触发 inactive。保留聊天页的位置和状态，
    // 让正在等待选择结果的操作在遮罩切换后仍可完成。
    return Stack(
      fit: StackFit.expand,
      children: [
        child,
        if (_privacyBlurActive)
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
                  Text(kAppName, style: Theme.of(context).textTheme.titleMedium),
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
            serverBase: widget.client.base,
            storageId: widget.client.storageId,
            onUnlocked: (unlockContext, session) async {
              try {
                await widget.client.unlockWithSession(session);
              } on ApiException catch (e) {
                if (e.isUnauthorized) {
                  // M-8: 锁屏期间令牌失效，清理会话并立即跳回登录页
                  final client = widget.client;
                  await ChatClient.clearSavedSession();
                  await client.lock(disconnectWs: true);
                  if (unlockContext.mounted) {
                    Navigator.of(unlockContext).pushAndRemoveUntil(
                      MaterialPageRoute(builder: (_) => const LoginPage()),
                      (route) => false,
                    );
                    WidgetsBinding.instance.addPostFrameCallback((_) {
                      client.dispose();
                    });
                  }
                  return;
                }
                rethrow;
              }
            },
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

        final l10n = context.l10n;
        final contacts = widget.client.contacts
            .where(
              (peer) => widget.client
                  .conversationTitle(peer)
                  .toLowerCase()
                  .contains(_search),
            )
            .toList();
        final active = _active;
        final connected = widget.client.connected;
        final reconnecting = widget.client.reconnecting;
        final kicked = widget.client.kickedByOtherDevice;
        final statusLabel = connected
            ? l10n.commonOnline
            : reconnecting
            ? l10n.commonReconnecting
            : l10n.commonOffline;
        final statusColor = connected ? cs.primary : cs.tertiary;

        final scaffold = Scaffold(
          appBar: AppBar(
            automaticallyImplyLeading: false,
            titleSpacing: 16,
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
                  label: connected
                      ? l10n.homeConnectedSemantics
                      : l10n.homeDisconnectedSemantics,
                  child: Tooltip(
                    message: connected
                        ? l10n.homeConnectedTooltip
                        : l10n.homeDisconnectedTooltip,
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
              if (widget.client.canShowServerUsers)
                IconButton(
                  icon: const Icon(Icons.people_outline),
                  tooltip: l10n.homeServerMembersTooltip,
                  onPressed: _showServerMembers,
                ),
              IconButton(
                icon: const Icon(Icons.lock_outline),
                tooltip: l10n.homeLockNowTooltip,
                onPressed: () => widget.client.lock(),
              ),
              IconButton(
                icon: const Icon(Icons.refresh),
                tooltip: connected
                    ? (widget.client.canShowServerUsers
                          ? l10n.homeRefreshGroupsAndMembersTooltip
                          : l10n.homeRefreshGroupsTooltip)
                    : l10n.homeReconnectTooltip,
                onPressed: () async {
                  try {
                    if (!connected) {
                      await widget.client.reconnectNow();
                    } else {
                      await Future.wait([
                        widget.client.refreshGroups(),
                        widget.client.refreshServerDirectory(),
                      ]);
                    }
                  } catch (e) {
                    debugPrint('手动刷新失败: $e');
                    if (!context.mounted) return;
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(
                          friendlyErrorMessage(
                            e,
                            fallback: l10n.homeRefreshFailed,
                          ),
                        ),
                      ),
                    );
                  }
                },
              ),
              IconButton(
                icon: const Icon(Icons.settings),
                tooltip: l10n.homeSettingsTooltip,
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
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 2, 16, 12),
                child: Row(
                  children: [
                    Icon(Icons.dns_outlined, size: 16, color: cs.primary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        widget.client.base,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (value) =>
                      setState(() => _search = value.toLowerCase().trim()),
                  decoration: InputDecoration(
                    hintText: l10n.homeSearchHint,
                    prefixIcon: const Icon(Icons.search, size: 21),
                    suffixIcon: _search.isEmpty
                        ? null
                        : IconButton(
                            tooltip: l10n.homeClearSearchTooltip,
                            icon: const Icon(Icons.close, size: 18),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _search = '');
                            },
                          ),
                    filled: true,
                    fillColor: cs.surfaceContainerHigh,
                    isDense: true,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              if (widget.client.upgradeRequired)
                Material(
                  color: cs.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.system_update,
                          size: 18,
                          color: cs.onErrorContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.errScreenPolicyWebUnsupported,
                            style: TextStyle(
                              color: cs.onErrorContainer,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () =>
                              UpdateChecker.promptUpgradeCheck(context),
                          style: TextButton.styleFrom(
                            foregroundColor: cs.onErrorContainer,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(0, 32),
                          ),
                          child: Text(l10n.homeBannerCheckUpdate),
                        ),
                      ],
                    ),
                  ),
                )
              else if (widget.client.authExpired)
                Material(
                  color: cs.errorContainer,
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.lock_reset,
                          size: 18,
                          color: cs.onErrorContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.errSessionExpired,
                            style: TextStyle(
                              color: cs.onErrorContainer,
                              fontSize: 13,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        TextButton(
                          onPressed: () async {
                            final client = widget.client;
                            await client.logout();
                            if (!context.mounted) return;
                            Navigator.of(context).pushAndRemoveUntil(
                              MaterialPageRoute(
                                builder: (_) => const LoginPage(),
                              ),
                              (route) => false,
                            );
                            WidgetsBinding.instance.addPostFrameCallback((_) {
                              client.dispose();
                            });
                          },
                          style: TextButton.styleFrom(
                            foregroundColor: cs.onErrorContainer,
                            padding: const EdgeInsets.symmetric(horizontal: 10),
                            minimumSize: const Size(0, 32),
                          ),
                          child: Text(l10n.homeBannerRelogin),
                        ),
                      ],
                    ),
                  ),
                )
              else if (!connected)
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
                                  ? l10n.homeBannerKicked
                                  : reconnecting
                                  ? l10n.homeBannerReconnecting
                                  : l10n.homeBannerOffline,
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
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 24),
                          child: Text(
                            _search.isNotEmpty
                                ? l10n.homeEmptySearch
                                : widget.client.canShowServerUsers
                                ? l10n.homeEmptyWithMembers
                                : l10n.homeEmptyDefault,
                            textAlign: TextAlign.center,
                            style: TextStyle(color: cs.onSurfaceVariant),
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: contacts.length,
                        itemBuilder: (context, i) {
                          final peer = contacts[i];
                          final isGroup = ChatClient.isGroupConversation(peer);
                          final group = widget.client.groupOf(peer);
                          final title = widget.client.conversationTitle(peer);
                          final last = widget.client.lastPreviewOf(peer);
                          final lastTime = _formatLastTime(
                            context,
                            widget.client.lastTimeOf(peer),
                          );
                          final unread = widget.client.unreadCountOf(peer);
                          final hasKeyWarn =
                              !isGroup &&
                              widget.client.pendingSafetyNumber(peer) != null;
                          final peerOnline = isGroup
                              ? null
                              : widget.client.isPeerOnline(peer);
                          return ListTile(
                            leading: _buildAvatarWithPresence(
                              context,
                              icon: isGroup ? Icons.group : Icons.person,
                              online: peerOnline,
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
                                    message: l10n.homeSafetyNumberChangedTooltip,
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
                                    label: l10n.homeUnreadSemantics(unread),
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
                            selected: _wide && _active == peer,
                            selectedTileColor: cs.primaryContainer.withValues(
                              alpha: .55,
                            ),
                            onTap: () => _openChat(peer),
                          );
                        },
                      ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            tooltip: l10n.homeFabTooltip,
            onPressed: _showCreateMenu,
            child: const Icon(Icons.add),
          ),
        );

        if (!_wide) return _wrapWithPrivacyBlur(scaffold);
        return _wrapWithPrivacyBlur(
          Material(
            child: Row(
              children: [
                SizedBox(
                  width: (MediaQuery.sizeOf(context).width * .29).clamp(
                    340,
                    410,
                  ),
                  child: scaffold,
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child:
                      active == null || !widget.client.contacts.contains(active)
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Icon(
                                  Icons.forum_outlined,
                                  size: 60,
                                  color: cs.primary,
                                ),
                                const SizedBox(height: 18),
                                Text(
                                  l10n.homeWidePlaceholder,
                                  textAlign: TextAlign.center,
                                  style: Theme.of(context).textTheme.titleLarge,
                                ),
                              ],
                            ),
                          ),
                        )
                      : ChatPage(
                          key: ValueKey(active),
                          client: widget.client,
                          peer: active,
                          onClose: () => setState(() => _active = null),
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
