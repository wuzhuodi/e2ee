import 'dart:math';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../error_utils.dart';
import '../l10n/app_locale.dart';
import '../l10n/remote_messages.dart';
import '../models.dart';
import '../ssh_admin_controller.dart';
import '../update_checker.dart';
import 'language_selection_page.dart';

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
          final l10n = ctx.l10n;
          Future<void> submit() async {
            if (submitting) return;
            final u = userCtrl.text.trim();
            final p = pwdCtrl.text;
            if (u.isEmpty) {
              setDialogState(() => inlineError = l10n.usersErrUsernameEmpty);
              return;
            }
            if (p.length < 8) {
              setDialogState(
                () => inlineError = l10n.usersErrPasswordTooShort,
              );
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
                  inlineError = friendlyAdminError(
                    e,
                    fallback: l10n.usersCreateFailed,
                  );
                });
              }
            }
          }

          return AlertDialog(
            title: Text(l10n.usersCreateTitle),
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
                    decoration: InputDecoration(
                      labelText: l10n.usersUsernameLabel,
                      hintText: l10n.usersUsernameHint,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: pwdCtrl,
                    obscureText: obscure,
                    enabled: !submitting,
                    onSubmitted: (_) => submit(),
                    decoration: InputDecoration(
                      labelText: l10n.usersPasswordLabel,
                      border: const OutlineInputBorder(),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: l10n.usersGenPasswordTooltip,
                            icon: const Icon(Icons.casino_outlined),
                            onPressed: submitting
                                ? null
                                : () => setDialogState(
                                      () => pwdCtrl.text =
                                          _generateStrongPassword(),
                                    ),
                          ),
                          IconButton(
                            tooltip: obscure
                                ? l10n.commonShowPassword
                                : l10n.commonHidePassword,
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
                child: Text(l10n.commonCancel),
              ),
              FilledButton(
                onPressed: submitting ? null : submit,
                child: submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.usersCreateConfirm),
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
      builder: (ctx) {
        final l10n = ctx.l10n;
        final credText = l10n.usersCredentialsText(
          createdInfo.user,
          createdInfo.pwd,
        );
        return AlertDialog(
          title: Text(l10n.usersCreateSuccessTitle),
          content: SelectableText(
            credText,
            style: const TextStyle(fontFamily: 'Consolas', fontSize: 14),
          ),
          actions: [
            TextButton.icon(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: credText));
                if (ctx.mounted) Navigator.pop(ctx);
                if (mounted) _snack(context.l10n.usersCredentialsCopied);
              },
              icon: const Icon(Icons.copy, size: 18),
              label: Text(l10n.usersCopyCredentials),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.commonDone),
            ),
          ],
        );
      },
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
          final l10n = ctx.l10n;
          Future<void> submit() async {
            if (submitting) return;
            final p = pwdCtrl.text;
            if (p.length < 8) {
              setDialogState(
                () => inlineError = l10n.usersErrNewPasswordTooShort,
              );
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
                  inlineError = friendlyAdminError(
                    e,
                    fallback: l10n.usersResetPasswordFailed,
                  );
                });
              }
            }
          }

          return AlertDialog(
            title: Text(l10n.usersResetPasswordTitle(user.username)),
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
                      labelText: l10n.usersNewPasswordLabel,
                      border: const OutlineInputBorder(),
                      suffixIcon: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          IconButton(
                            tooltip: l10n.usersGenPasswordTooltip,
                            icon: const Icon(Icons.casino_outlined),
                            onPressed: submitting
                                ? null
                                : () => setDialogState(
                                      () => pwdCtrl.text =
                                          _generateStrongPassword(),
                                    ),
                          ),
                          IconButton(
                            tooltip: obscure
                                ? l10n.commonShowPassword
                                : l10n.commonHidePassword,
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
                    title: Text(l10n.usersRevokeOnReset),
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
                child: Text(l10n.commonCancel),
              ),
              FilledButton(
                onPressed: submitting ? null : submit,
                child: submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.usersResetConfirm),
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
    final l10n = context.l10n;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(l10n.usersResetSuccess(user.username)),
        duration: const Duration(seconds: 8),
        action: SnackBarAction(
          label: l10n.usersCopyNewPassword,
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
        builder: (ctx, setDialogState) {
          final l10n = ctx.l10n;
          return AlertDialog(
            title: Text(l10n.usersKickTitle(user.username)),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(l10n.usersKickBody(user.username)),
                const SizedBox(height: 10),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  dense: true,
                  value: revokeTokens,
                  onChanged: (v) =>
                      setDialogState(() => revokeTokens = v ?? true),
                  title: Text(l10n.usersKickRevokeTokens(user.activeSessions)),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(l10n.commonCancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(l10n.usersKickConfirm),
              ),
            ],
          );
        },
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.controller.kickUser(user.username, revokeTokens: revokeTokens);
      if (mounted) _snack(context.l10n.usersKickSuccess(user.username));
    } catch (e) {
      if (mounted) {
        _snack(friendlyAdminError(e, fallback: context.l10n.usersKickFailed));
      }
    }
  }

  Future<void> _confirmDeleteUser(AdminUserItem user) async {
    final cs = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final l10n = ctx.l10n;
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.person_remove_outlined, color: cs.error),
              const SizedBox(width: 8),
              Expanded(child: Text(l10n.usersDeleteTitle(user.username))),
            ],
          ),
          content: Text(l10n.usersDeleteBody(user.username)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.commonCancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: cs.error,
                foregroundColor: cs.onError,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.usersDeleteConfirm),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.controller.deleteUser(user.username);
      if (mounted) _snack(context.l10n.usersDeleteSuccess(user.username));
    } catch (e) {
      if (mounted) {
        _snack(friendlyAdminError(e, fallback: context.l10n.usersDeleteFailed));
      }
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
          final l10n = ctx.l10n;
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
                  inlineError = friendlyAdminError(
                    e,
                    fallback: l10n.usersScreenSecFailed,
                  );
                });
              }
            }
          }

          return AlertDialog(
            title: Text(l10n.usersScreenSecTitle(user.username)),
            content: ConstrainedBox(
              constraints: const BoxConstraints(minWidth: 420, maxWidth: 460),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.usersScreenSecDesc,
                    style:
                        TextStyle(fontSize: 12.5, color: cs.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: forceSs,
                    onChanged: submitting
                        ? null
                        : (v) => setDialogState(() => forceSs = v),
                    title: Text(l10n.usersForceScreenshotTitle),
                    subtitle: Text(
                      globalFeatures.forcePreventScreenshot
                          ? l10n.usersForceScreenshotGlobalHint
                          : l10n.usersForceScreenshotUserHint,
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: forceSr,
                    onChanged: submitting
                        ? null
                        : (v) => setDialogState(() => forceSr = v),
                    title: Text(l10n.usersForceRecordingTitle),
                    subtitle: Text(
                      globalFeatures.forcePreventScreenRecording
                          ? l10n.usersForceRecordingGlobalHint
                          : l10n.usersForceRecordingUserHint,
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
                child: Text(l10n.commonCancel),
              ),
              FilledButton(
                onPressed: submitting ? null : submit,
                child: submitting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Text(l10n.usersSaveAndPush),
              ),
            ],
          );
        },
      ),
    );
    if (saved == true && mounted) {
      _snack(context.l10n.usersScreenSecUpdated(user.username));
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
      if (mounted) _snack(context.l10n.policyUpdated);
    } catch (e) {
      if (mounted) {
        _snack(friendlyAdminError(e, fallback: context.l10n.policyUpdateFailed));
      }
    }
  }

  Future<void> _confirmDissolveGroup(AdminGroupItem group) async {
    final cs = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final l10n = ctx.l10n;
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.group_off_outlined, color: cs.error),
              const SizedBox(width: 8),
              Expanded(child: Text(l10n.groupsDissolveTitle(group.name))),
            ],
          ),
          content: Text(
            l10n.groupsDissolveBody(group.name, group.members.length),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.commonCancel),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: cs.error,
                foregroundColor: cs.onError,
              ),
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.groupsDissolveConfirm),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    try {
      await widget.controller.dissolveGroup(group.id);
      if (mounted) _snack(context.l10n.groupsDissolveSuccess(group.name));
    } catch (e) {
      if (mounted) {
        _snack(
          friendlyAdminError(e, fallback: context.l10n.groupsDissolveFailed),
        );
      }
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
          builder: (ctx, setDialogState) {
            final l10n = ctx.l10n;
            return AlertDialog(
              title: Text(l10n.groupsCleanupTitle),
              content: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(l10n.groupsCleanupDesc),
                  const SizedBox(height: 10),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: clearAllPending,
                    onChanged: (v) =>
                        setDialogState(() => clearAllPending = v ?? false),
                    title: Text(l10n.groupsCleanupAllPending),
                  ),
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: clearAllAttachments,
                    onChanged: (v) =>
                        setDialogState(() => clearAllAttachments = v ?? false),
                    title: Text(l10n.groupsCleanupAllAttachments),
                  ),
                ],
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(ctx, false),
                  child: Text(l10n.commonCancel),
                ),
                FilledButton(
                  style: (clearAllPending || clearAllAttachments)
                      ? FilledButton.styleFrom(
                          backgroundColor: cs.error,
                          foregroundColor: cs.onError,
                        )
                      : null,
                  onPressed: () => Navigator.pop(ctx, true),
                  child: Text(l10n.groupsCleanupExecute),
                ),
              ],
            );
          },
        ),
      );
      if (ok != true || !mounted) return;
    }

    try {
      final summary = await widget.controller.cleanupStorage(
        clearAllPending: clearAllPending,
        clearAllAttachments: clearAllAttachments,
      );
      if (!mounted) return;
      final removedOrphans =
          summary['removed_orphan_files'] ?? summary['removed_orphans'] ?? 0;
      _snack(
        context.l10n.groupsCleanupSummary(
          '${summary['removed_sessions'] ?? 0}',
          '${summary['removed_pending'] ?? 0}',
          '${summary['removed_attachments'] ?? 0}',
          '$removedOrphans',
        ),
      );
    } catch (e) {
      if (mounted) {
        _snack(
          friendlyAdminError(e, fallback: context.l10n.groupsCleanupFailed),
        );
      }
    }
  }

  Future<void> _handleServiceAction(String action, {String? unit}) async {
    final l10n = context.l10n;
    final label = switch (action) {
      'restart' => l10n.dashServiceActionRestart,
      'start' => l10n.dashServiceActionStart,
      'stop' => l10n.dashServiceActionStop,
      _ => action,
    };
    final targetName =
        unit ?? widget.controller.activeProfile?.serviceName ?? 'chat';
    if (action == 'stop' || action == 'restart') {
      final ok = await showDialog<bool>(
        context: context,
        builder: (ctx) {
          final dl10n = ctx.l10n;
          return AlertDialog(
            title: Text(dl10n.dashConfirmServiceTitle(label, targetName)),
            content: Text(
              action == 'stop'
                  ? dl10n.dashConfirmStopBody
                  : dl10n.dashConfirmRestartBody,
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx, false),
                child: Text(dl10n.commonCancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, true),
                child: Text(dl10n.dashConfirmServiceBtn(label)),
              ),
            ],
          );
        },
      );
      if (ok != true || !mounted) return;
    }
    try {
      await widget.controller.controlService(action, unitOverride: unit);
      if (mounted) _snack(context.l10n.dashServiceSuccess(label, targetName));
    } catch (e) {
      if (mounted) {
        _snack(
          friendlyAdminError(
            e,
            fallback: context.l10n.dashServiceFailed(label),
          ),
        );
      }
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
      acceptedTypeGroups: [
        XTypeGroup(
          label: context.l10n.backupFileFilterLabel,
          extensions: const ['db', 'sqlite'],
        ),
      ],
    );
    if (location == null || !mounted) return;
    try {
      final bytes =
          await widget.controller.downloadDatabaseBackup(location.path);
      if (mounted) {
        _snack(
          context.l10n.backupDownloadSuccess(
            formatBytes(bytes),
            location.path,
          ),
        );
      }
    } catch (e) {
      if (mounted) {
        _snack(
          friendlyAdminError(e, fallback: context.l10n.backupDownloadFailed),
        );
      }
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
    final l10n = context.l10n;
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
                    l10n.usersLegacyServerNotice(
                      widget.controller.activeProfile?.appDir ?? '/opt/chat',
                    ),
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
              label: l10n.usersStatTotal,
              value: '${snap.users.length}',
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.circle,
              label: l10n.usersStatOnline,
              value: '$onlineTotal',
              subValue: snap.overview.liveFeaturesSupported
                  ? l10n.usersStatOnlineLiveSub
                  : l10n.usersStatOnlineLegacySub,
              accent: Colors.green,
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.devices_outlined,
              label: l10n.usersStatSessions,
              value: '$sessTotal',
              subValue: l10n.usersStatSessionsSub,
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.vpn_key_outlined,
              label: l10n.usersStatKeys,
              value: '$keysReady / ${snap.users.length}',
              subValue: l10n.usersStatKeysSub,
            ),
          ],
        ),
        const SizedBox(height: 18),
        Row(
          children: [
            SizedBox(
              width: 280,
              child: TextField(
                decoration: InputDecoration(
                  hintText: l10n.usersSearchHint,
                  prefixIcon: const Icon(Icons.search, size: 20),
                  isDense: true,
                  border: const OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _userSearch = v),
              ),
            ),
            const Spacer(),
            FilledButton.icon(
              onPressed: busy ? null : _showCreateUserDialog,
              icon: const Icon(Icons.person_add_alt_1, size: 18),
              label: Text(l10n.usersCreateBtn),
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
                      snap.users.isEmpty
                          ? l10n.usersEmptyList
                          : l10n.usersNoSearchMatch,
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
    final l10n = context.l10n;
    final metaLine = (u.online && u.onlineSince != null)
        ? l10n.usersMetaCreatedOnline(u.id, u.createdAt, u.onlineSince!)
        : l10n.usersMetaCreated(u.id, u.createdAt);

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
                        u.online ? l10n.commonOnline : l10n.commonOffline,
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
                  metaLine,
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
                    u.hasKeyBundle
                        ? Icons.verified_outlined
                        : Icons.hourglass_empty,
                    size: 15,
                    color: u.hasKeyBundle ? cs.primary : cs.outline,
                  ),
                  label: Text(
                    u.hasKeyBundle ? l10n.usersKeysReady : l10n.usersKeysNotInit,
                    style: const TextStyle(fontSize: 12),
                  ),
                ),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    l10n.usersSessionPendingChip(
                      u.activeSessions,
                      u.pendingCount,
                    ),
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
                      l10n.usersChipForceScreenshot,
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
                      l10n.usersChipForceRecording,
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
                label: Text(l10n.usersActionScreenSec),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: busy ? null : () => _showResetPasswordDialog(u),
                icon: const Icon(Icons.lock_reset, size: 17),
                label: Text(l10n.usersActionResetPwd),
              ),
              const SizedBox(width: 8),
              OutlinedButton.icon(
                onPressed: busy ? null : () => _confirmKickUser(u),
                icon: const Icon(Icons.logout, size: 17),
                label: Text(l10n.usersActionKick),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: l10n.usersActionDeleteTooltip,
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
    final l10n = context.l10n;
    final busy = widget.controller.isBusy;
    final showUsers = snap.features.showUsers;
    final showOnline = snap.features.showOnline;
    final forceSs = snap.features.forcePreventScreenshot;
    final forceSr = snap.features.forcePreventScreenRecording;

    final matrixSummary = switch ((showUsers, showOnline)) {
      (true, true) => l10n.policyMatrixBothOn,
      (true, false) => l10n.policyMatrixUsersOnly,
      (false, true) => l10n.policyMatrixOnlineOnly,
      (false, false) => l10n.policyMatrixBothOff,
    };

    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        Text(
          l10n.policyTitle,
          style: Theme.of(context)
              .textTheme
              .titleLarge
              ?.copyWith(fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        Text(
          l10n.policySubtitle,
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
                Flexible(
                  child: Text(
                    l10n.policyShowUsersTitle,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 10),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    showUsers ? l10n.commonEnabled : l10n.commonDisabled,
                  ),
                ),
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(l10n.policyShowUsersDesc),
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
                Flexible(
                  child: Text(
                    l10n.policyShowOnlineTitle,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 10),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    showOnline ? l10n.commonEnabled : l10n.commonDisabled,
                  ),
                ),
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(l10n.policyShowOnlineDesc),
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
              color: forceSs
                  ? cs.error.withValues(alpha: 0.5)
                  : cs.outlineVariant,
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
              child: Icon(
                Icons.screenshot_monitor_outlined,
                color: cs.onErrorContainer,
              ),
            ),
            title: Row(
              children: [
                Flexible(
                  child: Text(
                    l10n.policyForceScreenshotTitle,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 10),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    forceSs ? l10n.commonForcedOn : l10n.commonNotForced,
                  ),
                ),
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(l10n.policyForceScreenshotDesc),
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
              color: forceSr
                  ? cs.error.withValues(alpha: 0.5)
                  : cs.outlineVariant,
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
              child: Icon(
                Icons.videocam_off_outlined,
                color: cs.onErrorContainer,
              ),
            ),
            title: Row(
              children: [
                Flexible(
                  child: Text(
                    l10n.policyForceRecordingTitle,
                    style: const TextStyle(fontWeight: FontWeight.w600),
                  ),
                ),
                const SizedBox(width: 10),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(
                    forceSr ? l10n.commonForcedOn : l10n.commonNotForced,
                  ),
                ),
              ],
            ),
            subtitle: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(l10n.policyForceRecordingDesc),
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

  Widget _buildGroupsAndStorageTab(
    BuildContext context,
    DashboardSnapshot snap,
  ) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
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
              label: l10n.groupsStatDbSize,
              value: formatBytes(st.dbBytes),
              subValue: st.dbPath,
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.mark_email_unread_outlined,
              label: l10n.groupsStatPending,
              value: l10n.groupsStatPendingValue(st.pendingCount),
              subValue: l10n.groupsStatPendingSub(formatBytes(st.pendingBytes)),
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.attach_file,
              label: l10n.groupsStatAttachments,
              value: l10n.groupsStatAttachmentsValue(st.attachmentDiskFiles),
              subValue: l10n.groupsStatAttachmentsSub(
                formatBytes(st.attachmentDiskBytes),
              ),
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.key_outlined,
              label: l10n.groupsStatSessions,
              value: l10n.groupsStatSessionsValue(st.sessionCount),
              subValue: l10n.groupsStatSessionsSub(st.expiredSessionCount),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Row(
          children: [
            FilledButton.tonalIcon(
              onPressed: busy ? null : () => _handleCleanup(deepPrompt: false),
              icon: const Icon(Icons.cleaning_services_outlined, size: 18),
              label: Text(l10n.groupsBtnQuickCleanup),
            ),
            const SizedBox(width: 12),
            OutlinedButton.icon(
              onPressed: busy ? null : () => _handleCleanup(deepPrompt: true),
              icon: const Icon(Icons.delete_sweep_outlined, size: 18),
              label: Text(l10n.groupsBtnDeepCleanup),
            ),
          ],
        ),
        const SizedBox(height: 26),
        Text(
          l10n.groupsListHeader(snap.groups.length),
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
                      l10n.groupsEmpty,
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
                                        l10n.groupsMemberCount(
                                          snap.groups[i].members.length,
                                        ),
                                        style: TextStyle(
                                          color: cs.onSurfaceVariant,
                                          fontSize: 13,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    l10n.groupsMetaLine(
                                      snap.groups[i].id,
                                      snap.groups[i].createdBy,
                                      snap.groups[i].createdAt,
                                      snap.groups[i].pendingCount,
                                    ),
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
                              label: Text(l10n.groupsDissolveBtn),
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
    final l10n = context.l10n;
    final busy = widget.controller.isBusy;
    final ov = snap.overview;
    final serviceName = widget.controller.activeProfile?.serviceName ?? 'chat';
    final serviceUnit =
        serviceName.endsWith('.service') ? serviceName : '$serviceName.service';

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
              label: l10n.dashStatHostOs,
              value: ov.hostname,
              subValue: ov.osPrettyName,
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.schedule,
              label: l10n.dashStatUptimeLoad,
              value: translateRemoteUptime(ov.uptimeText),
              subValue: l10n.dashStatLoadAvg(ov.loadAvg),
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.memory,
              label: l10n.dashStatMemory((memRatio * 100).toStringAsFixed(0)),
              value: formatBytes(ov.memoryUsedBytes),
              subValue: l10n.dashStatMemorySub(
                formatBytes(ov.memoryTotalBytes),
              ),
            ),
            const SizedBox(width: 12),
            _statCard(
              context,
              icon: Icons.pie_chart_outline,
              label: l10n.dashStatDisk((diskRatio * 100).toStringAsFixed(0)),
              value: formatBytes(ov.diskUsedBytes),
              subValue: l10n.dashStatDiskSub(formatBytes(ov.diskTotalBytes)),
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
                      Text(
                        l10n.dashSystemdTitle,
                        style: const TextStyle(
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
                                  l10n.dashChatServiceLine(
                                    serviceUnit,
                                    ov.chatServiceStatus,
                                  ),
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                if (ov.chatServiceSince.isNotEmpty)
                                  Text(
                                    l10n.dashServiceSince(ov.chatServiceSince),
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
                            label: Text(l10n.dashServiceActionRestart),
                          ),
                          const SizedBox(width: 8),
                          if (!ov.chatServiceActive)
                            FilledButton.icon(
                              onPressed: busy
                                  ? null
                                  : () => _handleServiceAction('start'),
                              icon: const Icon(Icons.play_arrow, size: 18),
                              label: Text(l10n.dashServiceActionStart),
                            )
                          else
                            OutlinedButton.icon(
                              onPressed: busy
                                  ? null
                                  : () => _handleServiceAction('stop'),
                              icon: const Icon(Icons.stop, size: 18),
                              label: Text(l10n.dashServiceActionStop),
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
                              l10n.dashNginxServiceLine(ov.nginxServiceStatus),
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
                            label: Text(l10n.dashRestartNginx),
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
                      Text(
                        l10n.backupCardTitle,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        l10n.backupCardDesc,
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
                          label: Text(l10n.backupDownloadBtn),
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
              l10n.logsHeader(serviceName),
              style: Theme.of(context)
                  .textTheme
                  .titleMedium
                  ?.copyWith(fontWeight: FontWeight.w700),
            ),
            const Spacer(),
            SegmentedButton<int>(
              segments: [
                ButtonSegment(value: 120, label: Text(l10n.logsLinesLabel(120))),
                ButtonSegment(value: 300, label: Text(l10n.logsLinesLabel(300))),
                ButtonSegment(value: 600, label: Text(l10n.logsLinesLabel(600))),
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
              label: Text(l10n.logsRefreshBtn),
            ),
            const SizedBox(width: 8),
            OutlinedButton.icon(
              onPressed: widget.controller.serviceLogs.isEmpty
                  ? null
                  : () async {
                      await Clipboard.setData(
                        ClipboardData(text: widget.controller.serviceLogs),
                      );
                      if (context.mounted) _snack(context.l10n.logsCopied);
                    },
              icon: const Icon(Icons.copy, size: 18),
              label: Text(l10n.commonCopy),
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
    final l10n = context.l10n;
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
                              ? l10n.dashChatRunning
                              : l10n.dashChatStopped,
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
                  Text(l10n.dashAutoRefresh, style: const TextStyle(fontSize: 13)),
                  Switch(
                    value: widget.controller.autoRefreshEnabled,
                    onChanged: widget.controller.setAutoRefresh,
                  ),
                ],
              ),
              const SizedBox(width: 4),
              IconButton(
                tooltip: l10n.dashRefreshAllTooltip,
                onPressed: busy
                    ? null
                    : () async {
                        try {
                          await widget.controller.refreshSnapshot();
                        } catch (e) {
                          if (context.mounted) {
                            _snack(
                              friendlyAdminError(
                                e,
                                fallback: context.l10n.dashRefreshFailed,
                              ),
                            );
                          }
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
              const SizedBox(width: 6),
              const Center(child: LanguageSwitcherButton()),
              const SizedBox(width: 6),
              TextButton.icon(
                onPressed: () => widget.controller.disconnect(),
                icon: const Icon(Icons.link_off, size: 18),
                label: Text(l10n.dashDisconnect),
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
                      minExtendedWidth: 200,
                      selectedIndex: _selectedTab,
                      onDestinationSelected: (idx) =>
                          setState(() => _selectedTab = idx),
                      destinations: [
                        NavigationRailDestination(
                          icon: const Icon(Icons.people_alt_outlined),
                          selectedIcon: const Icon(Icons.people_alt),
                          label: Text(l10n.dashNavUsers),
                        ),
                        NavigationRailDestination(
                          icon: const Icon(Icons.tune_outlined),
                          selectedIcon: const Icon(Icons.tune),
                          label: Text(l10n.dashNavFeatures),
                        ),
                        NavigationRailDestination(
                          icon: const Icon(Icons.storage_outlined),
                          selectedIcon: const Icon(Icons.storage),
                          label: Text(l10n.dashNavGroupsStorage),
                        ),
                        NavigationRailDestination(
                          icon: const Icon(Icons.terminal_outlined),
                          selectedIcon: const Icon(Icons.terminal),
                          label: Text(l10n.dashNavOpsLogs),
                        ),
                        NavigationRailDestination(
                          icon: const Icon(Icons.info_outline),
                          selectedIcon: const Icon(Icons.info),
                          label: Text(l10n.commonAbout),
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
