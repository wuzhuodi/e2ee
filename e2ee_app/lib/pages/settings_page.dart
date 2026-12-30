import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app_info.dart';
import '../chat_client.dart';
import '../error_utils.dart';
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
  bool _serverForcedScreenshot = false;
  bool _serverForcedScreenRecording = false;
  bool _autoCheckUpdate = false;
  bool _checkingUpdate = false;
  String _updateStatusSubtitle = '仅检查 GitHub 最新正式版（Latest），排除草稿版本';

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
            _serverForcedScreenshot = p.serverForcedScreenshot;
            _serverForcedScreenRecording = p.serverForcedScreenRecording;
          });
        }
      });
    }
  }

  Future<void> _togglePreventScreenshot(bool enabled) async {
    if (!enabled &&
        (_serverForcedScreenshot ||
            widget.client.isServerForcePreventScreenshot)) {
      _snack('当前服务器管理员已强制开启禁止截屏，无法手动关闭');
      return;
    }
    final ok = await ScreenSecurity.update(preventScreenshot: enabled);
    if (!mounted) return;
    if (!ok && !enabled && ScreenSecurity.isServerForcedScreenshot) {
      setState(() => _serverForcedScreenshot = true);
      _snack('当前服务器管理员已强制开启禁止截屏，无法手动关闭');
      return;
    }
    setState(() => _preventScreenshot = enabled);
    if (!ok) {
      _snack('当前系统未能应用屏幕保护策略，请检查系统权限或版本');
    } else {
      _snack(enabled ? '已开启禁止截屏保护' : '已关闭禁止截屏保护');
    }
  }

  Future<void> _togglePreventScreenRecording(bool enabled) async {
    if (!enabled &&
        (_serverForcedScreenRecording ||
            widget.client.isServerForcePreventScreenRecording)) {
      _snack('当前服务器管理员已强制开启禁止录屏，无法手动关闭');
      return;
    }
    final ok = await ScreenSecurity.update(preventScreenRecording: enabled);
    if (!mounted) return;
    if (!ok && !enabled && ScreenSecurity.isServerForcedScreenRecording) {
      setState(() => _serverForcedScreenRecording = true);
      _snack('当前服务器管理员已强制开启禁止录屏，无法手动关闭');
      return;
    }
    setState(() => _preventScreenRecording = enabled);
    if (!ok) {
      _snack('当前系统未能应用录屏保护策略，请检查系统权限或版本');
    } else {
      _snack(enabled ? '已开启禁止录屏保护' : '已关闭禁止录屏保护');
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

  Future<String?> _promptMasterPassword({String title = '验证本地主密码'}) async {
    final ctrl = TextEditingController();
    var obscure = true;
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: Text(title),
          content: TextField(
            controller: ctrl,
            autofocus: true,
            obscureText: obscure,
            decoration: InputDecoration(
              labelText: '本地主密码',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: obscure ? '显示密码' : '隐藏密码',
                icon: Icon(obscure ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setDialogState(() => obscure = !obscure),
              ),
            ),
            onSubmitted: (_) => Navigator.pop(ctx, ctrl.text),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('取消'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, ctrl.text),
              child: const Text('确认'),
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
    final prefs = widget.client.prefs;
    if (method == UnlockMethod.password) {
      await widget.client.updatePrefs(prefs.copyWith(unlockMethod: method));
      _snack('已切换为本地主密码解锁');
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
      _snack('已切换为 PIN 码解锁（连续输错 5 次自动回退主密码）');
      return;
    }

    if (method == UnlockMethod.biometric) {
      if (!_bioAvailable) {
        _snack('当前设备不支持硬件绑定生物密钥，请使用本地主密码或 PIN 码');
        return;
      }
      if (!_hasBio) {
        final ok = await _enableBiometric();
        if (!ok) return;
      }
      await widget.client.updatePrefs(
        widget.client.prefs.copyWith(unlockMethod: UnlockMethod.biometric),
      );
      _snack('已切换为硬件绑定生物验证解锁');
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
          Future<void> submit() async {
            if (submitting) return;
            final pwd = pwdCtrl.text;
            final pin = pinCtrl.text.trim();
            final confirmPin = confirmPinCtrl.text.trim();
            if (pwd.isEmpty) {
              setDialogState(() => inlineError = '请输入当前本地主密码');
              return;
            }
            if (!RegExp(r'^\d{6,8}$').hasMatch(pin)) {
              setDialogState(
                () => inlineError =
                    'PIN 码需为 ${VaultManager.minPinLength}~${VaultManager.maxPinLength} 位纯数字',
              );
              return;
            }
            if (pin != confirmPin) {
              setDialogState(() => inlineError = '两次输入的 PIN 码不一致');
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
                  inlineError =
                      friendlyErrorMessage(e, fallback: '设置 PIN 码失败，请重试');
                });
              }
            }
          }

          return AlertDialog(
            title: Text(_hasPin ? '修改 PIN 码' : '启用 PIN 码快捷解锁'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '需先验证本地主密码。PIN 码要求 6~8 位数字，连续输错 5 次将自动失效并回退主密码。',
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: pwdCtrl,
                    obscureText: obscurePwd,
                    enabled: !submitting,
                    decoration: InputDecoration(
                      labelText: '本地主密码',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: obscurePwd ? '显示密码' : '隐藏密码',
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
                    decoration: const InputDecoration(
                      labelText: '新 PIN 码（6~8 位数字）',
                      border: OutlineInputBorder(),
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
                    decoration: const InputDecoration(
                      labelText: '确认 PIN 码',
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
                onPressed: submitting ? null : () => Navigator.pop(ctx, false),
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
                    : const Text('保存'),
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
      _snack('PIN 码已设置');
      return true;
    }
    return false;
  }

  Future<void> _disablePin() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('停用并删除 PIN 码'),
        content: const Text('确定停用并永久删除已配置的 PIN 快捷解锁槽位吗？之后将改用主密码或生物验证解锁。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认删除'),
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
      _snack('已停用并删除 PIN 码解锁');
    } catch (e) {
      debugPrint('删除 PIN 码失败: $e');
      _snack(friendlyErrorMessage(e, fallback: '删除 PIN 码失败，请重试'));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _enableBiometric() async {
    final pwd = await _promptMasterPassword(title: '验证主密码以启用生物验证');
    if (pwd == null || pwd.isEmpty) return false;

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
      _snack(friendlyErrorMessage(e, fallback: '启用生物验证失败，请重试'));
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _disableBiometric() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('停用并删除生物验证'),
        content: const Text('确定停用生物验证并清除硬件密钥槽位吗？之后将改用本地主密码或 PIN 码解锁。'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认删除'),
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
      _snack('已停用并删除硬件生物解锁');
    } catch (e) {
      debugPrint('删除生物验证失败: $e');
      _snack(friendlyErrorMessage(e, fallback: '停用生物验证失败，请重试'));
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
          Future<void> submit() async {
            if (submitting) return;
            final oldPwd = oldCtrl.text;
            final newPwd = newCtrl.text;
            final confirmPwd = confirmCtrl.text;
            if (oldPwd.isEmpty) {
              setDialogState(() => inlineError = '请输入当前本地主密码');
              return;
            }
            if (newPwd.length < VaultManager.minMasterPasswordLength) {
              setDialogState(
                () => inlineError =
                    '新密码长度至少 ${VaultManager.minMasterPasswordLength} 位',
              );
              return;
            }
            if (newPwd != confirmPwd) {
              setDialogState(() => inlineError = '两次输入的新密码不一致');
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
                  inlineError =
                      friendlyErrorMessage(e, fallback: '修改主密码失败，请检查当前密码');
                });
              }
            }
          }

          return AlertDialog(
            title: const Text('修改本地主密码'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    '修改主密码仅重新加密本地主密钥信封，无需重写聊天记录与 Signal 会话。',
                    style: TextStyle(fontSize: 12),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: oldCtrl,
                    obscureText: obscure,
                    enabled: !submitting,
                    decoration: InputDecoration(
                      labelText: '当前本地主密码',
                      border: const OutlineInputBorder(),
                      suffixIcon: IconButton(
                        tooltip: obscure ? '显示密码' : '隐藏密码',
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
                    decoration: const InputDecoration(
                      labelText: '新本地主密码（至少 8 位）',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: confirmCtrl,
                    obscureText: obscure,
                    enabled: !submitting,
                    decoration: const InputDecoration(
                      labelText: '确认新本地主密码',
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
                onPressed: submitting ? null : () => Navigator.pop(ctx, false),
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
                    : const Text('修改'),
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
      _snack('本地主密码已修改');
    }
  }

  Future<void> _pickAutoLockTimeout() async {
    const options = <(int, String)>[
      (0, '切后台立即锁定'),
      (60, '1 分钟'),
      (300, '5 分钟（默认）'),
      (900, '15 分钟'),
      (-1, '从不自动锁定（纯热启动免验）'),
    ];
    final current = widget.client.prefs.autoLockSeconds;
    final picked = await showDialog<int>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('自动锁定超时时间'),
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
    return switch (secs) {
      0 => '切后台立即锁定',
      60 => '1 分钟',
      300 => '5 分钟',
      900 => '15 分钟',
      -1 => '从不自动锁定',
      _ => '$secs 秒',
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
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.delete_forever, color: cs.error),
            const SizedBox(width: 8),
            const Expanded(child: Text('清除本地聊天记录与密钥')),
          ],
        ),
        content: const Text(
          '此操作将永久物理删除本机上的：\n'
          '• 全部聊天历史数据库（不保留先前群聊与私人聊天名称）\n'
          '• 自动退出已加入的所有群聊并清空服务端未送达消息\n'
          '• 本地保险库主密钥与快捷解锁槽\n'
          '• 全部 Signal 身份钥与会话密钥\n\n'
          '操作不可恢复，删除后对方需重新核对你的 60 位安全码。确定继续吗？',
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
            child: const Text('确认彻底清除'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    final pwd = await _promptMasterPassword(title: '请输入本地主密码以确认清除');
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
        _snack(friendlyErrorMessage(e, fallback: '主密码验证失败，已取消清除'));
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
        builder: (ctx) => AlertDialog(
          title: Row(
            children: [
              Icon(Icons.notifications_off_outlined, color: cs.error),
              const SizedBox(width: 8),
              const Expanded(child: Text('确认关闭窗口时直接退出？')),
            ],
          ),
          content: const Text(
            '开启后，点击窗口关闭按钮将完全退出应用并断开与服务器的连接，'
            '退出期间将无法收到任何新消息通知。\n\n'
            '如需在后台继续接收通知，请选择「最小化到系统托盘」。',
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
              child: const Text('确认，我知道无法收到通知'),
            ),
          ],
        ),
      );
      if (confirmed != true || !mounted) return;
    }
    await WindowCloseBehavior.setCloseToTray(closeToTray);
    if (!mounted) return;
    setState(() => _closeToTray = closeToTray);
    _snack(closeToTray ? '关闭窗口时将最小化到系统托盘' : '关闭窗口时将直接退出应用');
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
    _snack(enabled ? '已开启每次启动自动检查更新' : '已关闭启动自动检查更新');
  }

  Future<void> _manualCheckUpdate() async {
    if (_checkingUpdate) return;
    setState(() {
      _checkingUpdate = true;
      _updateStatusSubtitle = '正在连接 GitHub 检查最新正式版…';
    });
    try {
      final result = await UpdateChecker.checkLatestRelease();
      if (!mounted) return;
      if (result.hasUpdate && result.latestRelease != null) {
        final latest = result.latestRelease!;
        setState(() {
          _checkingUpdate = false;
          _updateStatusSubtitle = '发现新版本 v${latest.normalizedVersion}，点击查看详情';
        });
        await UpdateChecker.showUpdateDialog(context, latest);
      } else {
        setState(() {
          _checkingUpdate = false;
          _updateStatusSubtitle = '当前已是最新版本（v$kAppVersion）';
        });
        _snack('当前已是最新版本（v$kAppVersion）');
      }
    } catch (e) {
      if (!mounted) return;
      final msg = friendlyErrorMessage(e, fallback: '检查更新失败，请稍后重试');
      setState(() {
        _checkingUpdate = false;
        _updateStatusSubtitle = msg;
      });
      _snack(msg);
    }
  }

  String _sectionTitle(SettingsSection? section) {
    return switch (section) {
      null => '设置',
      SettingsSection.account => '用户名与服务器',
      SettingsSection.security => '安全',
      SettingsSection.notifications => '通知',
      SettingsSection.about => '关于',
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
      listenable: widget.client,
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
    final client = widget.client;
    final prefs = client.prefs;
    final unlockLabel = switch (prefs.unlockMethod) {
      UnlockMethod.password => '本地主密码',
      UnlockMethod.pin => 'PIN 码',
      UnlockMethod.biometric => '生物验证',
    };
    return [
      ListTile(
        leading: const Icon(Icons.account_circle_outlined),
        title: const Text('用户名与服务器'),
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
        title: const Text('安全'),
        subtitle: Text('解锁方式：$unlockLabel · 应用锁 · 本地数据'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openSection(SettingsSection.security),
      ),
      ListTile(
        leading: const Icon(Icons.notifications_outlined),
        title: const Text('通知'),
        subtitle: Text(
          [
            prefs.notificationsEnabled ? '新消息通知已开启' : '新消息通知已关闭',
            if (WindowCloseBehavior.isSupported)
              _closeToTray ? '关闭窗口最小化到托盘' : '关闭窗口直接退出',
          ].join(' · '),
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openSection(SettingsSection.notifications),
      ),
      ListTile(
        leading: const Icon(Icons.info_outline),
        title: const Text('关于'),
        subtitle: const Text('$kAppName v$kAppVersion'),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _openSection(SettingsSection.about),
      ),
    ];
  }

  List<Widget> _buildAccountSection() {
    final cs = Theme.of(context).colorScheme;
    final client = widget.client;
    final connected = client.connected;
    return [
      _groupHeader('账号信息'),
      ListTile(
        leading: const Icon(Icons.person_outline),
        title: const Text('用户名'),
        trailing: Text(client.username),
      ),
      ListTile(
        leading: const Icon(Icons.dns_outlined),
        title: const Text('当前服务器'),
        subtitle: SelectableText(client.base),
        trailing: IconButton(
          tooltip: '复制服务器地址',
          icon: const Icon(Icons.copy, size: 20),
          onPressed: () async {
            await Clipboard.setData(ClipboardData(text: client.base));
            _snack('已复制服务器地址');
          },
        ),
      ),
      ListTile(
        leading: Icon(
          connected ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
        ),
        title: const Text('连接状态'),
        trailing: Text(
          connected
              ? '在线'
              : client.reconnecting
                  ? '重连中'
                  : '离线',
          style: TextStyle(color: connected ? cs.primary : cs.tertiary),
        ),
        onTap: connected ? null : () => client.reconnectNow(),
      ),
      ListTile(
        leading: const Icon(Icons.admin_panel_settings_outlined),
        title: const Text('服务器功能策略'),
        subtitle: Text(
          !client.serverConfigLoaded
              ? (connected ? '正在同步服务器功能开关…' : '连接服务器后自动同步')
              : '成员列表：${client.canShowServerUsers ? "已开启" : "已关闭"} · '
                  '在线状态：${client.canShowOnlineStatus ? "已开启" : "已关闭"} · '
                  '强制防截屏：${client.isServerForcePreventScreenshot ? "已强制" : "未强制"} · '
                  '强制防录屏：${client.isServerForcePreventScreenRecording ? "已强制" : "未强制"}（由服务器管理员设置）',
        ),
      ),
      const ListTile(
        leading: Icon(Icons.key_outlined),
        title: Text('本地密钥隔离'),
        subtitle: Text('本机保险库、Signal 身份钥与聊天记录按「服务器 + 用户名」独立存储，不同服务器的同名账号使用不同密钥'),
      ),
      const Divider(),
      ListTile(
        enabled: !_busy,
        leading: Icon(Icons.logout, color: cs.tertiary),
        title: Text('登出', style: TextStyle(color: cs.tertiary)),
        subtitle: const Text('仅退出登录并锁定内存密钥，保留本地加密记录'),
        onTap: _logoutOnly,
      ),
    ];
  }

  List<Widget> _buildSecuritySection() {
    final cs = Theme.of(context).colorScheme;
    final prefs = widget.client.prefs;
    final warmSkip = prefs.skipUnlockOnWarmStart;
    return [
      _groupHeader('应用锁'),
      SwitchListTile(
        secondary: const Icon(Icons.lock_clock_outlined),
        title: const Text('热启动免验证'),
        subtitle: Text(
          warmSkip
              ? '从后台切回前台无需重新验证（冷启动仍需验证，因密钥绝不明文落盘）'
              : '从后台切回前台与冷启动均需重新验证',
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
        title: const Text('自动锁定超时时间'),
        subtitle: Text(
          warmSkip ? '长时间停留在后台时的兜底自动锁定时间' : '热启动已强制锁定，无需超时设置',
        ),
        trailing: Text(
          warmSkip ? _autoLockLabel(prefs.autoLockSeconds) : '立即锁定',
        ),
        onTap: (warmSkip && !_busy) ? _pickAutoLockTimeout : null,
      ),
      ListTile(
        leading: const Icon(Icons.lock_outline),
        title: const Text('立即锁定'),
        subtitle: const Text('立刻清除内存密钥与敏感缓存并关闭本地数据库'),
        onTap: _busy ? null : () => widget.client.lock(),
      ),
      if (ScreenSecurity.isSupported) ...[
        _groupHeader('屏幕隐私保护'),
        ListenableBuilder(
          listenable: Listenable.merge([
            ScreenSecurity.serverForcedScreenshotNotifier,
            ScreenSecurity.serverForcedScreenRecordingNotifier,
          ]),
          builder: (ctx, _) {
            final forcedSs = ScreenSecurity.serverForcedScreenshotNotifier.value ||
                _serverForcedScreenshot ||
                widget.client.isServerForcePreventScreenshot;
            final forcedSr =
                ScreenSecurity.serverForcedScreenRecordingNotifier.value ||
                    _serverForcedScreenRecording ||
                    widget.client.isServerForcePreventScreenRecording;
            final bannerText = switch ((forcedSs, forcedSr)) {
              (true, true) =>
                '当前服务器管理员已强制开启禁止截屏与禁止录屏，无法手动关闭；如需恢复自主设置，请登出并更换其他服务器。',
              (true, false) =>
                '当前服务器管理员已强制开启禁止截屏，无法手动关闭（禁止录屏仍可自主调节）；如需解除强制锁定，请登出并更换其他服务器。',
              (false, true) =>
                '当前服务器管理员已强制开启禁止录屏，无法手动关闭（禁止截屏仍可自主调节）；如需解除强制锁定，请登出并更换其他服务器。',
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
                  title: const Text('禁止截屏'),
                  subtitle: Text(
                    forcedSs
                        ? '已由当前服务器管理员强制锁定开启（更换服务器前不可关闭）'
                        : ScreenSecurity.isSystemCoupled
                            ? '阻止系统截屏与任务切换器缩略图；系统层与防录屏联动，两项均关闭时才允许捕获'
                            : '启用硬件级防截屏保护（截屏将显示为空白/黑屏）',
                  ),
                  value: forcedSs ? true : _preventScreenshot,
                  onChanged:
                      (_busy || forcedSs) ? null : _togglePreventScreenshot,
                ),
                SwitchListTile(
                  secondary: const Icon(Icons.videocam_off_outlined),
                  title: const Text('禁止录屏'),
                  subtitle: Text(
                    forcedSr
                        ? '已由当前服务器管理员强制锁定开启（更换服务器前不可关闭）'
                        : ScreenSecurity.isSystemCoupled
                            ? '阻止系统录屏与屏幕捕获（在支持的系统上同时启用实时录屏遮罩）'
                            : '检测到系统录屏或 AirPlay 投屏时自动全屏遮蔽聊天内容',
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
      _groupHeader('解锁方式'),
      ListTile(
        leading: const Icon(Icons.vpn_key_outlined),
        title: const Text('本地主密码（默认，最高安全）'),
        trailing: Icon(
          prefs.unlockMethod == UnlockMethod.password
              ? Icons.radio_button_checked
              : Icons.radio_button_unchecked,
        ),
        onTap: _busy ? null : () => _selectUnlockMethod(UnlockMethod.password),
      ),
      ListTile(
        leading: const Icon(Icons.pin_outlined),
        title: const Text('PIN 码快捷解锁'),
        subtitle: Text(
          _hasPin ? '已启用（6~8 位数字，连错 5 次自动回退主密码）' : '未设置，点击启用',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_hasPin) ...[
              TextButton(
                onPressed: _busy ? null : _configurePin,
                child: const Text('修改'),
              ),
              TextButton(
                style: TextButton.styleFrom(foregroundColor: cs.error),
                onPressed: _busy ? null : _disablePin,
                child: const Text('停用并删除'),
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
        title: const Text('生物验证（硬件密钥绑定）'),
        subtitle: Text(
          !_bioAvailable
              ? '当前设备不支持硬件绑定生物密钥（仅支持 Android Keystore / iOS Keychain）'
              : _hasBio
                  ? '已启用（新增或删除指纹/面容时由系统自动失效）'
                  : '可用，点击验证主密码后绑定系统硬件密钥',
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (_hasBio)
              TextButton(
                style: TextButton.styleFrom(foregroundColor: cs.error),
                onPressed: _busy ? null : _disableBiometric,
                child: const Text('停用并删除'),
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
        title: const Text('修改本地解锁主密码'),
        subtitle: const Text('仅重包主密钥信封，无需重写聊天记录'),
        onTap: _busy ? null : _changeMasterPassword,
      ),
      _groupHeader('本地数据'),
      ListTile(
        enabled: !_busy,
        leading: Icon(Icons.delete_forever, color: cs.error),
        title: Text(
          '清除本地聊天记录与密钥',
          style: TextStyle(color: cs.error),
        ),
        subtitle: const Text('危险操作：删除本地数据库与密钥、退出所有群聊且不保留会话列表'),
        onTap: _wipeLocalData,
      ),
    ];
  }

  List<Widget> _buildNotificationSection() {
    final prefs = widget.client.prefs;
    return [
      _groupHeader('消息通知'),
      SwitchListTile(
        secondary: const Icon(Icons.notifications_outlined),
        title: const Text('新消息本地通知'),
        subtitle: const Text('在后台或非当前会话收到消息时弹出隐私系统通知（不显示发送者与内容）'),
        value: prefs.notificationsEnabled,
        onChanged: _busy
            ? null
            : (v) => widget.client.updatePrefs(
                  prefs.copyWith(notificationsEnabled: v),
                ),
      ),
      if (WindowCloseBehavior.isSupported) ...[
        _groupHeader('关闭窗口时'),
        ListTile(
          leading: const Icon(Icons.minimize),
          title: const Text('最小化到系统托盘'),
          subtitle: const Text('后台保持连接，可继续收到新消息通知（推荐）'),
          trailing: Icon(
            _closeToTray
                ? Icons.radio_button_checked
                : Icons.radio_button_unchecked,
          ),
          onTap: _busy ? null : () => _selectCloseBehavior(true),
        ),
        ListTile(
          leading: const Icon(Icons.power_settings_new),
          title: const Text('直接退出应用'),
          subtitle: const Text('完全退出并断开连接，退出后无法收到通知'),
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
    return [
      _groupHeader('应用信息'),
      const ListTile(
        leading: Icon(Icons.apps_outlined),
        title: Text('应用名称'),
        trailing: Text(kAppName),
      ),
      const ListTile(
        leading: Icon(Icons.tag),
        title: Text('版本号'),
        trailing: Text('v$kAppVersion'),
      ),
      const ListTile(
        leading: Icon(Icons.copyright_outlined),
        title: Text('版权所有'),
        trailing: Text('Wu Zhuodi'),
      ),
      _groupHeader('版本更新'),
      SwitchListTile(
        secondary: const Icon(Icons.autorenew_outlined),
        title: const Text('每次启动应用自动检查更新'),
        subtitle: const Text('每次打开应用时自动检查 GitHub 最新正式版，有新版本时弹窗提醒'),
        value: _autoCheckUpdate,
        onChanged: _toggleAutoCheckUpdate,
      ),
      ListTile(
        enabled: !_checkingUpdate,
        leading: const Icon(Icons.system_update_outlined),
        title: const Text('检查更新'),
        subtitle: Text(_updateStatusSubtitle),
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
