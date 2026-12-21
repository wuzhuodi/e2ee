import 'package:flutter/material.dart';

import '../chat_client.dart';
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
    final res = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(title),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          obscureText: true,
          decoration: const InputDecoration(
            labelText: '本地主密码',
            border: OutlineInputBorder(),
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
      await widget.client
          .updatePrefs(widget.client.prefs.copyWith(unlockMethod: UnlockMethod.pin));
      _snack('已切换为 PIN 码解锁（连续输错 5 次自动回退主密码）');
      return;
    }

    if (method == UnlockMethod.biometric) {
      if (!_bioAvailable) {
        _snack('当前设备不支持或未录入生物特征');
        return;
      }
      if (!_hasBio) {
        final ok = await _enableBiometric();
        if (!ok) return;
      }
      await widget.client.updatePrefs(
        widget.client.prefs.copyWith(unlockMethod: UnlockMethod.biometric),
      );
      _snack('已切换为生物验证解锁');
    }
  }

  Future<bool> _configurePin() async {
    final pwdCtrl = TextEditingController();
    final pinCtrl = TextEditingController();
    final confirmPinCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(_hasPin ? '修改 PIN 码' : '启用 PIN 码快捷解锁'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '需先验证本地主密码。PIN 码连续输错 5 次将自动失效并回退到完整本地主密码。',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: pwdCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '本地主密码',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: pinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 8,
                decoration: const InputDecoration(
                  labelText: '新 PIN 码（4~8 位数字）',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: confirmPinCtrl,
                obscureText: true,
                keyboardType: TextInputType.number,
                maxLength: 8,
                decoration: const InputDecoration(
                  labelText: '确认 PIN 码',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('保存'),
          ),
        ],
      ),
    );
    final pwd = pwdCtrl.text;
    final pin = pinCtrl.text.trim();
    final confirmPin = confirmPinCtrl.text.trim();
    pwdCtrl.dispose();
    pinCtrl.dispose();
    confirmPinCtrl.dispose();

    if (ok != true) return false;
    if (pin != confirmPin) {
      _snack('两次输入的 PIN 码不一致');
      return false;
    }

    setState(() => _busy = true);
    try {
      await VaultManager.instance.enablePinUnlock(_user, pwd, pin);
      await _loadCapabilities();
      _snack('PIN 码已设置');
      return true;
    } catch (e) {
      _snack('设置 PIN 码失败: $e');
      return false;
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
      _snack('启用生物验证失败: $e');
      return false;
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _changeMasterPassword() async {
    final oldCtrl = TextEditingController();
    final newCtrl = TextEditingController();
    final confirmCtrl = TextEditingController();
    final ok = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('修改本地主密码'),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text(
                '修改主密码仅重新加密本地主密钥信封，无需重写聊天记录与 Signal 会话。',
                style: TextStyle(fontSize: 12),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: oldCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '当前本地主密码',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: newCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '新本地主密码（至少 8 位）',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: confirmCtrl,
                obscureText: true,
                decoration: const InputDecoration(
                  labelText: '确认新本地主密码',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('修改'),
          ),
        ],
      ),
    );
    final oldPwd = oldCtrl.text;
    final newPwd = newCtrl.text;
    final confirmPwd = confirmCtrl.text;
    oldCtrl.dispose();
    newCtrl.dispose();
    confirmCtrl.dispose();

    if (ok != true) return;
    if (newPwd != confirmPwd) {
      _snack('两次输入的新密码不一致');
      return;
    }

    setState(() => _busy = true);
    try {
      await VaultManager.instance.changePassword(_user, oldPwd, newPwd);
      _snack('本地主密码已修改');
    } catch (e) {
      _snack('修改失败: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _pickAutoLockTimeout() async {
    const options = <(int, String)>[
      (0, '切后台立即锁定'),
      (60, '1 分钟'),
      (300, '5 分钟（默认）'),
      (900, '15 分钟'),
      (-1, '从不自动锁定'),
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
                    Text(o.$2),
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
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.delete_forever, color: Colors.red),
            SizedBox(width: 8),
            Text('清除本地聊天记录与密钥'),
          ],
        ),
        content: const Text(
          '此操作将永久物理删除本机上的：\n'
          '• 全部聊天历史数据库\n'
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
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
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
      if (mounted) {
        setState(() => _busy = false);
        _snack('主密码验证失败，已取消清除: $e');
      }
      return;
    }

    final client = widget.client;
    await client.wipeLocalData();
    if (!mounted) return;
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
    return ListenableBuilder(
      listenable: widget.client,
      builder: (context, _) {
        final prefs = widget.client.prefs;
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
                        color: Theme.of(context).colorScheme.primary,
                      ),
                ),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.notifications_outlined),
                title: const Text('新消息本地通知'),
                subtitle: const Text('在后台或非当前会话收到消息时弹出系统通知'),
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
                        color: Theme.of(context).colorScheme.primary,
                      ),
                ),
              ),
              SwitchListTile(
                secondary: const Icon(Icons.lock_clock_outlined),
                title: const Text('每次打开软件时要求验证'),
                subtitle: const Text('冷启动始终验证本地密钥（密钥绝不明文落盘）'),
                value: prefs.requireUnlockOnLaunch,
                onChanged: _busy
                    ? null
                    : (v) => widget.client.updatePrefs(
                          prefs.copyWith(requireUnlockOnLaunch: v),
                        ),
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
                  _hasPin ? '已启用（连续输错 5 次自动回退主密码）' : '未设置，点击启用',
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_hasPin)
                      TextButton(
                        onPressed: _busy ? null : _configurePin,
                        child: const Text('修改'),
                      ),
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
                enabled: _bioAvailable && !_busy,
                leading: const Icon(Icons.fingerprint),
                title: const Text('生物验证（指纹 / 面容 / Windows Hello）'),
                subtitle: Text(
                  !_bioAvailable
                      ? '当前设备不支持或未录入生物特征'
                      : _hasBio
                          ? '已启用（生物特征变更将自动回退主密码）'
                          : '可用，点击验证主密码后启用',
                ),
                trailing: Icon(
                  prefs.unlockMethod == UnlockMethod.biometric
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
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
                leading: const Icon(Icons.timer_outlined),
                title: const Text('自动锁定超时时间'),
                trailing: Text(_autoLockLabel(prefs.autoLockSeconds)),
                onTap: _busy ? null : _pickAutoLockTimeout,
              ),
              ListTile(
                leading: const Icon(Icons.lock_outline),
                title: const Text('立即锁定'),
                subtitle: const Text('立刻清除内存密钥并关闭本地数据库'),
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
                  '端到端加密聊天 · 本地信封加密加固版\n'
                  'Signal 协议 (X3DH + Double Ratchet + Kyber)\n'
                  'Argon2id + AES-256-GCM-SIV 本地保险库',
                ),
              ),
              const Divider(),
              ListTile(
                enabled: !_busy,
                leading: const Icon(Icons.logout, color: Colors.orange),
                title: const Text('登出', style: TextStyle(color: Colors.orange)),
                subtitle: const Text('仅退出登录并锁定内存密钥，保留本地加密记录'),
                onTap: _logoutOnly,
              ),
              ListTile(
                enabled: !_busy,
                leading: const Icon(Icons.delete_forever, color: Colors.red),
                title: const Text(
                  '清除本地聊天记录与密钥',
                  style: TextStyle(color: Colors.red),
                ),
                subtitle: const Text('危险操作：物理删除本地数据库、快捷解锁槽与 Signal 私钥'),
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
