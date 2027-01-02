import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';

import '../app_info.dart';
import '../browser.dart' as browser;
import '../error_utils.dart';
import '../l10n/app_locale.dart';
import '../update_checker.dart';
import '../vault.dart';

/// 首次登录欢迎与初始化设置向导：
/// - 新账号（`needsVaultCreation == true`）：3 步一体化完成「设置本地主密码 -> 解锁方式与应用锁 -> 通知/托盘/自动检查更新」；
/// - 已有保险库但未完成引导的老账号（`needsVaultCreation == false`）：解锁后 2 步完成偏好确认，无需重复建库。
class WelcomeSetupWizard extends StatefulWidget {
  const WelcomeSetupWizard({
    super.key,
    required this.username,
    required this.storageId,
    required this.needsVaultCreation,
    required this.bioAvailable,
    required this.hasExistingPin,
    required this.hasExistingBiometric,
    required this.initialPrefs,
    required this.onCompleted,
    this.serverBase,
    this.existingSession,
    this.knownMasterPassword,
    this.vaultManager,
  });

  final String username;
  final String? serverBase;
  final String storageId;
  final bool needsVaultCreation;
  final bool bioAvailable;
  final bool hasExistingPin;
  final bool hasExistingBiometric;
  final VaultPrefs initialPrefs;

  /// 老账号解锁后进入偏好向导时传入已解包的会话。
  final VaultSession? existingSession;

  /// 若刚通过主密码解锁，传入主密码以便绑定 PIN / 生物验证时免重复输入。
  final String? knownMasterPassword;

  /// 完成全部引导与本地初始化后的回调。
  final Future<void> Function(VaultSession session) onCompleted;

  /// 可选注入的 VaultManager（测试用；缺省使用 `VaultManager.instance`）。
  final VaultManager? vaultManager;

  @override
  State<WelcomeSetupWizard> createState() => _WelcomeSetupWizardState();
}

class _WelcomeSetupWizardState extends State<WelcomeSetupWizard> {
  final _masterPwdCtrl = TextEditingController();
  final _masterConfirmCtrl = TextEditingController();
  final _pinCtrl = TextEditingController();
  final _pinConfirmCtrl = TextEditingController();
  final _verifyMasterForSlotCtrl = TextEditingController();

  late int _step;
  bool _obscureMaster = true;
  bool _obscureVerifyMaster = true;
  bool _submitting = false;
  String? _error;

  late UnlockMethod _unlockMethod;
  late bool _skipWarmStart;
  late int _autoLockSeconds;
  late bool _notificationsEnabled;
  bool _autoCheckUpdate = false;

  /// 若最后一步中途（例如取消系统生物识别弹窗）发生异常，缓存已创建的保险库会话，避免重试时报“已存在保险库”。
  VaultSession? _createdSession;
  String? _createdVaultPwd;
  bool _handedOffSession = false;

  int get _totalSteps => widget.needsVaultCreation ? 3 : 2;

  /// 逻辑步骤编号统一映射为：
  /// 0 = 设置本地主密码（仅 `needsVaultCreation` 有），1 = 解锁方式与应用锁，2 = 通知、窗口与更新。
  int get _logicalStep => widget.needsVaultCreation ? _step : _step + 1;

  bool get _needsMasterPasswordToBindPin {
    if (_unlockMethod != UnlockMethod.pin) return false;
    if (widget.needsVaultCreation) return false;
    if (widget.hasExistingPin && _pinCtrl.text.trim().isEmpty) return false;
    return (widget.knownMasterPassword == null ||
        widget.knownMasterPassword!.isEmpty);
  }

  bool get _needsMasterPasswordToBindBio {
    if (_unlockMethod != UnlockMethod.biometric) return false;
    if (widget.needsVaultCreation) return false;
    if (widget.hasExistingBiometric) return false;
    return (widget.knownMasterPassword == null ||
        widget.knownMasterPassword!.isEmpty);
  }

  @override
  void initState() {
    super.initState();
    _step = 0;
    _unlockMethod = widget.initialPrefs.unlockMethod;
    if (_unlockMethod == UnlockMethod.biometric &&
        !widget.bioAvailable &&
        !widget.hasExistingBiometric) {
      _unlockMethod = UnlockMethod.password;
    }
    _skipWarmStart = widget.initialPrefs.skipUnlockOnWarmStart;
    _autoLockSeconds = widget.initialPrefs.autoLockSeconds;
    _notificationsEnabled = widget.initialPrefs.notificationsEnabled;
    _loadDevicePrefs();
  }

  Future<void> _loadDevicePrefs() async {
    final autoCheck = await UpdateChecker.readAutoCheckEnabled();
    if (!mounted) return;
    setState(() {
      _autoCheckUpdate = autoCheck;
    });
  }

  @override
  void dispose() {
    if (!_handedOffSession) {
      _createdSession?.lock();
    }
    _masterPwdCtrl.dispose();
    _masterConfirmCtrl.dispose();
    _pinCtrl.dispose();
    _pinConfirmCtrl.dispose();
    _verifyMasterForSlotCtrl.dispose();
    super.dispose();
  }

  bool _validateLogicalStep0() {
    final l10n = context.l10n;
    final pwd = _masterPwdCtrl.text;
    final confirm = _masterConfirmCtrl.text;
    if (pwd.length < VaultManager.minMasterPasswordLength) {
      setState(
        () => _error = l10n.welcomeErrMasterMinLen(
          VaultManager.minMasterPasswordLength,
        ),
      );
      return false;
    }
    if (pwd != confirm) {
      setState(() => _error = l10n.welcomeErrMasterMismatch);
      return false;
    }
    return true;
  }

  bool _validateLogicalStep1() {
    final l10n = context.l10n;
    if (_unlockMethod == UnlockMethod.pin) {
      final pin = _pinCtrl.text.trim();
      final confirmPin = _pinConfirmCtrl.text.trim();
      final mustInputPin =
          widget.needsVaultCreation || !widget.hasExistingPin || pin.isNotEmpty;
      if (mustInputPin) {
        if (!RegExp(r'^\d{6,8}$').hasMatch(pin)) {
          setState(
            () => _error = l10n.welcomeErrPinFormat(
              VaultManager.minPinLength,
              VaultManager.maxPinLength,
            ),
          );
          return false;
        }
        if (pin != confirmPin) {
          setState(() => _error = l10n.welcomeErrPinMismatch);
          return false;
        }
      }
      if (_needsMasterPasswordToBindPin &&
          _verifyMasterForSlotCtrl.text.isEmpty) {
        setState(() => _error = l10n.welcomeErrNeedMasterForPin);
        return false;
      }
    } else if (_unlockMethod == UnlockMethod.biometric) {
      if (!widget.bioAvailable && !widget.hasExistingBiometric) {
        setState(() => _error = l10n.welcomeErrBioUnsupported);
        return false;
      }
      if (_needsMasterPasswordToBindBio &&
          _verifyMasterForSlotCtrl.text.isEmpty) {
        setState(() => _error = l10n.welcomeErrNeedMasterForBio);
        return false;
      }
    }
    return true;
  }

  void _nextStep() {
    if (_submitting) return;
    setState(() => _error = null);
    if (_logicalStep == 0 && !_validateLogicalStep0()) return;
    if (_logicalStep == 1 && !_validateLogicalStep1()) return;
    if (_step < _totalSteps - 1) {
      setState(() => _step++);
    }
  }

  void _prevStep() {
    if (_submitting || _step <= 0) return;
    setState(() {
      _error = null;
      _step--;
    });
  }

  Future<void> _finishSetup() async {
    if (_submitting) return;
    setState(() => _error = null);
    if (widget.needsVaultCreation && !_validateLogicalStep0()) {
      setState(() => _step = 0);
      return;
    }
    if (!_validateLogicalStep1()) {
      setState(() => _step = widget.needsVaultCreation ? 1 : 0);
      return;
    }

    setState(() => _submitting = true);
    if (_notificationsEnabled) await browser.requestNotifications();
    if (!mounted) return;
    final vm = widget.vaultManager ?? VaultManager.instance;
    final sid = widget.storageId;

    try {
      // 1. 准备或创建 VaultSession
      VaultSession session;
      String? masterPwd;
      if (widget.needsVaultCreation) {
        masterPwd = _masterPwdCtrl.text;
        if (_createdSession == null && _createdVaultPwd != null) {
          _createdSession = await vm.unlock(sid, _createdVaultPwd!, serverBase: widget.serverBase);
        }
        if (_createdSession == null) {
          _createdSession = await vm.createVault(sid, masterPwd);
          _createdVaultPwd = masterPwd;
        } else if (_createdVaultPwd != null && _createdVaultPwd != masterPwd) {
          await vm.changePassword(
            sid,
            _createdVaultPwd!,
            masterPwd,
            serverBase: widget.serverBase,
          );
          _createdVaultPwd = masterPwd;
        }
        session = _createdSession!;
      } else {
        session = widget.existingSession!;
        masterPwd =
            (widget.knownMasterPassword != null &&
                widget.knownMasterPassword!.isNotEmpty)
            ? widget.knownMasterPassword
            : _verifyMasterForSlotCtrl.text;
      }

      // 2. 配置用户所选的快捷解锁槽位
      if (_unlockMethod == UnlockMethod.pin) {
        final pin = _pinCtrl.text.trim();
        if (widget.needsVaultCreation ||
            !widget.hasExistingPin ||
            pin.isNotEmpty) {
          await vm.enablePinUnlock(
            sid,
            masterPwd!,
            pin,
            serverBase: widget.serverBase,
          );
        }
      } else if (_unlockMethod == UnlockMethod.biometric) {
        if (widget.needsVaultCreation || !widget.hasExistingBiometric) {
          await vm.enableBiometricUnlock(
            sid,
            masterPwd!,
            serverBase: widget.serverBase,
          );
        }
      }

      // 3. 保存本账号安全与通知偏好
      final prefs = VaultPrefs(
        skipUnlockOnWarmStart: _skipWarmStart,
        unlockMethod: _unlockMethod,
        autoLockSeconds: _autoLockSeconds,
        notificationsEnabled: _notificationsEnabled,
      );
      await vm.savePrefs(sid, prefs);

      // 4. 保存设备级设置（自动检查更新、Windows 关闭窗口行为）
      await UpdateChecker.setAutoCheckEnabled(_autoCheckUpdate);

      // 5. 先移交解锁会话并完成主页面跳转，成功后再落盘欢迎引导完成标记
      _handedOffSession = true;
      if (!mounted) {
        session.lock();
        return;
      }
      try {
        await widget.onCompleted(session);
      } catch (_) {
        _handedOffSession = false;
        if (identical(session, _createdSession)) {
          session.lock();
          _createdSession = null;
        }
        rethrow;
      }
      await vm.markOnboardingCompleted(sid);
    } catch (e) {
      debugPrint('完成欢迎向导设置失败: $e');
      if (!mounted) return;
      setState(
        () => _error = friendlyErrorMessage(
          e,
          fallback: context.l10n.welcomeErrSaveFailed,
        ),
      );
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final stepLabels = widget.needsVaultCreation
        ? [
            l10n.welcomeStepMaster,
            l10n.welcomeStepUnlockNew,
            l10n.welcomeStepNotifNew,
          ]
        : [l10n.welcomeStepUnlockExisting, l10n.welcomeStepNotifExisting];

    return ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: 460),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 顶部欢迎横幅
          Icon(Icons.waving_hand_outlined, size: 42, color: cs.primary),
          const SizedBox(height: 10),
          Text(
            l10n.welcomeTitle(kAppName),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.headlineSmall
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 6),
          Text(
            widget.serverBase != null && widget.serverBase!.isNotEmpty
                ? l10n.welcomeAccountWithServer(
                    widget.username,
                    widget.serverBase!,
                  )
                : l10n.welcomeAccountOnly(widget.username),
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodyMedium
                ?.copyWith(color: cs.primary, fontWeight: FontWeight.w500),
          ),
          const SizedBox(height: 4),
          Text(
            l10n.welcomeIntro,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.bodySmall
                ?.copyWith(color: cs.onSurfaceVariant),
          ),
          const SizedBox(height: 16),

          // 步骤进度条
          Row(
            children: [
              for (var i = 0; i < stepLabels.length; i++) ...[
                if (i > 0) const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    children: [
                      Container(
                        height: 4,
                        decoration: BoxDecoration(
                          color: i <= _step
                              ? cs.primary
                              : cs.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(2),
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        stepLabels[i],
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: i == _step
                              ? FontWeight.w600
                              : FontWeight.w400,
                          color: i <= _step ? cs.primary : cs.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 20),

          // 当前步骤主体内容
          switch (_logicalStep) {
            0 => _buildMasterPasswordStep(context),
            1 => _buildUnlockAndLockStep(context),
            _ => _buildNotificationAndUpdateStep(context),
          },

          if (_error != null) ...[
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
              decoration: BoxDecoration(
                color: cs.errorContainer,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                _error!,
                style: TextStyle(color: cs.onErrorContainer, fontSize: 13),
                textAlign: TextAlign.center,
              ),
            ),
          ],
          const SizedBox(height: 20),

          // 底部导航按钮
          Row(
            children: [
              if (_step > 0) ...[
                Expanded(
                  child: OutlinedButton(
                    onPressed: _submitting ? null : _prevStep,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size.fromHeight(46),
                    ),
                    child: Text(l10n.commonBack),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                flex: 2,
                child: FilledButton(
                  onPressed: _submitting
                      ? null
                      : (_step < _totalSteps - 1 ? _nextStep : _finishSetup),
                  style: FilledButton.styleFrom(
                    minimumSize: const Size.fromHeight(46),
                  ),
                  child: _submitting
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : Text(
                          _step < _totalSteps - 1
                              ? l10n.commonNext
                              : l10n.welcomeFinishButton,
                        ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sectionCard(BuildContext context, {required List<Widget> children}) {
    final cs = Theme.of(context).colorScheme;
    return Card(
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );
  }

  Widget _buildMasterPasswordStep(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: cs.surfaceContainerHighest.withValues(alpha: 0.5),
            borderRadius: BorderRadius.circular(10),
          ),
          child: Text(
            l10n.welcomeMasterHint,
            style: const TextStyle(fontSize: 12.5, height: 1.45),
          ),
        ),
        const SizedBox(height: 16),
        TextField(
          controller: _masterPwdCtrl,
          obscureText: _obscureMaster,
          enabled: !_submitting,
          textInputAction: TextInputAction.next,
          decoration: InputDecoration(
            labelText: l10n.welcomeMasterLabel,
            border: const OutlineInputBorder(),
            prefixIcon: const Icon(Icons.vpn_key_outlined),
            suffixIcon: IconButton(
              tooltip: _obscureMaster
                  ? l10n.commonShowPassword
                  : l10n.commonHidePassword,
              icon: Icon(
                _obscureMaster ? Icons.visibility_off : Icons.visibility,
              ),
              onPressed: () => setState(() => _obscureMaster = !_obscureMaster),
            ),
          ),
        ),
        const SizedBox(height: 12),
        TextField(
          controller: _masterConfirmCtrl,
          obscureText: _obscureMaster,
          enabled: !_submitting,
          textInputAction: TextInputAction.done,
          onSubmitted: (_) => _nextStep(),
          decoration: InputDecoration(
            labelText: l10n.welcomeMasterConfirmLabel,
            border: const OutlineInputBorder(),
            prefixIcon: const Icon(Icons.lock_outline),
            suffixIcon: IconButton(
              tooltip: _obscureMaster
                  ? l10n.commonShowPassword
                  : l10n.commonHidePassword,
              icon: Icon(
                _obscureMaster ? Icons.visibility_off : Icons.visibility,
              ),
              onPressed: () => setState(() => _obscureMaster = !_obscureMaster),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildUnlockAndLockStep(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final canSelectBio = widget.bioAvailable || widget.hasExistingBiometric;
    final timeoutOptions = <(int, String)>[
      (0, l10n.settingsAutoLockImmediate),
      (60, l10n.settingsAutoLock1m),
      (300, l10n.settingsAutoLock5m),
      (900, l10n.settingsAutoLock15m),
      (-1, l10n.settingsAutoLockNever),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.welcomeUnlockMethodHeader,
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(color: cs.primary),
        ),
        const SizedBox(height: 8),
        _sectionCard(
          context,
          children: [
            ListTile(
              leading: const Icon(Icons.vpn_key_outlined),
              title: Text(l10n.welcomeMethodPasswordTitle),
              subtitle: Text(l10n.welcomeMethodPasswordSub),
              trailing: Icon(
                _unlockMethod == UnlockMethod.password
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: _unlockMethod == UnlockMethod.password
                    ? cs.primary
                    : null,
              ),
              onTap: _submitting
                  ? null
                  : () => setState(() {
                      _unlockMethod = UnlockMethod.password;
                      _error = null;
                    }),
            ),
            const Divider(height: 1),
            ListTile(
              leading: const Icon(Icons.pin_outlined),
              title: Text(l10n.welcomeMethodPinTitle),
              subtitle: Text(l10n.welcomeMethodPinSub),
              trailing: Icon(
                _unlockMethod == UnlockMethod.pin
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: _unlockMethod == UnlockMethod.pin ? cs.primary : null,
              ),
              onTap: _submitting
                  ? null
                  : () => setState(() {
                      _unlockMethod = UnlockMethod.pin;
                      _error = null;
                    }),
            ),
            if (_unlockMethod == UnlockMethod.pin) ...[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    TextField(
                      controller: _pinCtrl,
                      obscureText: true,
                      enabled: !_submitting,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      maxLength: VaultManager.maxPinLength,
                      decoration: InputDecoration(
                        labelText:
                            widget.hasExistingPin && !widget.needsVaultCreation
                            ? l10n.welcomeNewPinOptionalLabel
                            : l10n.welcomeSetPinLabel,
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                      onChanged: (_) => setState(() {}),
                    ),
                    const SizedBox(height: 8),
                    TextField(
                      controller: _pinConfirmCtrl,
                      obscureText: true,
                      enabled: !_submitting,
                      keyboardType: TextInputType.number,
                      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                      maxLength: VaultManager.maxPinLength,
                      decoration: InputDecoration(
                        labelText: l10n.welcomeConfirmPinLabel,
                        isDense: true,
                        border: const OutlineInputBorder(),
                      ),
                    ),
                    if (_needsMasterPasswordToBindPin) ...[
                      const SizedBox(height: 8),
                      TextField(
                        controller: _verifyMasterForSlotCtrl,
                        obscureText: _obscureVerifyMaster,
                        enabled: !_submitting,
                        decoration: InputDecoration(
                          labelText: l10n.welcomeVerifyMasterForPinLabel,
                          isDense: true,
                          border: const OutlineInputBorder(),
                          suffixIcon: IconButton(
                            icon: Icon(
                              _obscureVerifyMaster
                                  ? Icons.visibility_off
                                  : Icons.visibility,
                            ),
                            onPressed: () => setState(
                              () =>
                                  _obscureVerifyMaster = !_obscureVerifyMaster,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            ],
            const Divider(height: 1),
            ListTile(
              enabled: canSelectBio && !_submitting,
              leading: const Icon(Icons.fingerprint),
              title: Text(l10n.welcomeMethodBioTitle),
              subtitle: Text(
                canSelectBio
                    ? l10n.welcomeMethodBioSubAvailable
                    : l10n.welcomeMethodBioSubUnavailable,
              ),
              trailing: Icon(
                _unlockMethod == UnlockMethod.biometric
                    ? Icons.radio_button_checked
                    : Icons.radio_button_unchecked,
                color: _unlockMethod == UnlockMethod.biometric
                    ? cs.primary
                    : null,
              ),
              onTap: (!canSelectBio || _submitting)
                  ? null
                  : () => setState(() {
                      _unlockMethod = UnlockMethod.biometric;
                      _error = null;
                    }),
            ),
            if (_unlockMethod == UnlockMethod.biometric &&
                _needsMasterPasswordToBindBio)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 4, 16, 14),
                child: TextField(
                  controller: _verifyMasterForSlotCtrl,
                  obscureText: _obscureVerifyMaster,
                  enabled: !_submitting,
                  decoration: InputDecoration(
                    labelText: l10n.welcomeVerifyMasterForBioLabel,
                    isDense: true,
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureVerifyMaster
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                      onPressed: () => setState(
                        () => _obscureVerifyMaster = !_obscureVerifyMaster,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          l10n.welcomeAppLockHeader,
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(color: cs.primary),
        ),
        const SizedBox(height: 8),
        _sectionCard(
          context,
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.lock_clock_outlined),
              title: Text(l10n.welcomeWarmStartTitle),
              subtitle: Text(
                _skipWarmStart
                    ? l10n.welcomeWarmStartSubOn
                    : l10n.welcomeWarmStartSubOff,
              ),
              value: _skipWarmStart,
              onChanged: _submitting
                  ? null
                  : (v) => setState(() => _skipWarmStart = v),
            ),
            if (_skipWarmStart) ...[
              const Divider(height: 1),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      l10n.welcomeAutoLockTimeoutLabel,
                      style: Theme.of(context).textTheme.bodyMedium
                          ?.copyWith(fontWeight: FontWeight.w500),
                    ),
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final opt in timeoutOptions)
                          ChoiceChip(
                            label: Text(opt.$2),
                            selected: _autoLockSeconds == opt.$1,
                            onSelected: _submitting
                                ? null
                                : (_) =>
                                      setState(() => _autoLockSeconds = opt.$1),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ],
    );
  }

  Widget _buildNotificationAndUpdateStep(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          l10n.welcomeNotifHeader,
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(color: cs.primary),
        ),
        const SizedBox(height: 8),
        _sectionCard(
          context,
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.notifications_outlined),
              title: Text(l10n.welcomeNotifTitle),
              subtitle: Text(l10n.welcomeNotifSub),
              value: _notificationsEnabled,
              onChanged: _submitting
                  ? null
                  : (v) {
                      if (v) browser.requestNotifications();
                      setState(() => _notificationsEnabled = v);
                    },
            ),
          ],
        ),
        const SizedBox(height: 16),
        Text(
          l10n.welcomeUpdateHeader,
          style: Theme.of(context).textTheme.labelLarge
              ?.copyWith(color: cs.primary),
        ),
        const SizedBox(height: 8),
        _sectionCard(
          context,
          children: [
            SwitchListTile(
              secondary: const Icon(Icons.autorenew_outlined),
              title: Text(l10n.welcomeAutoUpdateTitle),
              subtitle: Text(l10n.welcomeAutoUpdateSub),
              value: _autoCheckUpdate,
              onChanged: _submitting
                  ? null
                  : (v) => setState(() => _autoCheckUpdate = v),
            ),
          ],
        ),
      ],
    );
  }
}
