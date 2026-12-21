import 'package:flutter/material.dart';

import '../db.dart';
import '../stores.dart';
import '../vault.dart';

/// 本地保险库创建、旧密钥迁移与解锁页面（支持主密码 / PIN 码 / 生物验证）。
class UnlockPage extends StatefulWidget {
  const UnlockPage({
    super.key,
    required this.username,
    required this.onUnlocked,
    this.onSwitchAccount,
    this.title,
  });

  final String username;
  final Future<void> Function(BuildContext unlockContext, VaultSession session)
      onUnlocked;
  final Future<void> Function(BuildContext unlockContext)? onSwitchAccount;
  final String? title;

  @override
  State<UnlockPage> createState() => _UnlockPageState();
}

class _UnlockPageState extends State<UnlockPage> {
  final _passwordCtrl = TextEditingController();
  final _confirmCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();

  bool _initializing = true;
  bool _busy = false;
  bool _hasVault = false;
  bool _isLegacyMigration = false;
  bool _hasPin = false;
  bool _hasBiometric = false;
  bool _bioAvailable = false;
  UnlockMethod _activeMode = UnlockMethod.password;
  String? _error;
  bool _obscurePwd = true;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  @override
  void dispose() {
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadState() async {
    final vm = VaultManager.instance;
    final hasVault = await vm.hasVault(widget.username);
    final hasLegacy = !hasVault && await vm.hasLegacyPlainKey(widget.username);
    final hasPin = hasVault && await vm.hasPinUnlock(widget.username);
    final hasBio = hasVault && await vm.hasBiometricUnlock(widget.username);
    final bioAvail = hasBio && await vm.isBiometricAvailable();
    final prefs = await vm.loadPrefs(widget.username);

    UnlockMethod mode = UnlockMethod.password;
    if (hasVault) {
      if (prefs.unlockMethod == UnlockMethod.biometric && hasBio && bioAvail) {
        mode = UnlockMethod.biometric;
      } else if (prefs.unlockMethod == UnlockMethod.pin && hasPin) {
        mode = UnlockMethod.pin;
      } else {
        mode = UnlockMethod.password;
      }
    }

    if (!mounted) return;
    setState(() {
      _hasVault = hasVault;
      _isLegacyMigration = hasLegacy;
      _hasPin = hasPin;
      _hasBiometric = hasBio && bioAvail;
      _bioAvailable = bioAvail;
      _activeMode = mode;
      _initializing = false;
    });

    if (hasVault && mode == UnlockMethod.biometric) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _unlockBiometric();
      });
    }
  }

  Future<void> _setupVault() async {
    final pwd = _passwordCtrl.text;
    final confirm = _confirmCtrl.text;
    if (pwd.length < VaultManager.minMasterPasswordLength) {
      setState(() => _error = '本地主密码长度至少 ${VaultManager.minMasterPasswordLength} 位');
      return;
    }
    if (pwd != confirm) {
      setState(() => _error = '两次输入的密码不一致');
      return;
    }

    setState(() {
      _busy = true;
      _error = null;
    });

    VaultSession? session;
    try {
      final vm = VaultManager.instance;
      if (_isLegacyMigration) {
        final migrated = await vm.migrateLegacyKey(widget.username, pwd);
        session = migrated.session;
        try {
          await ChatDatabase.migrateLegacyDatabase(
            widget.username,
            legacyKeyHex: migrated.legacyDbKeyHex,
            newDbSubkey: session.dbSubkey,
            newDbSubkeyHex: session.dbSubkeyHex,
          );
        } catch (_) {
          await vm.rollbackUnfinishedMigration(widget.username);
          rethrow;
        }
        await vm.deleteLegacyPlainKeys(widget.username);
      } else {
        session = await vm.createVault(widget.username, pwd);
      }
      if (!mounted) {
        session.lock();
        return;
      }
      await widget.onUnlocked(context, session);
    } catch (e) {
      session?.lock();
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlockPassword() async {
    final pwd = _passwordCtrl.text;
    if (pwd.isEmpty) {
      setState(() => _error = '请输入本地主密码');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    VaultSession? session;
    try {
      session = await VaultManager.instance.unlock(widget.username, pwd);
      if (!mounted) {
        session.lock();
        return;
      }
      await widget.onUnlocked(context, session);
    } catch (e) {
      session?.lock();
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlockPin() async {
    final pin = _pinCtrl.text.trim();
    if (pin.length < 4) {
      setState(() => _error = '请输入 4~8 位数字 PIN 码');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    VaultSession? session;
    try {
      session = await VaultManager.instance.unlockWithPin(widget.username, pin);
      if (!mounted) {
        session.lock();
        return;
      }
      await widget.onUnlocked(context, session);
    } on VaultPinLockedException catch (e) {
      session?.lock();
      if (!mounted) return;
      setState(() {
        _hasPin = false;
        _activeMode = UnlockMethod.password;
        _pinCtrl.clear();
        _error = e.message;
      });
    } catch (e) {
      session?.lock();
      if (!mounted) return;
      _pinCtrl.clear();
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlockBiometric() async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    VaultSession? session;
    try {
      session = await VaultManager.instance.unlockWithBiometrics(widget.username);
      if (!mounted) {
        session.lock();
        return;
      }
      await widget.onUnlocked(context, session);
    } catch (e) {
      session?.lock();
      if (!mounted) return;
      final stillHasBio =
          await VaultManager.instance.hasBiometricUnlock(widget.username);
      setState(() {
        _hasBiometric = stillHasBio && _bioAvailable;
        if (!_hasBiometric) {
          _activeMode = _hasPin ? UnlockMethod.pin : UnlockMethod.password;
        }
        _error = e.toString();
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleSwitchAccount() async {
    final cb = widget.onSwitchAccount;
    if (_busy || cb == null) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await cb(context);
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleResetLocalVault() async {
    if (_busy) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Row(
          children: [
            Icon(Icons.delete_forever, color: Colors.red),
            SizedBox(width: 8),
            Text('重置本地加密数据'),
          ],
        ),
        content: Text(
          '若忘记本地主密码或本地密钥损坏，可清除账号“${widget.username}”在本机上的：\n'
          '• 本地聊天历史数据库\n'
          '• 本地保险库主密钥与快捷解锁槽\n'
          '• 本机 Signal 身份钥与会话密钥\n\n'
          '清除后可重新设置本地主密码并正常使用（对方需重新核对你的安全码）。确定继续吗？',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('取消'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: Colors.red),
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('确认重置'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      SignalStoreKeyRing.clearKey();
      await ChatDatabase.deleteDatabaseFiles(widget.username);
      await VaultManager.instance.wipeVault(widget.username);
      await wipeUserKeys(widget.username);
      _passwordCtrl.clear();
      _confirmCtrl.clear();
      _pinCtrl.clear();
      await _loadState();
    } catch (e) {
      if (!mounted) return;
      setState(() => _error = '重置失败: $e');
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_initializing) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(
          widget.title ??
              (!_hasVault
                  ? (_isLegacyMigration ? '升级本地安全加密' : '设置本地解锁密码')
                  : '解锁本地加密数据'),
        ),
        actions: [
          if (widget.onSwitchAccount != null)
            TextButton(
              onPressed: _busy ? null : _handleSwitchAccount,
              child: const Text('切换账号'),
            ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: !_hasVault ? _buildSetupForm() : _buildUnlockForm(),
          ),
        ),
      ),
    );
  }

  Widget _buildSetupForm() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Icon(Icons.enhanced_encryption, size: 52, color: Colors.teal),
        const SizedBox(height: 12),
        Text(
          '账号：${widget.username}',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: 8),
        Text(
          _isLegacyMigration
              ? '检测到旧版未受密码保护的本地数据，请设置一个本地主密码。系统将使用 Argon2id 信封加密无缝迁移现有聊天记录与 Signal 密钥。'
              : '请设置本地主密码以保护本机聊天记录与 Signal 私钥（建议使用 12 位以上密码；忘记主密码将无法解密本地历史）。',
          style: Theme.of(context).textTheme.bodySmall,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: 20),
        TextField(
          controller: _passwordCtrl,
          obscureText: _obscurePwd,
          decoration: InputDecoration(
            labelText: '本地主密码（至少 8 位）',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              icon: Icon(_obscurePwd ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscurePwd = !_obscurePwd),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _confirmCtrl,
          obscureText: _obscurePwd,
          decoration: const InputDecoration(
            labelText: '确认本地主密码',
            border: OutlineInputBorder(),
          ),
          onSubmitted: (_) => _busy ? null : _setupVault(),
        ),
        const SizedBox(height: 16),
        if (_error != null) ...[
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
        ],
        FilledButton(
          onPressed: _busy ? null : _setupVault,
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
          child: _busy
              ? const SizedBox(
                  height: 20,
                  width: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text(_isLegacyMigration ? '设置密码并迁移' : '创建本地加密保险库'),
        ),
      ],
    );
  }

  Widget _buildUnlockForm() {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(
          _activeMode == UnlockMethod.biometric
              ? Icons.fingerprint
              : _activeMode == UnlockMethod.pin
                  ? Icons.pin_outlined
                  : Icons.lock_outline,
          size: 56,
          color: Theme.of(context).colorScheme.primary,
        ),
        const SizedBox(height: 12),
        Text(
          widget.username,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.titleLarge,
        ),
        const SizedBox(height: 6),
        Text(
          '本地聊天记录与 Signal 密钥已锁定',
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 24),
        if (_activeMode == UnlockMethod.biometric) ...[
          FilledButton.icon(
            onPressed: _busy ? null : _unlockBiometric,
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            icon: _busy
                ? const SizedBox(
                    height: 18,
                    width: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.fingerprint),
            label: const Text('使用生物验证解锁'),
          ),
        ] else if (_activeMode == UnlockMethod.pin) ...[
          TextField(
            controller: _pinCtrl,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            maxLength: 8,
            decoration: const InputDecoration(
              labelText: '输入 PIN 码（4~8 位数字）',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _busy ? null : _unlockPin(),
          ),
          const SizedBox(height: 8),
          FilledButton(
            onPressed: _busy ? null : _unlockPin,
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: _busy
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('PIN 码解锁'),
          ),
        ] else ...[
          TextField(
            controller: _passwordCtrl,
            autofocus: true,
            obscureText: _obscurePwd,
            decoration: InputDecoration(
              labelText: '输入本地主密码',
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                icon:
                    Icon(_obscurePwd ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _obscurePwd = !_obscurePwd),
              ),
            ),
            onSubmitted: (_) => _busy ? null : _unlockPassword(),
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed: _busy ? null : _unlockPassword,
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: _busy
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('主密码解锁'),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 14),
          Text(
            _error!,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
            textAlign: TextAlign.center,
          ),
        ],
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.center,
          spacing: 8,
          children: [
            if (_activeMode != UnlockMethod.password)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _activeMode = UnlockMethod.password;
                          _error = null;
                        }),
                child: const Text('改用主密码解锁'),
              ),
            if (_activeMode != UnlockMethod.pin && _hasPin)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _activeMode = UnlockMethod.pin;
                          _error = null;
                        }),
                child: const Text('改用 PIN 码'),
              ),
            if (_activeMode != UnlockMethod.biometric && _hasBiometric)
              TextButton(
                onPressed: _busy
                    ? null
                    : () {
                        setState(() {
                          _activeMode = UnlockMethod.biometric;
                          _error = null;
                        });
                        _unlockBiometric();
                      },
                child: const Text('改用生物验证'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : _handleResetLocalVault,
          style: TextButton.styleFrom(
            foregroundColor: Theme.of(context).colorScheme.error,
          ),
          child: const Text('忘记主密码 / 重置本地数据'),
        ),
      ],
    );
  }
}
