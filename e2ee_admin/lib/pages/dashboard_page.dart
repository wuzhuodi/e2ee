import 'dart:math';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../error_utils.dart';
import '../models.dart';
import '../ssh_admin_controller.dart';
import '../update_checker.dart';

class DashboardPage extends StatefulWidget {
  const DashboardPage({super.key, required this.controller});

  final SshAdminController controller;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  int _selectedTab = 0;
  String _userSearch = '';
  int _logLines = 120;

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  static String _generateStrongPassword([int length = 14]) {
    const chars =
        'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz23456789@#%&*+-=';
    final rng = Random.secure();
    return List.generate(length, (_) => chars[rng.nextInt(chars.length)])
        .join();
  }

  Future<void> _showCreateUserDialog() async {
    final userCtrl = TextEditingController();
    final pwdCtrl = TextEditingController(text: _generateStrongPassword());
    var obscure = false;
    var submitting = false;
    String? inlineError;

    final createdInfo = await showDialog<({String user, String pwd})>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final cs = Theme.of(ctx).colorScheme;
          Future<void> submit() async {
            if (submitting) return;
            final u = userCtrl.text.trim();
            final p = pwdCtrl.text;
            if (u.isEmpty) {
              setDialogState(() => inlineError = '请输入用户名');
              return;
            }
            if (p.length < 8) {
              setDialogState(() => inlineError = '密码长度至少需要 8 位');
              return;
            }
            setDialogState(() {
              submitting = true;
              inlineError = null;
            });
            try {
              await widget.controller.createUser(u, p);
              if (ctx.mounted) Navigator.pop(ctx, (user: u, pwd: p));
            } catch (e) {
              if (ctx.mounted) {
                setDialogState(() {
                  submitting = false;
                  inlineError = friendlyAdminError(e, fallback: '创建账号失败');
                });
              }
            }
          }

          return AlertDialog(
            title: const Text('创建服务器新账号'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 400, maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: userCtrl,
                    autofocus: true,
                    enabled: !submitting,
                    decoration: const InputDecoration(
                      labelText: '用户名',
                      hintText: '例如：alice',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: pwdCtrl,
                    obscureText: obscure,
                    enabled: !submitting,
                    onSubmitted: (_) => submit(),
                    decoration: InputDecoration(
                      labelText: '登录密码（至少 8 位）',
                      border: const OutlineInputBorder(),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: '随机生成 14 位强密码',
                            icon: const Icon(Icons.casino_outlined),
                            onPressed: submitting
                                ? null
                                : () => setDialogState(
                                      () => pwdCtrl.text =
                                          _generateStrongPassword(),
                                    ),
                          ),
                          IconButton(
                            tooltip: obscure ? '显示密码' : '隐藏密码',
                            icon: Icon(
                              obscure ? Icons.visibility_off : Icons.visibility,
                            ),
                            onPressed: () =>
                                setDialogState(() => obscure = !obscure),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (inlineError != null) ...[
                    const SizedBox(height: 10),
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
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('创建账号'),
              ),
            ],
          );
        },
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      userCtrl.dispose();
      pwdCtrl.dispose();
    });

    if (createdInfo == null || !mounted) return;
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('账号创建成功'),
        content: SelectableText(
          '用户名：${createdInfo.user}\n密码：${createdInfo.pwd}',
          style: const TextStyle(fontFamily: 'Consolas', fontSize: 14),
        ),
        actions: [
          TextButton.icon(
            onPressed: () async {
              await Clipboard.setData(
                ClipboardData(
                  text: '用户名：${createdInfo.user}\n密码：${createdInfo.pwd}',
                ),
              );
              if (ctx.mounted) Navigator.pop(ctx);
              _snack('已复制新账号凭据到剪贴板');
            },
            icon: const Icon(Icons.copy, size: 18),
            label: const Text('复制账号密码'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('完成'),
          ),
        ],
      ),
    );
  }

  Future<void> _showResetPasswordDialog(AdminUserItem user) async {
    final pwdCtrl = TextEditingController(text: _generateStrongPassword());
    var obscure = false;
    var revokeSessions = true;
    var submitting = false;
    String? inlineError;

    final updatedPwd = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final cs = Theme.of(ctx).colorScheme;
          Future<void> submit() async {
            if (submitting) return;
            final p = pwdCtrl.text;
            if (p.length < 8) {
              setDialogState(() => inlineError = '新密码长度至少需要 8 位');
              return;
            }
            setDialogState(() {
              submitting = true;
              inlineError = null;
            });
            try {
              await widget.controller.resetUserPassword(
                user.username,
                p,
                revokeSessions: revokeSessions,
              );
              if (ctx.mounted) Navigator.pop(ctx, p);
            } catch (e) {
              if (ctx.mounted) {
                setDialogState(() {
                  submitting = false;
                  inlineError = friendlyAdminError(e, fallback: '重置密码失败');
                });
              }
            }
          }

          return AlertDialog(
            title: Text('重置密码：${user.username}'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 400, maxWidth: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  TextField(
                    controller: pwdCtrl,
                    obscureText: obscure,
                    enabled: !submitting,
                    onSubmitted: (_) => submit(),
                    decoration: InputDecoration(
                      labelText: '新登录密码（至少 8 位）',
                      border: const OutlineInputBorder(),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: '随机生成 14 位强密码',
                            icon: const Icon(Icons.casino_outlined),
                            onPressed: submitting
                                ? null
                                : () => setDialogState(
                                      () => pwdCtrl.text =
                                          _generateStrongPassword(),
                                    ),
                          ),
                          IconButton(
                            tooltip: obscure ? '显示密码' : '隐藏密码',
                            icon: Icon(
                              obscure ? Icons.visibility_off : Icons.visibility,
                            ),
                            onPressed: () =>
                                setDialogState(() => obscure = !obscure),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    dense: true,
                    value: revokeSessions,
                    onChanged: submitting
                        ? null
                        : (v) => setDialogState(
                              () => revokeSessions = v ?? true,
                            ),
                    title: const Text('同时吊销该账号现有登录令牌并强制踢下线'),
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
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('确认重置'),
              ),
            ],
          );
        },
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      pwdCtrl.dispose();
    });

    if (updatedPwd == null || !mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('已重置 ${user.username} 的密码'),
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: '复制新密码',
          onPressed: () {
            Clipboard.setData(ClipboardData(text: updatedPwd));
          },
        ),
      ),
    );
  }

  Future<void> _confirmKickUser(AdminUserItem user) async {
    var revokeTokens = true;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text('强制下线：${user.username}'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('将立即向服务端投递断开连接指令，终止「${user.username}」当前的在线连接。'),
              const SizedBox(height: 10),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                value: revokeTokens,
                onChanged: (v) =>
                    setDialogState(() => revokeTokens = v ?? true),
                title: Text(
                  '同时吊销全部有效登录令牌（共 ${user.activeSessions} 个，需重新输入密码登录）',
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
              child: const Text('确认踢下线'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.controller.kickUser(user.username, revokeTokens: revokeTokens);
      _snack('已向 ${user.username} 发送强制下线指令');
    } catch (e) {
      _snack(friendlyAdminError(e, fallback: '强制下线失败'));
    }
  }

  Future<void> _confirmDeleteUser(AdminUserItem user) async {
    final cs = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.person_remove_outlined, color: cs.error),
            const SizedBox(width: 8),
            Expanded(child: Text('删除账号：${user.username}')),
          ],
        ),
        content: Text(
          '确认彻底删除用户「${user.username}」吗？\n\n'
          '此操作不可撤销，服务端将自动：\n'
          '• 吊销该账号全部会话并断开在线连接\n'
          '• 清理该账号的公钥包、未投递离线密文与上传的加密附件\n'
          '• 将其从所有已加入的群聊中移除',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: cs.error,
              foregroundColor: cs.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认彻底删除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.controller.deleteUser(user.username);
      _snack('账号 ${user.username} 已删除');
    } catch (e) {
      _snack(friendlyAdminError(e, fallback: '删除账号失败'));
    }
  }

  Future<void> _showUserScreenSecurityDialog(
    AdminUserItem user,
    ServerFeaturesState globalFeatures,
  ) async {
    var forceSs = user.forcePreventScreenshot;
    var forceSr = user.forcePreventScreenRecording;
    var submitting = false;
    String? inlineError;

    final saved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final cs = Theme.of(ctx).colorScheme;
          Future<void> submit() async {
            if (submitting) return;
            setDialogState(() {
              submitting = true;
              inlineError = null;
            });
            try {
              await widget.controller.updateUserScreenSecurity(
                user.username,
                forcePreventScreenshot: forceSs,
                forcePreventScreenRecording: forceSr,
              );
              if (ctx.mounted) Navigator.pop(ctx, true);
            } catch (e) {
              if (ctx.mounted) {
                setDialogState(() {
                  submitting = false;
                  inlineError = friendlyAdminError(e, fallback: '更新用户屏幕保护策略失败');
                });
              }
            }
          }

          return AlertDialog(
            title: Text('单用户屏幕保护：${user.username}'),
            content: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 420, maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '仅对该账号生效，与服务器全局强制开关按逻辑或叠加（任一开启即生效）；保存后约 2 秒内自动推送至该用户在线客户端。',
                    style: TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: forceSs,
                    onChanged: submitting
                        ? null
                        : (v) => setDialogState(() => forceSs = v),
                    title: const Text('单独强制禁止截屏'),
                    subtitle: Text(
                      globalFeatures.forcePreventScreenshot
                          ? '当前服务器已全局强制禁止截屏（此项关闭后仍受全局策略约束）'
                          : '开启后该用户无法在客户端设置中自行关闭禁止截屏',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: forceSr,
                    onChanged: submitting
                        ? null
                        : (v) => setDialogState(() => forceSr = v),
                    title: const Text('单独强制禁止录屏'),
                    subtitle: Text(
                      globalFeatures.forcePreventScreenRecording
                          ? '当前服务器已全局强制禁止录屏（此项关闭后仍受全局策略约束）'
                          : '开启后该用户无法在客户端设置中自行关闭禁止录屏',
                      style: const TextStyle(fontSize: 12),
                    ),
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
                onPressed: submitting ? null : () => Navigator.pop(ctx, false),
                child: const Text('取消'),
              ),
              FilledButton(
                onPressed: submitting ? null : submit,
                child: submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Text('保存并推送'),
              ),
            ],
          );
        },
      ),
    );
    if (saved == true && mounted) {
      _snack('已更新 ${user.username} 的单独屏幕保护策略，在线客户端将在约 2 秒内同步生效');
    }
  }

  Future<void> _toggleFeature({
    bool? showUsers,
    bool? showOnline,
    bool? forcePreventScreenshot,
    bool? forcePreventScreenRecording,
  }) async {
    try {
      await widget.controller.updateServerFeatures(
        showUsers: showUsers,
        showOnline: showOnline,
        forcePreventScreenshot: forcePreventScreenshot,
        forcePreventScreenRecording: forcePreventScreenRecording,
      );
      _snack('服务器功能开关已更新，在线客户端将在约 2 秒内自动同步生效');
    } catch (e) {
      _snack(friendlyAdminError(e, fallback: '更新功能开关失败'));
    }
  }

  Future<void> _confirmDissolveGroup(AdminGroupItem group) async {
    final cs = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.group_off_outlined, color: cs.error),
            const SizedBox(width: 8),
            Expanded(child: Text('解散群聊：${group.name}')),
          ],
        ),
        content: Text(
          '确认强制解散群聊「${group.name}」（共 ${group.members.length} 位成员）吗？\n'
          '解散后将清空该群尚未投递的离线密文，并通知在线成员移除该群聊。',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: cs.error,
              foregroundColor: cs.onError,
            ),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认解散'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.controller.dissolveGroup(group.id);
      _snack('已解散群聊「${group.name}」');
    } catch (e) {
      _snack(friendlyAdminError(e, fallback: '解散群聊失败'));
    }
  }

  Future<void> _handleCleanup({required bool deepPrompt}) async {
    var clearAllPending = false;
    var clearAllAttachments = false;
    if (deepPrompt) {
      final cs = Theme.of(context).colorScheme;
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => StatefulBuilder(
          builder: (ctx, setDialogState) => AlertDialog(
            title: const Text('高级暂存队列清理'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text('除了清理超过 7 天的过期记录外，你还可以强制清空尚未送达的暂存数据：'),
                const SizedBox(height: 10),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: clearAllPending,
                  onChanged: (v) =>
                      setDialogState(() => clearAllPending = v ?? false),
                  title: const Text('清空全部未送达的离线消息密文'),
                ),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  value: clearAllAttachments,
                  onChanged: (v) =>
                      setDialogState(() => clearAllAttachments = v ?? false),
                  title: const Text('清空全部暂存的加密视频与文件附件'),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: const Text('取消'),
              ),
              FilledButton(
                style: (clearAllPending || clearAllAttachments)
                    ? FilledButton.styleFrom(
                        backgroundColor: cs.error,
                        foregroundColor: cs.onError,
                      )
                    : null,
                onPressed: () => Navigator.pop(ctx, true),
                child: const Text('执行清理'),
              ),
            ],
          ),
        ),
      );
      if (ok != true || !mounted) return;
    }

    try {
      final summary = await widget.controller.cleanupStorage(
        clearAllPending: clearAllPending,
        clearAllAttachments: clearAllAttachments,
      );
      final removedOrphans =
          summary['removed_orphan_files'] ?? summary['removed_orphans'] ?? 0;
      _snack(
        '清理完成：过期会话 ${summary['removed_sessions'] ?? 0} 条，'
        '离线密文 ${summary['removed_pending'] ?? 0} 条，'
        '加密附件 ${summary['removed_attachments'] ?? 0} 个，'
        '残留附件文件 $removedOrphans 个',
      );
    } catch (e) {
      _snack(friendlyAdminError(e, fallback: '清理失败'));
    }
  }

  Future<void> _handleServiceAction(String action, {String? unit}) async {
    final label = switch (action) {
      'restart' => '重启',
      'start' => '启动',
      'stop' => '停止',
      _ => action,
    };
    final targetName = unit ?? widget.controller.activeProfile?.serviceName ?? 'chat';
    if (action == 'stop' || action == 'restart') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: Text('确认$label服务 ($targetName)？'),
          content: Text(
            action == 'stop'
                ? '停止服务后所有聊天客户端将断开连接且无法收发消息，直到再次启动服务。'
                : '重启服务将短暂断开当前在线的 WebSocket 连接（客户端会在数秒内自动重连）。',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text('确认$label'),
            ),
          ],
        ),
      );
      if (ok != true || !mounted) return;
    }
    try {
      await widget.controller.controlService(action, unitOverride: unit);
      _snack('已成功$label服务：$targetName');
    } catch (e) {
      _snack(friendlyAdminError(e, fallback: '$label服务失败'));
    }
  }

  Future<void> _handleDownloadBackup() async {
    final now = DateTime.now();
    final ts =
        '${now.year}${now.month.toString().padLeft(2, '0')}${now.day.toString().padLeft(2, '0')}_'
        '${now.hour.toString().padLeft(2, '0')}${now.minute.toString().padLeft(2, '0')}${now.second.toString().padLeft(2, '0')}';
    final hostTag = (widget.controller.activeProfile?.host ?? 'server')
        .replaceAll(RegExp(r'[^A-Za-z0-9._-]'), '_');

    final location = await getSaveLocation(
      suggestedName: 'chat_${hostTag}_$ts.db',
      acceptedTypeGroups: const [
        XTypeGroup(label: 'SQLite 数据库备份', extensions: ['db', 'sqlite']),
      ],
    );
    if (location == null || !mounted) return;
    try {
      final bytes =
          await widget.controller.downloadDatabaseBackup(location.path);
      _snack('数据库备份下载成功（${formatBytes(bytes)}）：${location.path}');
    } catch (e) {
      _snack(friendlyAdminError(e, fallback: '备份下载数据库失败'));
    }
  }

  Widget _statCard(
    BuildContext context, {
    required IconData icon,
    required String label,
    required String value,
    String? subValue,
    Color? accent,
  }) {
    final cs = Theme.of(context).colorScheme;
    final tint = accent ?? cs.primary;
    return Expanded(
      child: Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(color: cs.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Row(
            children: [
              Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: tint.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: tint, size: 22),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 12,
                        color: cs.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      value,
                      style: Theme.of(context)
                          .textTheme
                          .titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    if (subValue != null)
                      Text(
                        subValue,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildUsersTab(BuildContext context, DashboardSnapshot snap) {
    final cs = Theme.of(context).colorScheme;
    final busy = widget.controller.isBusy;
    final onlineTotal = snap.users.where((u) => u.online).length;
    final sessTotal =
        snap.users.fold<int>(0, (sum, u) => sum + u.activeSessions);
    final keysReady = snap.users.where((u) => u.hasKeyBundle).length;

    final keyword = _userSearch.trim().toLowerCase();
    final filtered = keyword.isEmpty
        ? snap.users
        : snap.users
            .where((u) => u.username.toLowerCase().contains(keyword))
            .toList();

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        if (!snap.overview.liveFeaturesSupported)
          Container(
            margin: const EdgeInsets.only(bottom: 16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: cs.tertiaryContainer,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Row(
              children: [
                Icon(Icons.info_outline, color: cs.onTertiaryContainer, size: 18),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    '提示：检测到远程服务器上的 ${widget.controller.activeProfile?.appDir ?? '/opt/chat'} 仍为旧版服务端代码，账号增删改密仍可正常写入数据库，但实时在线状态与免重启开关推送需将最新 server/ 目录更新至服务器后生效。',
                    style: TextStyle(
                      fontSize: 12,
                      color: cs.onTertiaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Row(
          children: [
            _statCard(
              context,
              icon: Icons.people_outline,
              label: '总注册账号',
              value: '${snap.users.length}',
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.circle,
              label: '当前实时在线',
              value: '$onlineTotal',
              subValue: snap.overview.liveFeaturesSupported
                  ? 'WebSocket 活跃连接'
                  : '需升级服务端以精确统计',
              accent: Colors.green,
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.devices_outlined,
              label: '有效登录会话',
              value: '$sessTotal',
              subValue: '30 天有效期内令牌',
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.vpn_key_outlined,
              label: '已上传公钥账号',
              value: '$keysReady / ${snap.users.length}',
              subValue: '首次登录客户端后自动上传',
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            SizedBox(
              width: 280,
              child: TextField(
                decoration: const InputDecoration(
                  hintText: '搜索用户名…',
                  prefixIcon: Icon(Icons.search, size: 20),
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _userSearch = v),
              ),
            ),
            const Spacer(),
            FilledButton.icon(
              onPressed: busy ? null : _showCreateUserDialog,
              icon: const Icon(Icons.person_add_alt_1, size: 18),
              label: const Text('创建新账号'),
            ),
          ],
        ),
        const SizedBox(height: 14),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: filtered.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(36),
                  child: Center(
                    child: Text(
                      snap.users.isEmpty ? '服务器暂无账号，请点击右上角创建' : '无匹配的用户名',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < filtered.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      _buildUserRow(context, filtered[i], snap.features, busy),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildUserRow(
    BuildContext context,
    AdminUserItem u,
    ServerFeaturesState globalFeatures,
    bool busy,
  ) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      child: Row(
        children: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              CircleAvatar(
                child: Text(
                  u.username.isEmpty
                      ? '?'
                      : u.username.characters.first.toUpperCase(),
                  style: const TextStyle(fontWeight: FontWeight.w600),
                ),
              ),
              Positioned(
                right: -1,
                bottom: -1,
                child: Container(
                  width: 12,
                  height: 12,
                  decoration: BoxDecoration(
                    color: u.online ? Colors.green : cs.outline,
                    shape: BoxShape.circle,
                    border: Border.all(color: cs.surface, width: 2),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(width: 14),
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Text(
                      u.username,
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        fontSize: 15,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: (u.online ? Colors.green : cs.outline)
                            .withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        u.online ? '在线' : '离线',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: u.online ? Colors.green : cs.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  'ID: ${u.id} · 创建于 ${u.createdAt}'
                  '${u.online && u.onlineSince != null ? " · 上线于 ${u.onlineSince}" : ""}',
                  style: TextStyle(fontSize: 12, color: cs.onSurfaceVariant),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                Chip(
                  visualDensity: VisualDensity.compact,
                  avatar: Icon(
                    u.hasKeyBundle ? Icons.verified_outlined : Icons.hourglass_empty,
                    size: 15,
                    color: u.hasKeyBundle ? cs.primary : cs.outline,
                  ),
                  label: Text(
                    u.hasKeyBundle ? '公钥已就绪' : '未初始化公钥',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    '会话 ${u.activeSessions} · 待收离线 ${u.pendingCount}',
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                if (u.forcePreventScreenshot)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: cs.errorContainer.withValues(alpha: 0.7),
                    avatar: Icon(
                      Icons.screenshot_monitor_outlined,
                      size: 14,
                      color: cs.onErrorContainer,
                    ),
                    label: Text(
                      '强制禁截屏',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: cs.onErrorContainer,
                      ),
                    ),
                  ),
                if (u.forcePreventScreenRecording)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: cs.errorContainer.withValues(alpha: 0.7),
                    avatar: Icon(
                      Icons.videocam_off_outlined,
                      size: 14,
                      color: cs.onErrorContainer,
                    ),
                    label: Text(
                      '强制禁录屏',
                      style: TextStyle(
                        fontSize: 11.5,
                        color: cs.onErrorContainer,
                      ),
                    ),
                  ),
              ],
            ),
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton.icon(
                onPressed: busy
                    ? null
                    : () => _showUserScreenSecurityDialog(u, globalFeatures),
                icon: const Icon(Icons.security_outlined, size: 17),
                label: const Text('屏幕保护'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: busy ? null : () => _showResetPasswordDialog(u),
                icon: const Icon(Icons.lock_reset, size: 17),
                label: const Text('重置密码'),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: busy ? null : () => _confirmKickUser(u),
                icon: const Icon(Icons.logout, size: 17),
                label: const Text('踢下线'),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: '删除该账号',
                color: cs.error,
                onPressed: busy ? null : () => _confirmDeleteUser(u),
                icon: const Icon(Icons.delete_outline),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildFeaturesTab(BuildContext context, DashboardSnapshot snap) {
    final cs = Theme.of(context).colorScheme;
    final busy = widget.controller.isBusy;
    final showUsers = snap.features.showUsers;
    final showOnline = snap.features.showOnline;
    final forceSs = snap.features.forcePreventScreenshot;
    final forceSr = snap.features.forcePreventScreenRecording;

    final matrixSummary = switch ((showUsers, showOnline)) {
      (true, true) =>
        '当前策略：客户端可查看服务器完整成员目录并直接发起聊天，同时在成员列表、单聊与群聊中实时展示在线/离线状态。',
      (true, false) =>
        '当前策略：客户端可查看服务器成员目录并快捷选人发起单聊/群聊，但隐藏一切在线圆点、在线人数与上下线状态。',
      (false, true) =>
        '当前策略：客户端隐藏「服务器成员」入口且禁止拉取全服用户名单（防枚举），但对用户已知的单聊联系人与同群成员仍实时显示在线状态。',
      (false, false) =>
        '当前策略：最高隐私模式——既不公开服务器成员列表，也不向任何客户端展示在线/离线状态。',
    };

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          '客户端人员与在线状态策略',
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          '两项功能完全独立设置，修改后运行中的服务端会在约 2 秒内通过 WebSocket 自动同步给所有在线客户端，无需重启服务。',
          style: TextStyle(color: cs.onSurfaceVariant),
        ),
        const SizedBox(height: 20),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 10,
            ),
            secondary: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: cs.primaryContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.people_outline, color: cs.onPrimaryContainer),
            ),
            title: Row(
              children: [
                const Text(
                  '显示服务器内人员列表 (show_users)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 10),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(showUsers ? '已开启' : '已关闭'),
                ),
              ],
            ),
            subtitle: const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                '开启：客户端主页显示「服务器成员」入口，新建单聊、创建群聊及群内邀请时可直接点选成员。\n'
                '关闭：服务端禁用 /api/users 接口（返回 403），用户只能通过手动输入对方准确用户名发起会话。',
              ),
            ),
            value: showUsers,
            onChanged: busy ? null : (v) => _toggleFeature(showUsers: v),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 10,
            ),
            secondary: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: Colors.green.withValues(alpha: 0.14),
                borderRadius: BorderRadius.circular(12),
              ),
              child: const Icon(Icons.wifi_tethering, color: Colors.green),
            ),
            title: Row(
              children: [
                const Text(
                  '显示在线状态 (show_online)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 10),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(showOnline ? '已开启' : '已关闭'),
                ),
              ],
            ),
            subtitle: const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                '开启：客户端在单聊头像、聊天页顶部、群成员列表中实时展示在线/离线状态（即使关闭上方成员列表，已知联系人与同群成员仍可正常看到在线状态）。\n'
                '关闭：服务端停止推送一切 presence 上下线帧，所有客户端界面隐藏在线圆点与在线人数统计。',
              ),
            ),
            value: showOnline,
            onChanged: busy ? null : (v) => _toggleFeature(showOnline: v),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: forceSs ? cs.error.withValues(alpha: 0.5) : cs.outlineVariant,
            ),
          ),
          child: SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 10,
            ),
            secondary: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: cs.errorContainer.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.screenshot_monitor_outlined, color: cs.onErrorContainer),
            ),
            title: Row(
              children: [
                const Text(
                  '强制禁止截屏 (force_prevent_screenshot)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 10),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(forceSs ? '已强制开启' : '未强制'),
                ),
              ],
            ),
            subtitle: const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                '开启：强制本服务器下的所有客户端（Android / iOS / Windows）开启禁止截屏保护，用户无法在设置中手动关闭，除非更换其他服务器。\n'
                '关闭：由各客户端用户在「设置 → 安全 → 屏幕隐私保护」中自行决定是否允许截屏。',
              ),
            ),
            value: forceSs,
            onChanged: busy
                ? null
                : (v) => _toggleFeature(forcePreventScreenshot: v),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(
              color: forceSr ? cs.error.withValues(alpha: 0.5) : cs.outlineVariant,
            ),
          ),
          child: SwitchListTile(
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 20,
              vertical: 10,
            ),
            secondary: Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(
                color: cs.errorContainer.withValues(alpha: 0.7),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Icon(Icons.videocam_off_outlined, color: cs.onErrorContainer),
            ),
            title: Row(
              children: [
                const Text(
                  '强制禁止录屏 (force_prevent_screen_recording)',
                  style: TextStyle(fontWeight: FontWeight.w600),
                ),
                const SizedBox(width: 10),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(forceSr ? '已强制开启' : '未强制'),
                ),
              ],
            ),
            subtitle: const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(
                '开启：强制本服务器下的所有客户端（Android / iOS / Windows）开启禁止录屏保护，用户无法在设置中手动关闭，除非更换其他服务器。\n'
                '关闭：由各客户端用户在「设置 → 安全 → 屏幕隐私保护」中自行决定是否允许录屏。',
              ),
            ),
            value: forceSr,
            onChanged: busy
                ? null
                : (v) => _toggleFeature(forcePreventScreenRecording: v),
          ),
        ),
        const SizedBox(height: 18),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.65),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Row(
            children: [
              Icon(Icons.shield_outlined, color: cs.primary),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  matrixSummary,
                  style: const TextStyle(fontSize: 13),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildGroupsAndStorageTab(BuildContext context, DashboardSnapshot snap) {
    final cs = Theme.of(context).colorScheme;
    final busy = widget.controller.isBusy;
    final st = snap.storage;
    final onlineNames = {
      for (final u in snap.users)
        if (u.online) u.username,
    };

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          children: [
            _statCard(
              context,
              icon: Icons.storage_outlined,
              label: 'SQLite 数据库体积',
              value: formatBytes(st.dbBytes),
              subValue: st.dbPath,
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.mark_email_unread_outlined,
              label: '待投递离线密文',
              value: '${st.pendingCount} 条',
              subValue: '占用 ${formatBytes(st.pendingBytes)}（送达 ACK 后自动删除）',
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.attach_file,
              label: '加密附件暂存',
              value: '${st.attachmentDiskFiles} 个文件',
              subValue: '磁盘占用 ${formatBytes(st.attachmentDiskBytes)}（最长保留 7 天）',
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.key_outlined,
              label: '登录令牌表记录',
              value: '${st.sessionCount} 条',
              subValue: '其中已过期 ${st.expiredSessionCount} 条',
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            FilledButton.tonalIcon(
              onPressed: busy ? null : () => _handleCleanup(deepPrompt: false),
              icon: const Icon(Icons.cleaning_services_outlined, size: 18),
              label: const Text('一键清理过期缓存与孤立文件'),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: busy ? null : () => _handleCleanup(deepPrompt: true),
              icon: const Icon(Icons.delete_sweep_outlined, size: 18),
              label: const Text('高级暂存队列清理…'),
            ),
          ],
        ),
        const SizedBox(height: 26),
        Text(
          '服务器群聊列表（共 ${snap.groups.length} 个）',
          style: Theme.of(context)
              .textTheme
              .titleMedium
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 10),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: snap.groups.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(32),
                  child: Center(
                    child: Text(
                      '当前服务器暂无任何群组',
                      style: TextStyle(color: cs.onSurfaceVariant),
                    ),
                  ),
                )
              : Column(
                  children: [
                    for (var i = 0; i < snap.groups.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      Padding(
                        padding: const EdgeInsets.all(16),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const CircleAvatar(child: Icon(Icons.group)),
                            const SizedBox(width: 14),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Text(
                                        snap.groups[i].name,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w600,
                                          fontSize: 15,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        '(${snap.groups[i].members.length} 人)',
                                        style: TextStyle(
                                          color: cs.onSurfaceVariant,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    '群 ID: ${snap.groups[i].id} · 创建者: ${snap.groups[i].createdBy} · '
                                    '创建于 ${snap.groups[i].createdAt} · 待投递群密文: ${snap.groups[i].pendingCount} 条',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 6,
                                    runSpacing: 6,
                                    children: snap.groups[i].members.map((m) {
                                      final isOn = onlineNames.contains(m);
                                      return Chip(
                                        visualDensity: VisualDensity.compact,
                                        avatar: Container(
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color:
                                                isOn ? Colors.green : cs.outline,
                                            shape: BoxShape.circle,
                                          ),
                                        ),
                                        label: Text(
                                          m,
                                          style: const TextStyle(fontSize: 12),
                                        ),
                                      );
                                    }).toList(),
                                  ),
                                ],
                              ),
                            ),
                            OutlinedButton.icon(
                              style: OutlinedButton.styleFrom(
                                foregroundColor: cs.error,
                              ),
                              onPressed: busy
                                  ? null
                                  : () => _confirmDissolveGroup(snap.groups[i]),
                              icon: const Icon(
                                Icons.group_off_outlined,
                                size: 17,
                              ),
                              label: const Text('解散群聊'),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildOperationsTab(BuildContext context, DashboardSnapshot snap) {
    final cs = Theme.of(context).colorScheme;
    final busy = widget.controller.isBusy;
    final ov = snap.overview;
    final serviceName = widget.controller.activeProfile?.serviceName ?? 'chat';

    final memRatio = ov.memoryTotalBytes > 0
        ? (ov.memoryUsedBytes / ov.memoryTotalBytes).clamp(0.0, 1.0)
        : 0.0;
    final diskRatio = ov.diskTotalBytes > 0
        ? (ov.diskUsedBytes / ov.diskTotalBytes).clamp(0.0, 1.0)
        : 0.0;

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Row(
          children: [
            _statCard(
              context,
              icon: Icons.computer,
              label: '主机与系统',
              value: ov.hostname,
              subValue: ov.osPrettyName,
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.schedule,
              label: '系统运行时长与负载',
              value: ov.uptimeText,
              subValue: 'Load Average: ${ov.loadAvg}',
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.memory,
              label: '内存占用 (${(memRatio * 100).toStringAsFixed(0)}%)',
              value: formatBytes(ov.memoryUsedBytes),
              subValue: '总内存 ${formatBytes(ov.memoryTotalBytes)}',
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.pie_chart_outline,
              label: '磁盘占用 (${(diskRatio * 100).toStringAsFixed(0)}%)',
              value: formatBytes(ov.diskUsedBytes),
              subValue: '总空间 ${formatBytes(ov.diskTotalBytes)}',
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // 服务控制卡片
            Expanded(
              flex: 3,
              child: Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: cs.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'systemd 服务状态与控制',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          Icon(
                            ov.chatServiceActive
                                ? Icons.check_circle
                                : Icons.cancel,
                            color: ov.chatServiceActive ? Colors.green : cs.error,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '聊天后端服务 (${serviceName.endsWith('.service') ? serviceName : '$serviceName.service'})：${ov.chatServiceStatus}',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (ov.chatServiceSince.isNotEmpty)
                                  Text(
                                    '启动时间：${ov.chatServiceSince}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: cs.onSurfaceVariant,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          FilledButton.tonalIcon(
                            onPressed: busy
                                ? null
                                : () => _handleServiceAction('restart'),
                            icon: const Icon(Icons.restart_alt, size: 18),
                            label: const Text('重启'),
                          ),
                          const SizedBox(width: 8),
                          if (!ov.chatServiceActive)
                            FilledButton.icon(
                              onPressed: busy
                                  ? null
                                  : () => _handleServiceAction('start'),
                              icon: const Icon(Icons.play_arrow, size: 18),
                              label: const Text('启动'),
                            )
                          else
                            OutlinedButton.icon(
                              onPressed: busy
                                  ? null
                                  : () => _handleServiceAction('stop'),
                              icon: const Icon(Icons.stop, size: 18),
                              label: const Text('停止'),
                            ),
                        ],
                      ),
                      const Divider(height: 24),
                      Row(
                        children: [
                          Icon(
                            ov.nginxServiceActive
                                ? Icons.check_circle
                                : Icons.error_outline,
                            color: ov.nginxServiceActive
                                ? Colors.green
                                : cs.tertiary,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              '反向代理服务 (nginx.service)：${ov.nginxServiceStatus}',
                              style:
                                  const TextStyle(fontWeight: FontWeight.w500),
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: busy
                                ? null
                                : () => _handleServiceAction(
                                      'restart',
                                      unit: 'nginx',
                                    ),
                            icon: const Icon(Icons.refresh, size: 18),
                            label: const Text('重启 Nginx'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            // 在线数据库安全备份卡片
            Expanded(
              flex: 2,
              child: Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: cs.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(18),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '数据库在线备份下载',
                        style: TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '通过 SQLite Online Backup API 在不中断聊天服务的情况下生成一致性快照，并经 SFTP 加密下载到本机（服务端不存储明文聊天记录，仅包含账号、公钥包、群关系与未投递密文）。',
                        style: TextStyle(
                          fontSize: 12,
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        width: double.infinity,
                        child: FilledButton.icon(
                          onPressed: busy ? null : _handleDownloadBackup,
                          icon: const Icon(Icons.download_outlined, size: 18),
                          label: const Text('一键备份并下载 chat.db'),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 20),
        Row(
          children: [
            Text(
              '服务运行日志 (journalctl -u $serviceName)',
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            SegmentedButton<int>(
              segments: const [
                ButtonSegment(value: 120, label: Text('120 行')),
                ButtonSegment(value: 300, label: Text('300 行')),
                ButtonSegment(value: 600, label: Text('600 行')),
              ],
              selected: {_logLines},
              onSelectionChanged: widget.controller.isLoadingLogs
                  ? null
                  : (s) async {
                      setState(() => _logLines = s.first);
                      try {
                        await widget.controller.fetchServiceLogs(lines: s.first);
                      } catch (e) {
                        if (!mounted) return;
                        _snack(friendlyAdminError(e));
                      }
                    },
            ),
            const SizedBox(width: 10),
            OutlinedButton.icon(
              onPressed: widget.controller.isLoadingLogs
                  ? null
                  : () async {
                      try {
                        await widget.controller
                            .fetchServiceLogs(lines: _logLines);
                      } catch (e) {
                        if (!mounted) return;
                        _snack(friendlyAdminError(e));
                      }
                    },
              icon: const Icon(Icons.refresh, size: 18),
              label: const Text('刷新日志'),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: widget.controller.serviceLogs.isEmpty
                  ? null
                  : () async {
                      await Clipboard.setData(
                        ClipboardData(text: widget.controller.serviceLogs),
                      );
                      _snack('已复制全部日志到剪贴板');
                    },
              icon: const Icon(Icons.copy, size: 18),
              label: const Text('复制'),
            ),
          ],
        ),
        const SizedBox(height: 10),
        Container(
          height: 340,
          width: double.infinity,
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: const Color(0xFF14171A),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: cs.outlineVariant),
          ),
          child: widget.controller.isLoadingLogs
              ? const Center(child: CircularProgressIndicator())
              : SingleChildScrollView(
                  child: SelectableText(
                    widget.controller.serviceLogs,
                    style: const TextStyle(
                      fontFamily: 'Consolas',
                      fontSize: 12,
                      height: 1.45,
                      color: Color(0xFFE1E6EB),
                    ),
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
      listenable: widget.controller,
      builder: (context, _) {
        final profile = widget.controller.activeProfile;
        final snap = widget.controller.snapshot;
        final busy = widget.controller.isBusy;

        return Scaffold(
          appBar: AppBar(
            title: Row(
              children: [
                const Icon(Icons.admin_panel_settings_outlined, size: 22),
                const SizedBox(width: 10),
                Flexible(
                  child: Text(
                    profile == null
                        ? 'Qivern Server Admin'
                        : '${profile.displayTitle}  (${profile.username}@${profile.host}:${profile.port})',
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontSize: 16),
                  ),
                ),
                if (snap != null) ...[
                  const SizedBox(width: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: (snap.overview.chatServiceActive
                              ? Colors.green
                              : cs.error)
                          .withValues(alpha: 0.15),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.circle,
                          size: 8,
                          color: snap.overview.chatServiceActive
                              ? Colors.green
                              : cs.error,
                        ),
                        const SizedBox(width: 5),
                        Text(
                          snap.overview.chatServiceActive
                              ? '聊天服务运行中'
                              : '聊天服务未运行',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: snap.overview.chatServiceActive
                                ? Colors.green
                                : cs.error,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
            ),
            actions: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text('自动刷新', style: TextStyle(fontSize: 13)),
                  Switch(
                    value: widget.controller.autoRefreshEnabled,
                    onChanged: widget.controller.setAutoRefresh,
                  ),
                ],
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: '立即刷新全部数据',
                onPressed: busy
                    ? null
                    : () async {
                        try {
                          await widget.controller.refreshSnapshot();
                        } catch (e) {
                          _snack(friendlyAdminError(e, fallback: '刷新失败'));
                        }
                      },
                icon: busy
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh),
              ),
              const SizedBox(width: 4),
              TextButton.icon(
                onPressed: () => widget.controller.disconnect(),
                icon: const Icon(Icons.link_off, size: 18),
                label: const Text('断开连接'),
              ),
              const SizedBox(width: 10),
            ],
          ),
          body: snap == null
              ? const Center(child: CircularProgressIndicator())
              : Row(
                  children: [
                    NavigationRail(
                      extended: true,
                      minExtendedWidth: 190,
                      selectedIndex: _selectedTab,
                      onDestinationSelected: (idx) =>
                          setState(() => _selectedTab = idx),
                      destinations: const [
                        NavigationRailDestination(
                          icon: Icon(Icons.people_alt_outlined),
                          selectedIcon: Icon(Icons.people_alt),
                          label: Text('账号管理'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.tune_outlined),
                          selectedIcon: Icon(Icons.tune),
                          label: Text('功能开关设置'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.storage_outlined),
                          selectedIcon: Icon(Icons.storage),
                          label: Text('群聊与存储'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.terminal_outlined),
                          selectedIcon: Icon(Icons.terminal),
                          label: Text('服务运维与日志'),
                        ),
                        NavigationRailDestination(
                          icon: Icon(Icons.info_outline),
                          selectedIcon: Icon(Icons.info),
                          label: Text('关于'),
                        ),
                      ],
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: switch (_selectedTab) {
                        0 => _buildUsersTab(context, snap),
                        1 => _buildFeaturesTab(context, snap),
                        2 => _buildGroupsAndStorageTab(context, snap),
                        3 => _buildOperationsTab(context, snap),
                        _ => const AdminAboutTabView(),
                      },
                    ),
                  ],
                ),
        );
      },
    );
  }
}
