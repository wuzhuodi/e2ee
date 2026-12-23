import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../chat_client.dart';
import '../error_utils.dart';
import '../vault.dart';
import 'login_page.dart';

class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key, required this.client});

  final ChatClient client;

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  bool _busy = false;
  bool _bioAvailable = false;
  bool _hasPin = false;
  bool _hasBio = false;

  String get _user => widget.client.username;

  @override
  void initState() {
    super.initState();
    _loadCapabilities();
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
              await VaultManager.instance.enablePinUnlock(_user, pwd, pin);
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
      await VaultManager.instance.enableBiometricUnlock(_user, pwd);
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
              await VaultManager.instance.changePassword(_user, oldPwd, newPwd);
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
      final verifySession = await VaultManager.instance.unlock(_user, pwd);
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

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: widget.client,
      builder: (context, _) {
        final prefs = widget.client.prefs;
        final warmSkip = prefs.skipUnlockOnWarmStart;
        return Scaffold(
          appBar: AppBar(title: const Text('设置')),
          body: ListView(
            children: [
              ListTile(
                leading: const Icon(Icons.person),
                title: const Text('用户名'),
                trailing: Text(_user),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(
                  '通知与连接',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: cs.primary,
                      ),
                ),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.notifications_outlined),
                title: const Text('新消息本地通知'),
                subtitle: const Text('在后台或非当前会话收到消息时弹出隐私系统通知'),
                value: prefs.notificationsEnabled,
                onChanged: _busy
                    ? null
                    : (v) => widget.client.updatePrefs(
                          prefs.copyWith(notificationsEnabled: v),
                        ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                child: Text(
                  '应用锁 / 启动解锁',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        color: cs.primary,
                      ),
                ),
              ),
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
                leading: const Icon(Icons.vpn_key_outlined),
                title: const Text('本地主密码（默认，最高安全）'),
                trailing: Icon(
                  prefs.unlockMethod == UnlockMethod.password
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                ),
                onTap: _busy
                    ? null
                    : () => _selectUnlockMethod(UnlockMethod.password),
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
                onTap:
                    _busy ? null : () => _selectUnlockMethod(UnlockMethod.pin),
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
              ListTile(
                leading: const Icon(Icons.lock_outline),
                title: const Text('立即锁定'),
                subtitle: const Text('立刻清除内存密钥与敏感缓存并关闭本地数据库'),
                onTap: _busy
                    ? null
                    : () async {
                        Navigator.pop(context);
                        await widget.client.lock();
                      },
              ),
              const Divider(),
              const ListTile(
                leading: Icon(Icons.info_outline),
                title: Text('关于'),
                subtitle: Text(
                  '端到端加密聊天 v1.0.1\n'
                  '© Wu Zhuodi 版权所有',
                ),
              ),
              const Divider(),
              ListTile(
                enabled: !_busy,
                leading: Icon(Icons.logout, color: cs.tertiary),
                title: Text('登出', style: TextStyle(color: cs.tertiary)),
                subtitle: const Text('仅退出登录并锁定内存密钥，保留本地加密记录'),
                onTap: _logoutOnly,
              ),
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
              const SizedBox(height: 24),
            ],
          ),
        );
      },
    );
  }
}
