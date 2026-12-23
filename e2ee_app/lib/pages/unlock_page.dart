import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../account_storage.dart';
import '../db.dart';
import '../error_utils.dart';
import '../stores.dart';
import '../vault.dart';

/// 本地保险库创建、旧密钥迁移与解锁页面（支持主密码 / PIN 码 / 硬件绑定生物验证）。
class UnlockPage extends StatefulWidget {
  const UnlockPage({
    super.key,
    required this.username,
    required this.onUnlocked,
    this.storageId,
    this.onSwitchAccount,
    this.onBeforeResetLocalData,
    this.title,
  });

  final String username;

  /// 本地存储命名空间（服务器 + 用户名），缺省时回退为用户名。
  final String? storageId;
  final Future<void> Function(BuildContext unlockContext, VaultSession session)
      onUnlocked;
  final Future<void> Function(BuildContext unlockContext)? onSwitchAccount;
  final Future<void> Function()? onBeforeResetLocalData;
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
  int _masterBackoffRemaining = 0;
  Timer? _backoffTimer;

  String get _sid => widget.storageId ?? widget.username;

  @override
  void initState() {
    super.initState();
    _loadState();
  }

  @override
  void dispose() {
    _backoffTimer?.cancel();
    _passwordCtrl.dispose();
    _confirmCtrl.dispose();
    _pinCtrl.dispose();
    super.dispose();
  }

  void _syncBackoffCountdown() {
    final remain =
        VaultManager.instance.masterBackoffRemainingSeconds(_sid);
    _backoffTimer?.cancel();
    if (!mounted) return;
    setState(() => _masterBackoffRemaining = remain);
    if (remain > 0) {
      _backoffTimer = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) {
          t.cancel();
          return;
        }
        final left = VaultManager.instance
            .masterBackoffRemainingSeconds(_sid);
        if (left <= 0) {
          t.cancel();
          setState(() => _masterBackoffRemaining = 0);
        } else {
          setState(() => _masterBackoffRemaining = left);
        }
      });
    }
  }

  Future<void> _loadState() async {
    final vm = VaultManager.instance;
    if (widget.storageId != null) {
      await AccountStorageMigrator.adoptLegacyIfNeeded(
        username: widget.username,
        storageId: _sid,
      );
    }
    final hasVault = await vm.hasVault(_sid);
    final hasLegacy = !hasVault && await vm.hasLegacyPlainKey(_sid);
    final hasPin = hasVault && await vm.hasPinUnlock(_sid);
    final hasBio = hasVault && await vm.hasBiometricUnlock(_sid);
    final bioAvail = hasBio && await vm.isBiometricAvailable();
    final prefs = await vm.loadPrefs(_sid);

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
    _syncBackoffCountdown();

    if (hasVault && mode == UnlockMethod.biometric) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _unlockBiometric();
      });
    }
  }

  Future<void> _setupVault() async {
    if (_busy) return;
    final pwd = _passwordCtrl.text;
    final confirm = _confirmCtrl.text;
    if (pwd.length < VaultManager.minMasterPasswordLength) {
      setState(() =>
          _error = '本地主密码长度至少 ${VaultManager.minMasterPasswordLength} 位');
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
        final migrated = await vm.migrateLegacyKey(_sid, pwd);
        session = migrated.session;
        try {
          await ChatDatabase.migrateLegacyDatabase(
            _sid,
            legacyKeyHex: migrated.legacyDbKeyHex,
            newDbSubkey: session.dbSubkey,
            newDbSubkeyHex: session.dbSubkeyHex,
          );
        } catch (_) {
          await vm.rollbackUnfinishedMigration(_sid);
          rethrow;
        }
        await vm.deleteLegacyPlainKeys(_sid);
      } else {
        session = await vm.createVault(_sid, pwd);
      }
      if (!mounted) {
        session.lock();
        return;
      }
      await widget.onUnlocked(context, session);
    } catch (e) {
      debugPrint('初始化本地保险库失败: $e');
      session?.lock();
      if (!mounted) return;
      setState(
        () => _error = friendlyErrorMessage(e, fallback: '创建本地加密保险库失败，请重试'),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlockPassword() async {
    if (_busy || _masterBackoffRemaining > 0) return;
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
      session = await VaultManager.instance.unlock(_sid, pwd);
      if (!mounted) {
        session.lock();
        return;
      }
      await widget.onUnlocked(context, session);
    } catch (e) {
      debugPrint('主密码解锁失败: $e');
      session?.lock();
      if (!mounted) return;
      _syncBackoffCountdown();
      setState(
        () => _error = friendlyErrorMessage(e, fallback: '解锁失败，请确认主密码是否正确'),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlockPin() async {
    if (_busy) return;
    final pin = _pinCtrl.text.trim();
    if (pin.length < 4) {
      setState(() => _error = '请输入 6~8 位数字 PIN 码');
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    VaultSession? session;
    try {
      session = await VaultManager.instance.unlockWithPin(_sid, pin);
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
      debugPrint('PIN 解锁失败: $e');
      session?.lock();
      if (!mounted) return;
      _pinCtrl.clear();
      setState(
        () => _error = friendlyErrorMessage(e, fallback: 'PIN 码验证失败，请重试'),
      );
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
      session = await VaultManager.instance.unlockWithBiometrics(_sid);
      if (!mounted) {
        session.lock();
        return;
      }
      await widget.onUnlocked(context, session);
    } catch (e) {
      debugPrint('生物验证解锁失败: $e');
      session?.lock();
      if (!mounted) return;
      final stillHasBio =
          await VaultManager.instance.hasBiometricUnlock(_sid);
      if (!mounted) return;
      setState(() {
        _hasBiometric = stillHasBio && _bioAvailable;
        if (!_hasBiometric) {
          _activeMode = _hasPin ? UnlockMethod.pin : UnlockMethod.password;
        }
        _error = friendlyErrorMessage(e, fallback: '生物验证未通过，请改用密码解锁');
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
      debugPrint('切换账号失败: $e');
      if (!mounted) return;
      setState(
        () => _error = friendlyErrorMessage(e, fallback: '切换账号失败，请重试'),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _handleResetLocalVault() async {
    if (_busy) return;
    final confirmCtrl = TextEditingController();
    final cs = Theme.of(context).colorScheme;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final input = confirmCtrl.text.trim();
          final matches = input == widget.username ||
              input.toUpperCase() == 'RESET';
          return AlertDialog(
            title: Row(
              children: [
                Icon(Icons.delete_forever, color: cs.error),
                const SizedBox(width: 8),
                const Expanded(child: Text('重置本地加密数据')),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    '此操作将永久删除账号“${widget.username}”在本机上的：\n'
                    '• 本地聊天历史数据库（不保留先前群聊与私人聊天名称）\n'
                    '• 自动退出已加入的所有群聊并清空未送达离线消息\n'
                    '• 本地保险库主密钥与快捷解锁槽\n'
                    '• 本机 Signal 身份钥与会话密钥\n\n'
                    '清除后可重新设置本地主密码并正常使用（对方需重新核对你的安全码）。',
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: confirmCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: '请输入“${widget.username}”或“RESET”以确认',
                      border: const OutlineInputBorder(),
                    ),
                    onChanged: (_) => setDialogState(() {}),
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
                style: FilledButton.styleFrom(
                  backgroundColor: cs.error,
                  foregroundColor: cs.onError,
                ),
                onPressed: matches ? () => Navigator.pop(ctx, true) : null,
                child: const Text('确认重置'),
              ),
            ],
          );
        },
      ),
    );
    confirmCtrl.dispose();
    if (confirmed != true || !mounted) return;

    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final beforeReset = widget.onBeforeResetLocalData;
      if (beforeReset != null) {
        try {
          await beforeReset();
        } catch (e) {
          debugPrint('重置前清理服务端会话失败: $e');
        }
      }
      SignalStoreKeyRing.clearKey();
      await ChatDatabase.deleteDatabaseFiles(_sid);
      await VaultManager.instance.wipeVault(_sid);
      await wipeUserKeys(_sid);
      _passwordCtrl.clear();
      _confirmCtrl.clear();
      _pinCtrl.clear();
      await _loadState();
    } catch (e) {
      debugPrint('重置本地数据失败: $e');
      if (!mounted) return;
      setState(
        () => _error = friendlyErrorMessage(e, fallback: '重置本地数据失败，请重试'),
      );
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
    final cs = Theme.of(context).colorScheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Icon(Icons.enhanced_encryption, size: 52, color: cs.primary),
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
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: '本地主密码（至少 8 位）',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              tooltip: _obscurePwd ? '显示密码' : '隐藏密码',
              icon: Icon(_obscurePwd ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscurePwd = !_obscurePwd),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _confirmCtrl,
          obscureText: _obscurePwd,
          textInputAction: TextInputAction.done,
          decoration: InputDecoration(
            labelText: '确认本地主密码',
            border: const OutlineInputBorder(),
            suffixIcon: IconButton(
              tooltip: _obscurePwd ? '显示密码' : '隐藏密码',
              icon: Icon(_obscurePwd ? Icons.visibility_off : Icons.visibility),
              onPressed: () => setState(() => _obscurePwd = !_obscurePwd),
            ),
          ),
          onSubmitted: (_) {
            if (!_busy) _setupVault();
          },
        ),
        const SizedBox(height: 16),
        if (_error != null) ...[
          Text(
            _error!,
            style: TextStyle(color: cs.error),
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
    final cs = Theme.of(context).colorScheme;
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
          color: cs.primary,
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
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: VaultManager.maxPinLength,
            decoration: const InputDecoration(
              labelText: '输入 PIN 码（6~8 位数字）',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) {
              if (!_busy) _unlockPin();
            },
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
                tooltip: _obscurePwd ? '显示密码' : '隐藏密码',
                icon:
                    Icon(_obscurePwd ? Icons.visibility_off : Icons.visibility),
                onPressed: () => setState(() => _obscurePwd = !_obscurePwd),
              ),
            ),
            onSubmitted: (_) {
              if (!_busy && _masterBackoffRemaining == 0) _unlockPassword();
            },
          ),
          const SizedBox(height: 16),
          FilledButton(
            onPressed:
                (_busy || _masterBackoffRemaining > 0) ? null : _unlockPassword,
            style:
                FilledButton.styleFrom(minimumSize: const Size.fromHeight(48)),
            child: _busy
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : Text(
                    _masterBackoffRemaining > 0
                        ? '请等待 $_masterBackoffRemaining 秒后再试'
                        : '主密码解锁',
                  ),
          ),
        ],
        if (_error != null) ...[
          const SizedBox(height: 14),
          Text(
            _error!,
            style: TextStyle(color: cs.error),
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
          style: TextButton.styleFrom(foregroundColor: cs.error),
          child: const Text('忘记主密码 / 重置本地数据'),
        ),
      ],
    );
  }
}
