import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../app_info.dart';
import '../browser.dart' as browser;
import '../chat_client.dart';
import '../error_utils.dart';
import '../l10n/app_locale.dart';
import '../update_checker.dart';
import '../vault.dart';
import 'login_page.dart';

/// 设置大类。
enum SettingsSection { account, security, notifications, about }

enum _UpdateCheckUiState { idle, checking, found, upToDate, error }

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
  bool _autoCheckUpdate = false;
  bool _checkingUpdate = false;
  _UpdateCheckUiState _updateUiState = _UpdateCheckUiState.idle;
  String? _foundVersion;
  String? _updateErrorMessage;

  /// 本地存储命名空间（服务器 + 用户名），用于所有保险库操作。
  String get _user => widget.client.storageId;

  @override
  void initState() {
    super.initState();
    _loadCapabilities();
    UpdateChecker.readAutoCheckEnabled().then((v) {
      if (mounted) setState(() => _autoCheckUpdate = v);
    });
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
    final l10n = context.l10n;
    final dialogTitle = title ?? l10n.settingsPromptMasterTitle;
    final ctrl = TextEditingController();
    var obscure = true;
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(dialogTitle),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            obscureText: obscure,
            decoration: InputDecoration(
              labelText: l10n.settingsMasterPasswordLabel,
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
        ),
      ),
    );
    ctrl.dispose();
    return res;
  }

  Future<void> _selectUnlockMethod(UnlockMethod method) async {
    if (_busy) return;
    final l10n = context.l10n;
    final prefs = widget.client.prefs;
    if (method == UnlockMethod.password) {
      await widget.client.updatePrefs(prefs.copyWith(unlockMethod: method));
      _snack(l10n.settingsSwitchedPassword);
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
      if (mounted) _snack(context.l10n.settingsSwitchedPin);
      return;
    }

    if (method == UnlockMethod.biometric) {
      if (!_bioAvailable) {
        _snack(l10n.settingsBioUnsupportedSnack);
        return;
      }
      if (!_hasBio) {
        final ok = await _enableBiometric();
        if (!ok) return;
      }
      await widget.client.updatePrefs(
        widget.client.prefs.copyWith(unlockMethod: UnlockMethod.biometric),
      );
      if (mounted) _snack(context.l10n.settingsSwitchedBio);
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
                () => inlineError = l10n.settingsErrEnterCurrentMaster,
              );
              return;
            }
            if (!RegExp(r'^\d{6,8}$').hasMatch(pin)) {
              setDialogState(
                () => inlineError = l10n.welcomeErrPinFormat(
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
                    fallback: l10n.settingsErrSetPinFailed,
                  );
                });
              }
            }
          }

          return AlertDialog(
            title: Text(
              _hasPin
                  ? l10n.settingsPinDialogTitleEdit
                  : l10n.settingsPinDialogTitleEnable,
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    l10n.settingsPinDialogHint,
                    style: const TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pwdCtrl,
                    obscureText: obscurePwd,
                    enabled: !submitting,
                    decoration: InputDecoration(
                      labelText: l10n.settingsMasterPasswordLabel,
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
                      labelText: l10n.welcomeConfirmPinLabel,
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
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.settingsDisablePinTitle),
        content: Text(l10n.settingsDisablePinBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.settingsConfirmDelete),
          ),
        ],
      ),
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
            fallback: context.l10n.settingsPinDisableFailed,
          ),
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _enableBiometric() async {
    final pwd = await _promptMasterPassword(
      title: context.l10n.settingsEnableBioPrompt,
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
            fallback: context.l10n.settingsEnableBioFailed,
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
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.settingsDisableBioTitle),
        content: Text(l10n.settingsDisableBioBody),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: Text(l10n.commonCancel),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(l10n.settingsConfirmDelete),
          ),
        ],
      ),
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
            fallback: context.l10n.settingsBioDisableFailed,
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
                () => inlineError = l10n.settingsErrEnterCurrentMaster,
              );
              return;
            }
            if (newPwd.length < VaultManager.minMasterPasswordLength) {
              setDialogState(
                () => inlineError = l10n.settingsErrNewMasterMinLen(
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
                    fallback: l10n.settingsErrChangeMasterFailed,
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
                    l10n.settingsChangeMasterHint,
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
      (0, l10n.settingsAutoLockBgImmediate),
      (60, l10n.settingsAutoLock1m),
      (300, l10n.settingsAutoLock5mDefault),
      (900, l10n.settingsAutoLock15m),
      (-1, l10n.settingsAutoLockNeverWarm),
    ];
    final current = widget.client.prefs.autoLockSeconds;
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: Text(l10n.settingsAutoLockTitle),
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

  String _autoLockLabel(AppLocalizations l10n, int secs) {
    return switch (secs) {
      0 => l10n.settingsAutoLockBgImmediate,
      60 => l10n.settingsAutoLock1m,
      300 => l10n.settingsAutoLock5m,
      900 => l10n.settingsAutoLock15m,
      -1 => l10n.settingsAutoLockNever,
      _ => l10n.settingsAutoLockSeconds(secs),
    };
  }

  Future<void> _pickLanguage() async {
    final current = AppLocaleController.instance.language;
    final l10n = context.l10n;
    final picked = await showDialog<AppLanguage>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.settingsLanguageDialogTitle),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final lang in AppLanguage.values)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(
                  current == lang
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                  color: current == lang
                      ? Theme.of(ctx).colorScheme.primary
                      : null,
                ),
                title: Text(lang.nativeName),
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
      ),
    );
    if (picked == null || picked == current) return;
    await AppLocaleController.instance.setLanguage(picked);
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
    final l10n = context.l10n;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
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
      ),
    );
    if (confirmed != true || !mounted) return;

    final pwd = await _promptMasterPassword(
      title: context.l10n.settingsWipePromptMaster,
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
            fallback: context.l10n.settingsWipeMasterFailed,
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
      _updateUiState = _UpdateCheckUiState.checking;
      _updateErrorMessage = null;
    });
    try {
      final result = await UpdateChecker.checkLatestRelease();
      if (!mounted) return;
      if (result.hasUpdate && result.latestRelease != null) {
        final latest = result.latestRelease!;
        setState(() {
          _checkingUpdate = false;
          _updateUiState = _UpdateCheckUiState.found;
          _foundVersion = latest.normalizedVersion;
        });
        await UpdateChecker.showUpdateDialog(context, latest);
      } else {
        setState(() {
          _checkingUpdate = false;
          _updateUiState = _UpdateCheckUiState.upToDate;
        });
        _snack(context.l10n.settingsCheckUpdateUpToDate(kAppVersion));
      }
    } catch (e) {
      if (!mounted) return;
      final msg = friendlyErrorMessage(
        e,
        fallback: context.l10n.updateErrGeneric,
      );
      setState(() {
        _checkingUpdate = false;
        _updateUiState = _UpdateCheckUiState.error;
        _updateErrorMessage = msg;
      });
      _snack(msg);
    }
  }

  String _renderUpdateStatusSubtitle(AppLocalizations l10n) {
    return switch (_updateUiState) {
      _UpdateCheckUiState.idle => l10n.settingsCheckUpdateDefaultSub,
      _UpdateCheckUiState.checking => l10n.settingsCheckUpdateCheckingSub,
      _UpdateCheckUiState.found => l10n.settingsCheckUpdateFoundSub(
        _foundVersion ?? '',
      ),
      _UpdateCheckUiState.upToDate => l10n.settingsCheckUpdateUpToDate(
        kAppVersion,
      ),
      _UpdateCheckUiState.error =>
        _updateErrorMessage ?? l10n.updateErrGeneric,
    };
  }

  String _sectionTitle(AppLocalizations l10n, SettingsSection? section) {
    return switch (section) {
      null => l10n.settingsTitle,
      SettingsSection.account => l10n.settingsSectionAccount,
      SettingsSection.security => l10n.settingsSectionSecurity,
      SettingsSection.notifications => l10n.settingsSectionNotifications,
      SettingsSection.about => l10n.settingsSectionAbout,
    };
  }

  Widget _groupHeader(String text) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        text,
        style: Theme.of(context).textTheme.labelLarge
            ?.copyWith(color: cs.primary),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: widget.client,
      builder: (context, _) {
        final List<Widget> children = switch (widget.section) {
          null => _buildCategoryList(l10n),
          SettingsSection.account => _buildAccountSection(l10n),
          SettingsSection.security => _buildSecuritySection(l10n),
          SettingsSection.notifications => _buildNotificationSection(l10n),
          SettingsSection.about => _buildAboutSection(l10n),
        };
        return Scaffold(
          appBar: AppBar(title: Text(_sectionTitle(l10n, widget.section))),
          body: ListView(children: [...children, const SizedBox(height: 24)]),
        );
      },
    );
  }

  List<Widget> _buildCategoryList(AppLocalizations l10n) {
    final client = widget.client;
    final prefs = client.prefs;
    final unlockLabel = switch (prefs.unlockMethod) {
      UnlockMethod.password => l10n.settingsMethodPassword,
      UnlockMethod.pin => l10n.settingsMethodPin,
      UnlockMethod.biometric => l10n.settingsMethodBiometric,
    };
    return [
      ListTile(
        leading: const Icon(Icons.account_circle_outlined),
        title: Text(l10n.settingsSectionAccount),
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
        title: Text(l10n.settingsSectionSecurity),
        subtitle: Text(l10n.settingsSecuritySummary(unlockLabel)),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openSection(SettingsSection.security),
      ),
      ListTile(
        leading: const Icon(Icons.notifications_outlined),
        title: Text(l10n.settingsSectionNotifications),
        subtitle: Text(
          prefs.notificationsEnabled
              ? l10n.settingsNotifEnabledSummary
              : l10n.settingsNotifDisabledSummary,
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openSection(SettingsSection.notifications),
      ),
      ListTile(
        leading: const Icon(Icons.language),
        title: Text(l10n.settingsLanguage),
        subtitle: Text(AppLocaleController.instance.language.nativeName),
        trailing: const Icon(Icons.chevron_right),
        onTap: _pickLanguage,
      ),
      ListTile(
        leading: const Icon(Icons.info_outline),
        title: Text(l10n.settingsSectionAbout),
        subtitle: const Text('$kAppName v$kAppVersion'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openSection(SettingsSection.about),
      ),
    ];
  }

  List<Widget> _buildAccountSection(AppLocalizations l10n) {
    final cs = Theme.of(context).colorScheme;
    final client = widget.client;
    final connected = client.connected;
    return [
      _groupHeader(l10n.settingsAccountInfoHeader),
      ListTile(
        leading: const Icon(Icons.person_outline),
        title: Text(l10n.settingsUsername),
        trailing: Text(client.username),
      ),
      ListTile(
        leading: const Icon(Icons.dns_outlined),
        title: Text(l10n.settingsCurrentServer),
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
        title: Text(l10n.settingsConnectionStatus),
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
        title: Text(l10n.settingsServerPolicy),
        subtitle: Text(
          !client.serverConfigLoaded
              ? (connected
                    ? l10n.settingsServerPolicySyncing
                    : l10n.settingsServerPolicyOffline)
              : l10n.settingsServerPolicyDetail(
                  client.canShowServerUsers
                      ? l10n.commonEnabled
                      : l10n.commonDisabled,
                  client.canShowOnlineStatus
                      ? l10n.commonEnabled
                      : l10n.commonDisabled,
                  client.isServerForcePreventScreenshot
                      ? l10n.commonEnforced
                      : l10n.commonNotEnforced,
                  client.isServerForcePreventScreenRecording
                      ? l10n.commonEnforced
                      : l10n.commonNotEnforced,
                ),
        ),
      ),
      ListTile(
        leading: const Icon(Icons.key_outlined),
        title: Text(l10n.settingsKeyIsolationTitle),
        subtitle: Text(l10n.settingsKeyIsolationSub),
      ),
      const Divider(),
      ListTile(
        enabled: !_busy,
        leading: Icon(Icons.logout, color: cs.tertiary),
        title: Text(l10n.settingsLogout, style: TextStyle(color: cs.tertiary)),
        subtitle: Text(l10n.settingsLogoutSub),
        onTap: _logoutOnly,
      ),
    ];
  }

  List<Widget> _buildSecuritySection(AppLocalizations l10n) {
    final cs = Theme.of(context).colorScheme;
    final prefs = widget.client.prefs;
    final warmSkip = prefs.skipUnlockOnWarmStart;
    return [
      _groupHeader(l10n.settingsAppLockHeader),
      SwitchListTile(
        secondary: const Icon(Icons.lock_clock_outlined),
        title: Text(l10n.welcomeWarmStartTitle),
        subtitle: Text(
          warmSkip ? l10n.settingsWarmStartSubOn : l10n.settingsWarmStartSubOff,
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
        title: Text(l10n.settingsAutoLockTitle),
        subtitle: Text(
          warmSkip ? l10n.settingsAutoLockSubOn : l10n.settingsAutoLockSubOff,
        ),
        trailing: Text(
          warmSkip
              ? _autoLockLabel(l10n, prefs.autoLockSeconds)
              : l10n.settingsAutoLockImmediate,
        ),
        onTap: (warmSkip && !_busy) ? _pickAutoLockTimeout : null,
      ),
      ListTile(
        leading: const Icon(Icons.lock_outline),
        title: Text(l10n.settingsLockNowTitle),
        subtitle: Text(l10n.settingsLockNowSub),
        onTap: _busy ? null : () => widget.client.lock(),
      ),
      ListTile(
        leading: const Icon(Icons.privacy_tip_outlined),
        title: Text(l10n.settingsBrowserPrivacyTitle),
        subtitle: Text(l10n.settingsBrowserPrivacySub),
      ),
      _groupHeader(l10n.settingsUnlockMethodHeader),
      ListTile(
        leading: const Icon(Icons.vpn_key_outlined),
        title: Text(l10n.settingsPasswordDefaultTitle),
        trailing: Icon(
          prefs.unlockMethod == UnlockMethod.password
              ? Icons.radio_button_checked
              : Icons.radio_button_unchecked,
        ),
        onTap: _busy ? null : () => _selectUnlockMethod(UnlockMethod.password),
      ),
      ListTile(
        leading: const Icon(Icons.pin_outlined),
        title: Text(l10n.welcomeMethodPinTitle),
        subtitle: Text(
          _hasPin ? l10n.settingsPinEnabledSub : l10n.settingsPinNotSetSub,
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
              ? l10n.settingsBioWebSub
              : _hasBio
              ? l10n.settingsBioEnabledSub
              : l10n.settingsBioAvailableSub,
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
        title: Text(l10n.settingsChangeMasterTitle),
        subtitle: Text(l10n.settingsChangeMasterSub),
        onTap: _busy ? null : _changeMasterPassword,
      ),
      _groupHeader(l10n.settingsLocalDataHeader),
      ListTile(
        enabled: !_busy,
        leading: Icon(Icons.delete_forever, color: cs.error),
        title: Text(l10n.settingsWipeTitle, style: TextStyle(color: cs.error)),
        subtitle: Text(l10n.settingsWipeSub),
        onTap: _wipeLocalData,
      ),
    ];
  }

  List<Widget> _buildNotificationSection(AppLocalizations l10n) {
    final prefs = widget.client.prefs;
    return [
      _groupHeader(l10n.welcomeNotifHeader),
      SwitchListTile(
        secondary: const Icon(Icons.notifications_outlined),
        title: Text(l10n.welcomeNotifTitle),
        subtitle: Text(l10n.settingsNotifWebSub),
        value: prefs.notificationsEnabled,
        onChanged: _busy
            ? null
            : (v) async {
                if (v) await browser.requestNotifications();
                await widget.client.updatePrefs(
                  prefs.copyWith(notificationsEnabled: v),
                );
              },
      ),
    ];
  }

  List<Widget> _buildAboutSection(AppLocalizations l10n) {
    return [
      _groupHeader(l10n.settingsAppInfoHeader),
      ListTile(
        leading: const Icon(Icons.apps_outlined),
        title: Text(l10n.settingsAppName),
        trailing: const Text(kAppName),
      ),
      ListTile(
        leading: const Icon(Icons.tag),
        title: Text(l10n.settingsAppVersion),
        trailing: const Text('v$kAppVersion'),
      ),
      ListTile(
        leading: const Icon(Icons.copyright_outlined),
        title: Text(l10n.settingsCopyright),
        trailing: const Text('Wu Zhuodi'),
      ),
      _groupHeader(l10n.welcomeUpdateHeader),
      SwitchListTile(
        secondary: const Icon(Icons.autorenew_outlined),
        title: Text(l10n.welcomeAutoUpdateTitle),
        subtitle: Text(l10n.settingsAutoUpdateSub),
        value: _autoCheckUpdate,
        onChanged: _toggleAutoCheckUpdate,
      ),
      ListTile(
        enabled: !_checkingUpdate,
        leading: const Icon(Icons.system_update_outlined),
        title: Text(l10n.settingsCheckUpdateTitle),
        subtitle: Text(_renderUpdateStatusSubtitle(l10n)),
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
