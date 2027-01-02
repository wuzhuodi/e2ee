import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../account_storage.dart';
import '../db.dart';
import '../error_utils.dart';
import '../l10n/app_locale.dart';
import '../stores.dart';
import '../temp_cleanup.dart';
import '../vault.dart';
import 'welcome_wizard.dart';

/// 本地保险库创建、旧密钥迁移与解锁页面（支持主密码 / PIN 码 / 硬件绑定生物验证）。
class UnlockPage extends StatefulWidget {
  const UnlockPage({
    super.key,
    required this.username,
    required this.onUnlocked,
    this.serverBase,
    this.storageId,
    this.onSwitchAccount,
    this.onBeforeResetLocalData,
    this.title,
  });

  final String username;

  /// 当前连接的服务器地址（用于在首次登录欢迎页展示）。
  final String? serverBase;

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
  final _pinCtrl = TextEditingController();

  bool _initializing = true;
  bool _busy = false;
  bool _hasVault = false;
  bool _isLegacyMigration = false;
  bool _hasPin = false;
  bool _hasBiometric = false;
  bool _bioAvailable = false;
  bool _hwBioAvailable = false;
  VaultPrefs _loadedPrefs = const VaultPrefs();
  VaultSession? _postUnlockSession;
  String? _unlockedMasterPwd;
  bool _postUnlockSessionHandedOff = false;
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
    if (!_postUnlockSessionHandedOff) {
      _postUnlockSession?.lock();
    }
    _unlockedMasterPwd = null;
    _backoffTimer?.cancel();
    _passwordCtrl.clear();
    _pinCtrl.clear();
    _passwordCtrl.dispose();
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
    final hwBioAvail = await vm.isBiometricAvailable();
    final bioAvail = hasBio && hwBioAvail;
    final prefs = await vm.loadPrefs(_sid);
    await vm.loadPersistedMasterBackoffSeconds(_sid);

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
      _hwBioAvailable = hwBioAvail;
      _loadedPrefs = prefs;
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

  Future<void> _completeOrEnterWelcome(
    VaultSession session, {
    String? masterPassword,
  }) async {
    final done = await VaultManager.instance.isOnboardingCompleted(_sid);
    if (!mounted) {
      session.lock();
      return;
    }
    if (done) {
      await widget.onUnlocked(context, session);
      return;
    }
    setState(() {
      _postUnlockSession = session;
      _unlockedMasterPwd = masterPassword;
      _postUnlockSessionHandedOff = false;
      _error = null;
    });
  }

  Future<void> _unlockPassword() async {
    if (_busy || _masterBackoffRemaining > 0) return;
    final pwd = _passwordCtrl.text;
    if (pwd.isEmpty) {
      setState(() => _error = context.l10n.unlockErrEmptyPassword);
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    VaultSession? session;
    try {
      session = await VaultManager.instance.unlock(
        _sid,
        pwd,
        serverBase: widget.serverBase,
      );
      if (!mounted) {
        session.lock();
        return;
      }
      await _completeOrEnterWelcome(session, masterPassword: pwd);
    } catch (e) {
      debugPrint('主密码解锁失败: $e');
      session?.lock();
      if (!mounted) return;
      _syncBackoffCountdown();
      setState(
        () => _error = friendlyErrorMessage(
          e,
          fallback: context.l10n.unlockErrFailedFallback,
        ),
      );
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _unlockPin() async {
    if (_busy) return;
    final pin = _pinCtrl.text.trim();
    if (pin.length < VaultManager.minPinLength ||
        pin.length > VaultManager.maxPinLength) {
      setState(
        () => _error = context.l10n.unlockErrPinLength(
          VaultManager.minPinLength,
          VaultManager.maxPinLength,
        ),
      );
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    VaultSession? session;
    try {
      session = await VaultManager.instance.unlockWithPin(
        _sid,
        pin,
        serverBase: widget.serverBase,
      );
      if (!mounted) {
        session.lock();
        return;
      }
      await _completeOrEnterWelcome(session);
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
        () => _error = friendlyErrorMessage(
          e,
          fallback: context.l10n.unlockErrPinFailedFallback,
        ),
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
      await _completeOrEnterWelcome(session);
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
        _error = friendlyErrorMessage(
          e,
          fallback: context.l10n.unlockErrBioFailedFallback,
        );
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
      if (!_postUnlockSessionHandedOff) {
        _postUnlockSession?.lock();
        _postUnlockSession = null;
      }
      await cb(context);
    } catch (e) {
      debugPrint('切换账号失败: $e');
      if (!mounted) return;
      setState(
        () => _error = friendlyErrorMessage(
          e,
          fallback: context.l10n.unlockErrSwitchFailedFallback,
        ),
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
          final l10n = ctx.l10n;
          final input = confirmCtrl.text.trim();
          final matches = input == widget.username ||
              input.toUpperCase() == 'RESET';
          return AlertDialog(
            title: Row(
              children: [
                Icon(Icons.delete_forever, color: cs.error),
                const SizedBox(width: 8),
                Expanded(child: Text(l10n.unlockResetTitle)),
              ],
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(l10n.unlockResetBody(widget.username)),
                  const SizedBox(height: 14),
                  TextField(
                    controller: confirmCtrl,
                    autofocus: true,
                    decoration: InputDecoration(
                      labelText: l10n.unlockResetConfirmLabel(widget.username),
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
                child: Text(l10n.commonCancel),
              ),
              FilledButton(
                style: FilledButton.styleFrom(
                  backgroundColor: cs.error,
                  foregroundColor: cs.onError,
                ),
                onPressed: matches ? () => Navigator.pop(ctx, true) : null,
                child: Text(l10n.unlockResetConfirmButton),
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
      if (!_postUnlockSessionHandedOff) {
        _postUnlockSession?.lock();
        _postUnlockSession = null;
      }
      SignalStoreKeyRing.clearKey();
      await TempPreviewCleaner.purgeAll();
      await ChatDatabase.deleteDatabaseFiles(_sid);
      await VaultManager.instance.wipeVault(_sid);
      await wipeUserKeys(_sid);
      _passwordCtrl.clear();
      _pinCtrl.clear();
      await _loadState();
    } catch (e) {
      debugPrint('重置本地数据失败: $e');
      if (!mounted) return;
      setState(
        () => _error = friendlyErrorMessage(
          e,
          fallback: context.l10n.unlockErrResetFailedFallback,
        ),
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

    final l10n = context.l10n;
    final showWelcomeWizard = !_hasVault || _postUnlockSession != null;

    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: Text(
          widget.title ??
              (showWelcomeWizard ? l10n.unlockWelcomeTitle : l10n.unlockTitle),
        ),
        actions: [
          if (widget.onSwitchAccount != null)
            TextButton(
              onPressed: _busy ? null : _handleSwitchAccount,
              child: Text(l10n.unlockSwitchAccount),
            ),
        ],
      ),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: showWelcomeWizard
              ? WelcomeSetupWizard(
                  key: ValueKey('welcome_${_sid}_${!_hasVault}'),
                  username: widget.username,
                  serverBase: widget.serverBase,
                  storageId: _sid,
                  needsVaultCreation: !_hasVault,
                  isLegacyMigration: _isLegacyMigration,
                  bioAvailable: _hwBioAvailable,
                  hasExistingPin: _hasPin,
                  hasExistingBiometric: _hasBiometric,
                  initialPrefs: _loadedPrefs,
                  existingSession: _postUnlockSession,
                  knownMasterPassword: _unlockedMasterPwd,
                  onCompleted: (session) async {
                    if (_postUnlockSession != null) {
                      _postUnlockSessionHandedOff = true;
                    }
                    try {
                      await widget.onUnlocked(context, session);
                    } catch (_) {
                      if (mounted &&
                          identical(session, _postUnlockSession) &&
                          session.isLocked) {
                        setState(() {
                          _postUnlockSession = null;
                          _unlockedMasterPwd = null;
                          _postUnlockSessionHandedOff = false;
                          _error = context.l10n.unlockErrReopenFailed;
                        });
                      }
                      rethrow;
                    }
                  },
                )
              : ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 400),
                  child: _buildUnlockForm(),
                ),
        ),
      ),
    );
  }

  Widget _buildUnlockForm() {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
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
          l10n.unlockSubtitle,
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
            label: Text(l10n.unlockWithBiometric),
          ),
        ] else if (_activeMode == UnlockMethod.pin) ...[
          TextField(
            controller: _pinCtrl,
            autofocus: true,
            obscureText: true,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly],
            maxLength: VaultManager.maxPinLength,
            decoration: InputDecoration(
              labelText: l10n.unlockPinLabel,
              border: const OutlineInputBorder(),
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
                : Text(l10n.unlockPinButton),
          ),
        ] else ...[
          TextField(
            controller: _passwordCtrl,
            autofocus: true,
            obscureText: _obscurePwd,
            decoration: InputDecoration(
              labelText: l10n.unlockPasswordLabel,
              border: const OutlineInputBorder(),
              suffixIcon: IconButton(
                tooltip: _obscurePwd
                    ? l10n.commonShowPassword
                    : l10n.commonHidePassword,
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
                        ? l10n.unlockWaitSeconds(_masterBackoffRemaining)
                        : l10n.unlockPasswordButton,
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
                child: Text(l10n.unlockUsePassword),
              ),
            if (_activeMode != UnlockMethod.pin && _hasPin)
              TextButton(
                onPressed: _busy
                    ? null
                    : () => setState(() {
                          _activeMode = UnlockMethod.pin;
                          _error = null;
                        }),
                child: Text(l10n.unlockUsePin),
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
                child: Text(l10n.unlockUseBiometric),
              ),
          ],
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _busy ? null : _handleResetLocalVault,
          style: TextButton.styleFrom(foregroundColor: cs.error),
          child: Text(l10n.unlockForgotReset),
        ),
      ],
    );
  }
}
