import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_info.dart';
import '../chat_client.dart';
import '../error_utils.dart';
import '../l10n/app_locale.dart';
import '../screen_security.dart';
import '../update_checker.dart';
import '../vault.dart';
import '../window_prefs.dart';
import 'login_page.dart';

/// 设置大类。
enum SettingsSection { account, security, notifications, about }

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.client, this.section});

  final ChatClient client;

  /// 为 null 时展示大类列表，否则展示对应大类的详细选项。
  final SettingsSection? section;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _busy = false;
  bool _bioAvailable = false;
  bool _hasPin = false;
  bool _hasBio = false;
  bool _closeToTray = true;
  bool _preventScreenshot = true;
  bool _preventScreenRecording = true;
  bool _autoCheckUpdate = false;
  bool _checkingUpdate = false;
  String? _updateStatusSubtitle;

  /// 本地存储命名空间（服务器 + 用户名），用于所有保险库操作。
  String get _user => widget.client.storageId;

  @override
  void initState() {
    super.initState();
    _loadCapabilities();
    UpdateChecker.readAutoCheckEnabled().then((v) {
      if (mounted) setState(() => _autoCheckUpdate = v);
    });
    if (WindowCloseBehavior.isSupported) {
      WindowCloseBehavior.readCloseToTray().then((v) {
        if (mounted) setState(() => _closeToTray = v);
      });
    }
    if (ScreenSecurity.isSupported) {
      ScreenSecurity.readPreferences().then((p) {
        if (mounted) {
          setState(() {
            _preventScreenshot = p.userPreventScreenshot;
            _preventScreenRecording = p.userPreventScreenRecording;
          });
        }
      });
    }
  }

  bool get _isServerForcedScreenshot =>
      ScreenSecurity.serverForcedScreenshotNotifier.value ||
      widget.client.isServerForcePreventScreenshot;

  bool get _isServerForcedScreenRecording =>
      ScreenSecurity.serverForcedScreenRecordingNotifier.value ||
      widget.client.isServerForcePreventScreenRecording;

  Future<void> _togglePreventScreenshot(bool enabled) async {
    final l10n = context.l10n;
    if (!enabled && _isServerForcedScreenshot) {
      _snack(l10n.settingsForceScreenshotBlocked);
      return;
    }
    final ok = await ScreenSecurity.update(preventScreenshot: enabled);
    if (!mounted) return;
    if (!ok && !enabled && ScreenSecurity.isServerForcedScreenshot) {
      _snack(context.l10n.settingsForceScreenshotBlocked);
      return;
    }
    setState(() => _preventScreenshot = enabled);
    if (!ok) {
      _snack(context.l10n.settingsScreenSecurityFailed);
    } else {
      _snack(
        enabled
            ? context.l10n.settingsPreventScreenshotEnabled
            : context.l10n.settingsPreventScreenshotDisabled,
      );
    }
  }

  Future<void> _togglePreventScreenRecording(bool enabled) async {
    final l10n = context.l10n;
    if (!enabled && _isServerForcedScreenRecording) {
      _snack(l10n.settingsForceRecordingBlocked);
      return;
    }
    final ok = await ScreenSecurity.update(preventScreenRecording: enabled);
    if (!mounted) return;
    if (!ok && !enabled && ScreenSecurity.isServerForcedScreenRecording) {
      _snack(context.l10n.settingsForceRecordingBlocked);
      return;
    }
    setState(() => _preventScreenRecording = enabled);
    if (!ok) {
      _snack(context.l10n.settingsRecordingSecurityFailed);
    } else {
      _snack(
        enabled
            ? context.l10n.settingsPreventRecordingEnabled
            : context.l10n.settingsPreventRecordingDisabled,
      );
    }
  }

  Future<void> _loadCapabilities() async {
    final vm = VaultManager.instance;
    final bioAvail = await vm.isBiometricAvailable();
    final hasPin = await vm.hasPinUnlock(_user);
    final hasBio = await vm.hasBiometricUnlock(_user);
    if (!mounted) return;
    setState(() {
      _bioAvailable = bioAvail;
      _hasPin = hasPin;
      _hasBio = hasBio;
    });
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<String?> _promptMasterPassword({String? title}) async {
    final ctrl = TextEditingController();
    var obscure = true;
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final l10n = ctx.l10n;
          return AlertDialog(
            title: Text(title ?? l10n.settingsVerifyMasterPwdTitle),
            content: TextField(
              controller: ctrl,
              autofocus: true,
              obscureText: obscure,
              decoration: InputDecoration(
                labelText: l10n.settingsMasterPwdLabel,
                border: const OutlineInputBorder(),
                suffixIcon: IconButton(
                  tooltip: obscure
                      ? l10n.commonShowPassword
                      : l10n.commonHidePassword,
                  icon: Icon(obscure ? Icons.visibility_off : Icons.visibility),
                  onPressed: () => setDialogState(() => obscure = !obscure),
                ),
              ),
              onSubmitted: (_) => Navigator.pop(ctx, ctrl.text),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(ctx),
                child: Text(l10n.commonCancel),
              ),
              FilledButton(
                onPressed: () => Navigator.pop(ctx, ctrl.text),
                child: Text(l10n.commonConfirm),
              ),
            ],
          );
        },
      ),
    );
    ctrl.dispose();
    return res;
  }

  Future<void> _selectUnlockMethod(UnlockMethod method) async {
    if (_busy) return;
    final prefs = widget.client.prefs;
    if (method == UnlockMethod.password) {
      await widget.client.updatePrefs(prefs.copyWith(unlockMethod: method));
      if (!mounted) return;
      _snack(context.l10n.settingsSwitchedToMaster);
      return;
    }

    if (method == UnlockMethod.pin) {
      if (!_hasPin) {
        final ok = await _configurePin();
        if (!ok) return;
      }
      await widget.client.updatePrefs(
        widget.client.prefs.copyWith(unlockMethod: UnlockMethod.pin),
      );
      if (!mounted) return;
      _snack(context.l10n.settingsSwitchedToPin);
      return;
    }

    if (method == UnlockMethod.biometric) {
      if (!_bioAvailable) {
        _snack(context.l10n.settingsBioUnsupportedDevice);
        return;
      }
      if (!_hasBio) {
        final ok = await _enableBiometric();
        if (!ok) return;
      }
      await widget.client.updatePrefs(
        widget.client.prefs.copyWith(unlockMethod: UnlockMethod.biometric),
      );
      if (!mounted) return;
      _snack(context.l10n.settingsSwitchedToBio);
    }
  }

  /// 配置/修改 PIN 码：表单校验和异步写入都在弹窗内完成，出错时不关闭弹窗。
  Future<bool> _configurePin() async {
    final pwdCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    final confirmPinCtrl = TextEditingController();
    var obscurePwd = true;
    var submitting = false;
    String? inlineError;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final cs = Theme.of(ctx).colorScheme;
          final l10n = ctx.l10n;
          Future<void> submit() async {
            if (submitting) return;
            final pwd = pwdCtrl.text;
            final pin = pinCtrl.text.trim();
            final confirmPin = confirmPinCtrl.text.trim();
            if (pwd.isEmpty) {
              setDialogState(
                () => inlineError = l10n.settingsErrCurrentMasterEmpty,
              );
              return;
            }
            if (!RegExp(r'^\d{6,8}$').hasMatch(pin)) {
              setDialogState(
                () => inlineError = l10n.welcomeErrPinDigits(
                  VaultManager.minPinLength,
                  VaultManager.maxPinLength,
                ),
              );
              return;
            }
            if (pin != confirmPin) {
              setDialogState(() => inlineError = l10n.welcomeErrPinMismatch);
              return;
            }
            setDialogState(() {
              submitting = true;
              inlineError = null;
            });
            try {
              await VaultManager.instance.enablePinUnlock(
                _user,
                pwd,
                pin,
                serverBase: widget.client.base,
              );
              if (ctx.mounted) Navigator.pop(ctx, true);
            } catch (e) {
              debugPrint('设置 PIN 码失败: $e');
              if (ctx.mounted) {
                setDialogState(() {
                  submitting = false;
                  inlineError = friendlyErrorMessage(
                    e,
                    fallback: ctx.l10n.settingsErrSetPinFallback,
                  );
                });
              }
            }
          }

          return AlertDialog(
            title: Text(
              _hasPin ? l10n.settingsEditPinTitle : l10n.settingsEnablePinTitle,
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.settingsPinDialogInfo,
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pwdCtrl,
                    obscureText: obscurePwd,
                    enabled: !submitting,
                    decoration: InputDecoration(
                      labelText: l10n.settingsMasterPwdLabel,
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: obscurePwd
                            ? l10n.commonShowPassword
                            : l10n.commonHidePassword,
                        icon: Icon(
                          obscurePwd ? Icons.visibility_off : Icons.visibility,
                        ),
                        onPressed: () =>
                            setDialogState(() => obscurePwd = !obscurePwd),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: pinCtrl,
                    obscureText: true,
                    enabled: !submitting,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    maxLength: VaultManager.maxPinLength,
                    decoration: InputDecoration(
                      labelText: l10n.settingsNewPinLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: confirmPinCtrl,
                    obscureText: true,
                    enabled: !submitting,
                    keyboardType: TextInputType.number,
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                    maxLength: VaultManager.maxPinLength,
                    decoration: InputDecoration(
                      labelText: l10n.settingsConfirmPinLabel,
                      border: const OutlineInputBorder(),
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
                onPressed: submitting ? null : () => Navigator.pop(ctx, false),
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
                    : Text(l10n.commonSave),
              ),
            ],
          );
        },
      ),
    );
    pwdCtrl.dispose();
    pinCtrl.dispose();
    confirmPinCtrl.dispose();

    if (ok == true) {
      await _loadCapabilities();
      if (mounted) _snack(context.l10n.settingsPinSavedSnack);
      return true;
    }
    return false;
  }

  Future<void> _disablePin() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final l10n = ctx.l10n;
        return AlertDialog(
          title: Text(l10n.settingsDisablePinTitle),
          content: Text(l10n.settingsDisablePinBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.commonCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.commonDeleteConfirm),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await VaultManager.instance.disablePinUnlock(_user);
      final latestPrefs = await VaultManager.instance.loadPrefs(_user);
      await widget.client.updatePrefs(latestPrefs);
      await _loadCapabilities();
      if (mounted) _snack(context.l10n.settingsPinDisabledSnack);
    } catch (e) {
      debugPrint('删除 PIN 码失败: $e');
      if (mounted) {
        _snack(
          friendlyErrorMessage(
            e,
            fallback: context.l10n.settingsDisablePinFailedFallback,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _enableBiometric() async {
    final pwd = await _promptMasterPassword(
      title: context.l10n.settingsVerifyMasterForBioTitle,
    );
    if (!mounted || pwd == null || pwd.isEmpty) return false;

    setState(() => _busy = true);
    try {
      await VaultManager.instance.enableBiometricUnlock(
        _user,
        pwd,
        serverBase: widget.client.base,
      );
      await _loadCapabilities();
      return true;
    } catch (e) {
      debugPrint('启用生物验证失败: $e');
      if (mounted) {
        _snack(
          friendlyErrorMessage(
            e,
            fallback: context.l10n.settingsEnableBioFailedFallback,
          ),
        );
      }
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disableBiometric() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final l10n = ctx.l10n;
        return AlertDialog(
          title: Text(l10n.settingsDisableBioTitle),
          content: Text(l10n.settingsDisableBioBody),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.commonCancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(l10n.commonDeleteConfirm),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;
    setState(() => _busy = true);
    try {
      await VaultManager.instance.disableBiometricUnlock(_user);
      final latestPrefs = await VaultManager.instance.loadPrefs(_user);
      await widget.client.updatePrefs(latestPrefs);
      await _loadCapabilities();
      if (mounted) _snack(context.l10n.settingsBioDisabledSnack);
    } catch (e) {
      debugPrint('删除生物验证失败: $e');
      if (mounted) {
        _snack(
          friendlyErrorMessage(
            e,
            fallback: context.l10n.settingsDisableBioFailedFallback,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  /// 修改本地主密码：在弹窗内校验并执行，失败时不关闭弹窗。
  Future<void> _changeMasterPassword() async {
    final oldCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    var obscure = true;
    var submitting = false;
    String? inlineError;

    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final cs = Theme.of(ctx).colorScheme;
          final l10n = ctx.l10n;
          Future<void> submit() async {
            if (submitting) return;
            final oldPwd = oldCtrl.text;
            final newPwd = newCtrl.text;
            final confirmPwd = confirmCtrl.text;
            if (oldPwd.isEmpty) {
              setDialogState(
                () => inlineError = l10n.settingsErrCurrentMasterEmpty,
              );
              return;
            }
            if (newPwd.length < VaultManager.minMasterPasswordLength) {
              setDialogState(
                () => inlineError = l10n.settingsErrNewMasterMinLength(
                  VaultManager.minMasterPasswordLength,
                ),
              );
              return;
            }
            if (newPwd != confirmPwd) {
              setDialogState(
                () => inlineError = l10n.settingsErrNewMasterMismatch,
              );
              return;
            }
            setDialogState(() {
              submitting = true;
              inlineError = null;
            });
            try {
              await VaultManager.instance.changePassword(
                _user,
                oldPwd,
                newPwd,
                serverBase: widget.client.base,
              );
              if (ctx.mounted) Navigator.pop(ctx, true);
            } catch (e) {
              debugPrint('修改主密码失败: $e');
              if (ctx.mounted) {
                setDialogState(() {
                  submitting = false;
                  inlineError = friendlyErrorMessage(
                    e,
                    fallback: ctx.l10n.settingsErrChangeMasterFallback,
                  );
                });
              }
            }
          }

          return AlertDialog(
            title: Text(l10n.settingsChangeMasterTitle),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.settingsChangeMasterInfo,
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: oldCtrl,
                    obscureText: obscure,
                    enabled: !submitting,
                    decoration: InputDecoration(
                      labelText: l10n.settingsCurrentMasterLabel,
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: obscure
                            ? l10n.commonShowPassword
                            : l10n.commonHidePassword,
                        icon: Icon(
                          obscure ? Icons.visibility_off : Icons.visibility,
                        ),
                        onPressed: () =>
                            setDialogState(() => obscure = !obscure),
                      ),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: newCtrl,
                    obscureText: obscure,
                    enabled: !submitting,
                    decoration: InputDecoration(
                      labelText: l10n.settingsNewMasterLabel,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: confirmCtrl,
                    obscureText: obscure,
                    enabled: !submitting,
                    decoration: InputDecoration(
                      labelText: l10n.settingsConfirmNewMasterLabel,
                      border: const OutlineInputBorder(),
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
                onPressed: submitting ? null : () => Navigator.pop(ctx, false),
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
                    : Text(l10n.commonEdit),
              ),
            ],
          );
        },
      ),
    );
    oldCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();

    if (ok == true) {
      await _loadCapabilities();
      final latestPrefs = await VaultManager.instance.loadPrefs(_user);
      await widget.client.updatePrefs(latestPrefs);
      if (mounted) {
        _snack(context.l10n.settingsMasterChangedSnack);
      }
    }
  }

  Future<void> _pickAutoLockTimeout() async {
    final l10n = context.l10n;
    final options = <(int, String)>[
      (0, l10n.settingsAutoLockImmediate),
      (60, l10n.welcomeTimeout1Min),
      (300, l10n.settingsAutoLock5MinDefault),
      (900, l10n.welcomeTimeout15Min),
      (-1, l10n.settingsAutoLockNeverPureWarm),
    ];
    final current = widget.client.prefs.autoLockSeconds;
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(ctx.l10n.settingsAutoLockDialogTitle),
        children: options
            .map(
              (o) => SimpleDialogOption(
                onPressed: () => Navigator.pop(ctx, o.$1),
                child: Row(
                  children: [
                    Icon(
                      current == o.$1
                          ? Icons.radio_button_checked
                          : Icons.radio_button_unchecked,
                      size: 20,
                    ),
                    const SizedBox(width: 10),
                    Expanded(child: Text(o.$2)),
                  ],
                ),
              ),
            )
            .toList(),
      ),
    );
    if (picked == null) return;
    await widget.client.updatePrefs(
      widget.client.prefs.copyWith(autoLockSeconds: picked),
    );
  }

  String _autoLockLabel(int secs) {
    final l10n = context.l10n;
    return switch (secs) {
      0 => l10n.settingsAutoLockImmediate,
      60 => l10n.welcomeTimeout1Min,
      300 => l10n.welcomeTimeout5Min,
      900 => l10n.welcomeTimeout15Min,
      -1 => l10n.welcomeTimeoutNever,
      _ => l10n.settingsAutoLockSeconds(secs),
    };
  }

  Future<void> _logoutOnly() async {
    if (_busy) return;
    setState(() => _busy = true);
    final client = widget.client;
    await client.logout();
    if (!mounted) return;
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      client.dispose();
    });
  }

  Future<void> _wipeLocalData() async {
    if (_busy) return;
    final cs = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final l10n = ctx.l10n;
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.delete_forever, color: cs.error),
              const SizedBox(width: 8),
              Expanded(child: Text(l10n.settingsWipeTitle)),
            ],
          ),
          content: Text(l10n.settingsWipeBody),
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
              child: Text(l10n.settingsWipeConfirmButton),
            ),
          ],
        );
      },
    );
    if (confirmed != true || !mounted) return;

    final pwd = await _promptMasterPassword(
      title: context.l10n.settingsVerifyMasterForWipeTitle,
    );
    if (pwd == null || pwd.isEmpty || !mounted) return;

    setState(() => _busy = true);
    try {
      final verifySession = await VaultManager.instance.unlock(
        _user,
        pwd,
        serverBase: widget.client.base,
      );
      verifySession.lock();
    } catch (e) {
      debugPrint('清除数据主密码校验失败: $e');
      if (mounted) {
        setState(() => _busy = false);
        _snack(
          friendlyErrorMessage(
            e,
            fallback: context.l10n.settingsWipeVerifyFailedFallback,
          ),
        );
      }
      return;
    }

    final client = widget.client;
    final errors = await client.wipeLocalData();
    if (!mounted) return;
    if (errors.isNotEmpty) {
      debugPrint('wipeLocalData 部分步骤存在异常: ${errors.join('; ')}');
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const LoginPage()),
      (route) => false,
    );
    WidgetsBinding.instance.addPostFrameCallback((_) {
      client.dispose();
    });
  }

  /// 选择 Windows 关闭窗口行为；选择直接退出时二次确认将无法收到通知。
  Future<void> _selectCloseBehavior(bool closeToTray) async {
    if (closeToTray == _closeToTray) return;
    if (!closeToTray) {
      final cs = Theme.of(context).colorScheme;
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (ctx) {
          final l10n = ctx.l10n;
          return AlertDialog(
            title: Row(
              children: [
                Icon(Icons.notifications_off_outlined, color: cs.error),
                const SizedBox(width: 8),
                Expanded(child: Text(l10n.settingsWinExitConfirmTitle)),
              ],
            ),
            content: Text(l10n.settingsWinExitConfirmBody),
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
                child: Text(l10n.settingsWinExitConfirmButton),
              ),
            ],
          );
        },
      );
      if (confirmed != true || !mounted) return;
    }
    await WindowCloseBehavior.setCloseToTray(closeToTray);
    if (!mounted) return;
    setState(() => _closeToTray = closeToTray);
    _snack(
      closeToTray
          ? context.l10n.settingsWinCloseToTraySnack
          : context.l10n.settingsWinCloseExitSnack,
    );
  }

  Future<void> _showLanguageDialog() async {
    final current = AppLocaleController.instance.language;
    final picked = await showDialog<AppLanguage>(
      context: context,
      builder: (ctx) {
        final l10n = ctx.l10n;
        final cs = Theme.of(ctx).colorScheme;
        return AlertDialog(
          title: Text(l10n.settingsLanguageDialogTitle),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final lang in AppLanguage.values)
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    lang == current
                        ? Icons.radio_button_checked
                        : Icons.radio_button_unchecked,
                    color: lang == current ? cs.primary : null,
                  ),
                  title: Text(lang.nativeName),
                  subtitle: Text(
                    lang == AppLanguage.zh
                        ? l10n.langSubtitleZh
                        : l10n.langSubtitleEn,
                  ),
                  onTap: () => Navigator.pop(ctx, lang),
                ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.commonCancel),
            ),
          ],
        );
      },
    );
    if (picked == null || picked == current) return;
    await AppLocaleController.instance.setLanguage(picked);
  }

  Future<void> _openSection(SettingsSection section) async {
    await Navigator.push(
      context,
      MaterialPageRoute(
        builder: (_) => SettingsPage(client: widget.client, section: section),
      ),
    );
    if (!mounted) return;
    final autoCheck = await UpdateChecker.readAutoCheckEnabled();
    if (mounted && autoCheck != _autoCheckUpdate) {
      setState(() => _autoCheckUpdate = autoCheck);
    }
    if (WindowCloseBehavior.isSupported) {
      final v = await WindowCloseBehavior.readCloseToTray();
      if (mounted && v != _closeToTray) {
        setState(() => _closeToTray = v);
      }
    }
  }

  Future<void> _toggleAutoCheckUpdate(bool enabled) async {
    await UpdateChecker.setAutoCheckEnabled(enabled);
    if (!mounted) return;
    setState(() => _autoCheckUpdate = enabled);
    _snack(
      enabled
          ? context.l10n.settingsAutoUpdateEnabledSnack
          : context.l10n.settingsAutoUpdateDisabledSnack,
    );
  }

  Future<void> _manualCheckUpdate() async {
    if (_checkingUpdate) return;
    setState(() {
      _checkingUpdate = true;
      _updateStatusSubtitle = context.l10n.settingsUpdateCheckingSubtitle;
    });
    try {
      final result = await UpdateChecker.checkLatestRelease();
      if (!mounted) return;
      if (result.hasUpdate && result.latestRelease != null) {
        final latest = result.latestRelease!;
        setState(() {
          _checkingUpdate = false;
          _updateStatusSubtitle =
              context.l10n.settingsUpdateFoundSubtitle(latest.normalizedVersion);
        });
        await UpdateChecker.showUpdateDialog(context, latest);
      } else {
        final latestText =
            context.l10n.settingsUpdateLatestSubtitle(kAppVersion);
        setState(() {
          _checkingUpdate = false;
          _updateStatusSubtitle = latestText;
        });
        _snack(latestText);
      }
    } catch (e) {
      if (!mounted) return;
      final msg = friendlyErrorMessage(
        e,
        fallback: context.l10n.updateErrGeneric,
      );
      setState(() {
        _checkingUpdate = false;
        _updateStatusSubtitle = msg;
      });
      _snack(msg);
    }
  }

  String _sectionTitle(SettingsSection? section) {
    final l10n = context.l10n;
    return switch (section) {
      null => l10n.settingsTitle,
      SettingsSection.account => l10n.settingsAccountSection,
      SettingsSection.security => l10n.settingsSecuritySection,
      SettingsSection.notifications => l10n.settingsNotificationsSection,
      SettingsSection.about => l10n.settingsAboutSection,
    };
  }

  Widget _groupHeader(String text) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
              color: cs.primary,
            ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([
        widget.client,
        AppLocaleController.instance,
      ]),
      builder: (context, _) {
        final List<Widget> children = switch (widget.section) {
          null => _buildCategoryList(),
          SettingsSection.account => _buildAccountSection(),
          SettingsSection.security => _buildSecuritySection(),
          SettingsSection.notifications => _buildNotificationSection(),
          SettingsSection.about => _buildAboutSection(),
        };
        return Scaffold(
          appBar: AppBar(title: Text(_sectionTitle(widget.section))),
          body: ListView(
            children: [...children, const SizedBox(height: 24)],
          ),
        );
      },
    );
  }

  List<Widget> _buildCategoryList() {
    final l10n = context.l10n;
    final client = widget.client;
    final prefs = client.prefs;
    final unlockLabel = switch (prefs.unlockMethod) {
      UnlockMethod.password => l10n.settingsUnlockMethodMasterShort,
      UnlockMethod.pin => l10n.settingsUnlockMethodPinShort,
      UnlockMethod.biometric => l10n.settingsUnlockMethodBioShort,
    };
    return [
      ListTile(
        leading: const Icon(Icons.account_circle_outlined),
        title: Text(l10n.settingsAccountSection),
        subtitle: Text(
          '${client.username} · ${client.base}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openSection(SettingsSection.account),
      ),
      ListTile(
        leading: const Icon(Icons.shield_outlined),
        title: Text(l10n.settingsSecuritySection),
        subtitle: Text(l10n.settingsSecuritySummary(unlockLabel)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openSection(SettingsSection.security),
      ),
      ListTile(
        leading: const Icon(Icons.notifications_outlined),
        title: Text(l10n.settingsNotificationsSection),
        subtitle: Text(
          [
            prefs.notificationsEnabled
                ? l10n.settingsNotifEnabledShort
                : l10n.settingsNotifDisabledShort,
            if (WindowCloseBehavior.isSupported)
              _closeToTray
                  ? l10n.settingsWinTrayShort
                  : l10n.settingsWinExitShort,
          ].join(' · '),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openSection(SettingsSection.notifications),
      ),
      ListTile(
        leading: const Icon(Icons.language),
        title: Text(l10n.settingsLanguage),
        subtitle: Text(AppLocaleController.instance.language.nativeName),
        trailing: const Icon(Icons.chevron_right),
        onTap: _showLanguageDialog,
      ),
      ListTile(
        leading: const Icon(Icons.info_outline),
        title: Text(l10n.settingsAboutSection),
        subtitle: const Text('$kAppName v$kAppVersion'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openSection(SettingsSection.about),
      ),
    ];
  }

  List<Widget> _buildAccountSection() {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final client = widget.client;
    final connected = client.connected;
    return [
      _groupHeader(l10n.settingsAccountInfoHeader),
      ListTile(
        leading: const Icon(Icons.person_outline),
        title: Text(l10n.settingsUsernameLabel),
        trailing: Text(client.username),
      ),
      ListTile(
        leading: const Icon(Icons.dns_outlined),
        title: Text(l10n.settingsCurrentServerLabel),
        subtitle: SelectableText(client.base),
        trailing: IconButton(
          tooltip: l10n.settingsCopyServerTooltip,
          icon: const Icon(Icons.copy, size: 20),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: client.base));
            if (mounted) _snack(context.l10n.settingsServerCopiedSnack);
          },
        ),
      ),
      ListTile(
        leading: Icon(
          connected ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
        ),
        title: Text(l10n.settingsConnectionStatusLabel),
        trailing: Text(
          connected
              ? l10n.commonOnline
              : client.reconnecting
                  ? l10n.commonReconnecting
                  : l10n.commonOffline,
          style: TextStyle(color: connected ? cs.primary : cs.tertiary),
        ),
        onTap: connected ? null : () => client.reconnectNow(),
      ),
      ListTile(
        leading: const Icon(Icons.admin_panel_settings_outlined),
        title: Text(l10n.settingsServerPolicyLabel),
        subtitle: Text(
          !client.serverConfigLoaded
              ? (connected
                  ? l10n.settingsServerPolicySyncing
                  : l10n.settingsServerPolicyOffline)
              : l10n.settingsServerPolicySummary(
                  client.canShowServerUsers
                      ? l10n.settingsPolicyEnabled
                      : l10n.settingsPolicyDisabled,
                  client.canShowOnlineStatus
                      ? l10n.settingsPolicyEnabled
                      : l10n.settingsPolicyDisabled,
                  client.isServerForcePreventScreenshot
                      ? l10n.settingsPolicyForced
                      : l10n.settingsPolicyNotForced,
                  client.isServerForcePreventScreenRecording
                      ? l10n.settingsPolicyForced
                      : l10n.settingsPolicyNotForced,
                ),
        ),
      ),
      ListTile(
        leading: const Icon(Icons.key_outlined),
        title: Text(l10n.settingsKeyIsolationTitle),
        subtitle: Text(l10n.settingsKeyIsolationSubtitle),
      ),
      const Divider(),
      ListTile(
        enabled: !_busy,
        leading: Icon(Icons.logout, color: cs.tertiary),
        title: Text(l10n.settingsLogoutTitle,
            style: TextStyle(color: cs.tertiary)),
        subtitle: Text(l10n.settingsLogoutSubtitle),
        onTap: _logoutOnly,
      ),
    ];
  }

  List<Widget> _buildSecuritySection() {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final prefs = widget.client.prefs;
    final warmSkip = prefs.skipUnlockOnWarmStart;
    return [
      _groupHeader(l10n.settingsAppLockHeader),
      SwitchListTile(
        secondary: const Icon(Icons.lock_clock_outlined),
        title: Text(l10n.welcomeSkipWarmStartTitle),
        subtitle: Text(
          warmSkip
              ? l10n.settingsSkipWarmStartOnSubtitle
              : l10n.settingsSkipWarmStartOffSubtitle,
        ),
        value: warmSkip,
        onChanged: _busy
            ? null
            : (v) => widget.client.updatePrefs(
                  prefs.copyWith(skipUnlockOnWarmStart: v),
                ),
      ),
      ListTile(
        enabled: warmSkip && !_busy,
        leading: const Icon(Icons.timer_outlined),
        title: Text(l10n.settingsAutoLockTimeoutTitle),
        subtitle: Text(
          warmSkip
              ? l10n.settingsAutoLockTimeoutOnSubtitle
              : l10n.settingsAutoLockTimeoutOffSubtitle,
        ),
        trailing: Text(
          warmSkip
              ? _autoLockLabel(prefs.autoLockSeconds)
              : l10n.welcomeTimeoutImmediate,
        ),
        onTap: (warmSkip && !_busy) ? _pickAutoLockTimeout : null,
      ),
      ListTile(
        leading: const Icon(Icons.lock_outline),
        title: Text(l10n.homeLockNowTooltip),
        subtitle: Text(l10n.settingsLockNowSubtitle),
        onTap: _busy ? null : () => widget.client.lock(),
      ),
      if (ScreenSecurity.isSupported) ...[
        _groupHeader(l10n.settingsScreenPrivacyHeader),
        ListenableBuilder(
          listenable: Listenable.merge([
            ScreenSecurity.serverForcedScreenshotNotifier,
            ScreenSecurity.serverForcedScreenRecordingNotifier,
            widget.client,
          ]),
          builder: (ctx, _) {
            final l = ctx.l10n;
            final forcedSs = _isServerForcedScreenshot;
            final forcedSr = _isServerForcedScreenRecording;
            final bannerText = switch ((forcedSs, forcedSr)) {
              (true, true) => l.settingsForceBothBanner,
              (true, false) => l.settingsForceScreenshotOnlyBanner,
              (false, true) => l.settingsForceRecordingOnlyBanner,
              (false, false) => null,
            };
            return Column(
              children: [
                if (bannerText != null)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
                    child: Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: cs.errorContainer.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.admin_panel_settings_outlined,
                            color: cs.onErrorContainer,
                            size: 20,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              bannerText,
                              style: TextStyle(
                                color: cs.onErrorContainer,
                                fontSize: 12.5,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                SwitchListTile(
                  secondary: const Icon(Icons.screenshot_outlined),
                  title: Text(l.settingsPreventScreenshotTitle),
                  subtitle: Text(
                    forcedSs
                        ? l.settingsPreventScreenshotForcedSub
                        : ScreenSecurity.isSystemCoupled
                            ? l.settingsPreventScreenshotCoupledSub
                            : l.settingsPreventScreenshotIosSub,
                  ),
                  value: forcedSs ? true : _preventScreenshot,
                  onChanged:
                      (_busy || forcedSs) ? null : _togglePreventScreenshot,
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.videocam_off_outlined),
                  title: Text(l.settingsPreventRecordingTitle),
                  subtitle: Text(
                    forcedSr
                        ? l.settingsPreventRecordingForcedSub
                        : ScreenSecurity.isSystemCoupled
                            ? l.settingsPreventRecordingCoupledSub
                            : l.settingsPreventRecordingIosSub,
                  ),
                  value: forcedSr ? true : _preventScreenRecording,
                  onChanged: (_busy || forcedSr)
                      ? null
                      : _togglePreventScreenRecording,
                ),
              ],
            );
          },
        ),
      ],
      _groupHeader(l10n.settingsUnlockMethodHeader),
      ListTile(
        leading: const Icon(Icons.vpn_key_outlined),
        title: Text(l10n.settingsUnlockMasterDefaultTitle),
        trailing: Icon(
          prefs.unlockMethod == UnlockMethod.password
              ? Icons.radio_button_checked
              : Icons.radio_button_unchecked,
        ),
        onTap: _busy ? null : () => _selectUnlockMethod(UnlockMethod.password),
      ),
      ListTile(
        leading: const Icon(Icons.pin_outlined),
        title: Text(l10n.welcomeUnlockPinTitle),
        subtitle: Text(
          _hasPin
              ? l10n.settingsPinEnabledSubtitle
              : l10n.settingsPinNotSetSubtitle,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_hasPin) ...[
              TextButton(
                onPressed: _busy ? null : _configurePin,
                child: Text(l10n.commonEdit),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: cs.error),
                onPressed: _busy ? null : _disablePin,
                child: Text(l10n.settingsDisableAndDelete),
              ),
            ],
            Icon(
              prefs.unlockMethod == UnlockMethod.pin
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
            ),
          ],
        ),
        onTap: _busy ? null : () => _selectUnlockMethod(UnlockMethod.pin),
      ),
      ListTile(
        enabled: (_bioAvailable || _hasBio) && !_busy,
        leading: const Icon(Icons.fingerprint),
        title: Text(l10n.settingsBioHardwareTitle),
        subtitle: Text(
          !_bioAvailable
              ? l10n.settingsBioUnsupportedSubtitle
              : _hasBio
                  ? l10n.settingsBioEnabledSubtitle
                  : l10n.settingsBioAvailableSubtitle,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_hasBio)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: cs.error),
                onPressed: _busy ? null : _disableBiometric,
                child: Text(l10n.settingsDisableAndDelete),
              ),
            Icon(
              prefs.unlockMethod == UnlockMethod.biometric
                  ? Icons.radio_button_checked
                  : Icons.radio_button_unchecked,
            ),
          ],
        ),
        onTap: (!_bioAvailable || _busy)
            ? null
            : () => _selectUnlockMethod(UnlockMethod.biometric),
      ),
      ListTile(
        leading: const Icon(Icons.password_outlined),
        title: Text(l10n.settingsChangeMasterTitleTile),
        subtitle: Text(l10n.settingsChangeMasterSubtitle),
        onTap: _busy ? null : _changeMasterPassword,
      ),
      _groupHeader(l10n.settingsLocalDataHeader),
      ListTile(
        enabled: !_busy,
        leading: Icon(Icons.delete_forever, color: cs.error),
        title: Text(
          l10n.settingsWipeTitle,
          style: TextStyle(color: cs.error),
        ),
        subtitle: Text(l10n.settingsWipeSubtitle),
        onTap: _wipeLocalData,
      ),
    ];
  }

  List<Widget> _buildNotificationSection() {
    final l10n = context.l10n;
    final prefs = widget.client.prefs;
    return [
      _groupHeader(l10n.welcomeNotifHeader),
      SwitchListTile(
        secondary: const Icon(Icons.notifications_outlined),
        title: Text(l10n.welcomeNotifTitle),
        subtitle: Text(l10n.welcomeNotifSubtitle),
        value: prefs.notificationsEnabled,
        onChanged: _busy
            ? null
            : (v) => widget.client.updatePrefs(
                  prefs.copyWith(notificationsEnabled: v),
                ),
      ),
      if (WindowCloseBehavior.isSupported) ...[
        _groupHeader(l10n.settingsWinCloseHeader),
        ListTile(
          leading: const Icon(Icons.minimize),
          title: Text(l10n.settingsWinTrayTitle),
          subtitle: Text(l10n.settingsWinTraySubtitle),
          trailing: Icon(
            _closeToTray
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
          ),
          onTap: _busy ? null : () => _selectCloseBehavior(true),
        ),
        ListTile(
          leading: const Icon(Icons.power_settings_new),
          title: Text(l10n.settingsWinExitTitle),
          subtitle: Text(l10n.settingsWinExitSubtitle),
          trailing: Icon(
            !_closeToTray
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
          ),
          onTap: _busy ? null : () => _selectCloseBehavior(false),
        ),
      ],
    ];
  }

  List<Widget> _buildAboutSection() {
    final l10n = context.l10n;
    return [
      _groupHeader(l10n.settingsAppInfoHeader),
      ListTile(
        leading: const Icon(Icons.apps_outlined),
        title: Text(l10n.settingsAppNameLabel),
        trailing: const Text(kAppName),
      ),
      ListTile(
        leading: const Icon(Icons.tag),
        title: Text(l10n.settingsVersionLabel),
        trailing: const Text('v$kAppVersion'),
      ),
      ListTile(
        leading: const Icon(Icons.copyright_outlined),
        title: Text(l10n.settingsCopyrightLabel),
        trailing: const Text('Wu Zhuodi'),
      ),
      _groupHeader(l10n.settingsUpdatesHeader),
      SwitchListTile(
        secondary: const Icon(Icons.autorenew_outlined),
        title: Text(l10n.welcomeAutoUpdateTitle),
        subtitle: Text(l10n.settingsAutoUpdateSubtitle),
        value: _autoCheckUpdate,
        onChanged: _toggleAutoCheckUpdate,
      ),
      ListTile(
        enabled: !_checkingUpdate,
        leading: const Icon(Icons.system_update_outlined),
        title: Text(l10n.settingsCheckUpdateTitle),
        subtitle: Text(
          _updateStatusSubtitle ?? l10n.settingsUpdateDefaultSubtitle,
        ),
        trailing: _checkingUpdate
            ? const SizedBox(
                width: 18,
                height: 18,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.chevron_right),
        onTap: _checkingUpdate ? null : _manualCheckUpdate,
      ),
    ];
  }
}
