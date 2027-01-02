import 'dart:math';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_info.dart';
import '../error_utils.dart';
import '../l10n/app_locale.dart';
import '../models.dart';
import '../ssh_admin_controller.dart';
import '../update_checker.dart';
import 'language_selection_page.dart';

class ConnectPage extends StatefulWidget {
  const ConnectPage({super.key, required this.controller});

  final SshAdminController controller;

  @override
  State<ConnectPage> createState() => _ConnectPageState();
}

class _ConnectPageState extends State<ConnectPage> {
  String _editingId = _newId();
  final _nameCtrl = TextEditingController();
  final _hostCtrl = TextEditingController();
  final _portCtrl = TextEditingController(text: '22');
  final _userCtrl = TextEditingController(text: 'root');
  final _secretCtrl = TextEditingController();
  final _keyPathCtrl = TextEditingController();
  final _appDirCtrl = TextEditingController(text: '/opt/chat');
  final _serviceCtrl = TextEditingController(text: 'chat');

  SshAuthMode _authMode = SshAuthMode.password;
  bool _rememberSecret = true;
  bool _obscureSecret = true;
  bool _showAdvanced = false;
  String? _errorText;
  int _profileLoadSeq = 0;

  static String _newId() {
    final rng = Random.secure();
    final randHex =
        List.generate(8, (_) => rng.nextInt(16).toRadixString(16)).join();
    return '${DateTime.now().millisecondsSinceEpoch}_$randHex';
  }

  @override
  void initState() {
    super.initState();
    _loadInitialProfile();
  }

  Future<void> _loadInitialProfile() async {
    final seq = ++_profileLoadSeq;
    await widget.controller.init();
    if (!mounted || seq != _profileLoadSeq) return;
    final list = widget.controller.profiles;
    if (list.isEmpty) return;
    final lastId = await widget.controller.loadLastProfileId();
    if (!mounted || seq != _profileLoadSeq) return;
    final target = list.firstWhere(
      (p) => p.id == lastId,
      orElse: () => list.first,
    );
    await _selectProfile(target);
  }

  Future<void> _selectProfile(ServerProfile p) async {
    final seq = ++_profileLoadSeq;
    String? savedSecret;
    try {
      savedSecret = await widget.controller.readRememberedSecret(p.id);
    } catch (e) {
      if (mounted && seq == _profileLoadSeq) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(friendlyAdminError(e))),
        );
      }
    }
    if (!mounted || seq != _profileLoadSeq) return;
    setState(() {
      _editingId = p.id;
      _nameCtrl.text = p.name;
      _hostCtrl.text = p.host;
      _portCtrl.text = '${p.port}';
      _userCtrl.text = p.username;
      _appDirCtrl.text = p.appDir;
      _serviceCtrl.text = p.serviceName;
      _authMode = p.authMode;
      _keyPathCtrl.text = p.privateKeyPath;
      _rememberSecret = p.rememberSecret;
      _secretCtrl.text = savedSecret ?? '';
      _errorText = null;
    });
  }

  void _resetNewForm() {
    _profileLoadSeq++;
    setState(() {
      _editingId = _newId();
      _nameCtrl.clear();
      _hostCtrl.clear();
      _portCtrl.text = '22';
      _userCtrl.text = 'root';
      _secretCtrl.clear();
      _keyPathCtrl.clear();
      _appDirCtrl.text = '/opt/chat';
      _serviceCtrl.text = 'chat';
      _authMode = SshAuthMode.password;
      _rememberSecret = true;
      _errorText = null;
    });
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _hostCtrl.dispose();
    _portCtrl.dispose();
    _userCtrl.dispose();
    _secretCtrl.dispose();
    _keyPathCtrl.dispose();
    _appDirCtrl.dispose();
    _serviceCtrl.dispose();
    super.dispose();
  }

  Future<void> _pickPrivateKey() async {
    final file = await openFile(
      acceptedTypeGroups: [
        XTypeGroup(label: context.l10n.connectPrivateKeyFilterLabel),
      ],
    );
    if (file != null && mounted) {
      setState(() => _keyPathCtrl.text = file.path);
    }
  }

  Future<bool> _confirmHostKey(HostKeyPromptInfo info) async {
    if (!mounted) return false;
    final cs = Theme.of(context).colorScheme;
    final approved = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        final l10n = ctx.l10n;
        return AlertDialog(
          title: Row(
            children: [
              Icon(
                info.isChanged
                    ? Icons.gpp_bad_outlined
                    : Icons.verified_user_outlined,
                color: info.isChanged ? cs.error : cs.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  info.isChanged
                      ? l10n.connectHostKeyChangedTitle
                      : l10n.connectHostKeyConfirmTitle,
                ),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  info.isChanged
                      ? l10n.connectHostKeyChangedBody(info.host, info.port)
                      : l10n.connectHostKeyFirstBody(info.host, info.port),
                ),
                const SizedBox(height: 12),
                Text(
                  l10n.connectHostKeyType(info.keyType),
                  style: Theme.of(ctx).textTheme.labelMedium,
                ),
                const SizedBox(height: 6),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: cs.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: SelectableText(
                    info.fingerprint,
                    style:
                        const TextStyle(fontFamily: 'Consolas', fontSize: 13),
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  info.fingerprint.startsWith('MD5:')
                      ? l10n.connectHostKeyVerifyMd5Hint
                      : l10n.connectHostKeyVerifySha256Hint,
                  style: Theme.of(ctx)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: cs.onSurfaceVariant),
                ),
                if (info.isChanged &&
                    (info.previousFingerprint != null ||
                        info.previousKeyType != null)) ...[
                  const SizedBox(height: 10),
                  Text(
                    l10n.connectHostKeyPreviousLabel,
                    style: Theme.of(ctx)
                        .textTheme
                        .labelMedium
                        ?.copyWith(color: cs.error),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    '${info.previousKeyType ?? ''} ${info.previousFingerprint ?? ''}'
                        .trim(),
                    style: TextStyle(
                      fontFamily: 'Consolas',
                      fontSize: 12,
                      color: cs.error,
                    ),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.connectHostKeyDisconnect),
            ),
            FilledButton(
              style: info.isChanged
                  ? FilledButton.styleFrom(
                      backgroundColor: cs.error,
                      foregroundColor: cs.onError,
                    )
                  : null,
              onPressed: () => Navigator.pop(ctx, true),
              child: Text(
                info.isChanged
                    ? l10n.connectHostKeyUpdateContinue
                    : l10n.connectHostKeyTrustConnect,
              ),
            ),
          ],
        );
      },
    );
    return approved == true;
  }

  Future<void> _submitConnect() async {
    final l10n = context.l10n;
    final host = _hostCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim()) ?? 0;
    final username = _userCtrl.text.trim();
    final appDir = _appDirCtrl.text.trim();
    final serviceName = _serviceCtrl.text.trim();

    if (host.isEmpty) {
      setState(() => _errorText = l10n.connectErrHostEmpty);
      return;
    }
    if (port < 1 || port > 65535) {
      setState(() => _errorText = l10n.connectErrPortRange);
      return;
    }
    if (username.isEmpty) {
      setState(() => _errorText = l10n.connectErrUsernameEmpty);
      return;
    }
    if (appDir.isEmpty || !appDir.startsWith('/')) {
      setState(() => _errorText = l10n.connectErrAppDirInvalid);
      return;
    }
    if (serviceName.isEmpty) {
      setState(() => _errorText = l10n.connectErrServiceEmpty);
      return;
    }

    final profile = ServerProfile(
      id: _editingId,
      name: _nameCtrl.text.trim(),
      host: host,
      port: port,
      username: username,
      appDir: appDir,
      serviceName: serviceName,
      authMode: _authMode,
      privateKeyPath: _keyPathCtrl.text.trim(),
      rememberSecret: _rememberSecret,
    );

    setState(() => _errorText = null);
    try {
      await widget.controller.connect(
        profile: profile,
        secret: _secretCtrl.text,
        onVerifyHostKey: _confirmHostKey,
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _errorText = friendlyAdminError(e));
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final profiles = widget.controller.profiles;
        final connecting = widget.controller.isConnecting;

        return Scaffold(
          body: Row(
            children: [
              // 左侧已保存服务器列表
              Material(
                color: cs.surfaceContainerLow,
                child: Container(
                  width: 280,
                  decoration: BoxDecoration(
                    border: Border(
                      right: BorderSide(color: cs.outlineVariant),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Padding(
                        padding: const EdgeInsets.fromLTRB(20, 22, 16, 12),
                        child: Row(
                          children: [
                            ClipRRect(
                              borderRadius: BorderRadius.circular(8),
                              child: Image.asset(
                                'assets/logo_dark.png',
                                width: 28,
                                height: 28,
                                fit: BoxFit.cover,
                                errorBuilder: (_, _, _) =>
                                    Icon(Icons.dns_rounded, color: cs.primary),
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Text(
                                l10n.connectSidebarBrand,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 14),
                        child: FilledButton.tonalIcon(
                          onPressed: connecting ? null : _resetNewForm,
                          icon: const Icon(Icons.add, size: 18),
                          label: Text(l10n.connectNewServer),
                        ),
                      ),
                      const SizedBox(height: 12),
                      const Divider(height: 1),
                      Expanded(
                        child: profiles.isEmpty
                            ? Center(
                                child: Padding(
                                  padding: const EdgeInsets.all(24),
                                  child: Text(
                                    l10n.connectEmptyProfiles,
                                    textAlign: TextAlign.center,
                                    style: TextStyle(
                                      color: cs.onSurfaceVariant,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              )
                            : ListView.builder(
                                padding:
                                    const EdgeInsets.symmetric(vertical: 8),
                                itemCount: profiles.length,
                                itemBuilder: (context, i) {
                                  final p = profiles[i];
                                  final selected = p.id == _editingId;
                                  return ListTile(
                                    selected: selected,
                                    selectedTileColor: cs.primaryContainer
                                        .withValues(alpha: 0.45),
                                    leading:
                                        const Icon(Icons.terminal_outlined),
                                    title: Text(
                                      p.displayTitle,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      '${p.username}@${p.host}:${p.port}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(fontSize: 12),
                                    ),
                                    trailing: IconButton(
                                      icon: const Icon(
                                        Icons.delete_outline,
                                        size: 18,
                                      ),
                                      tooltip: l10n.connectRemoveProfileTooltip,
                                      onPressed: connecting
                                          ? null
                                          : () async {
                                              final messenger =
                                                  ScaffoldMessenger.of(context);
                                              try {
                                                await widget.controller
                                                    .deleteProfile(p.id);
                                                if (!mounted) return;
                                                if (p.id == _editingId) {
                                                  _resetNewForm();
                                                }
                                              } catch (e) {
                                                if (!mounted) return;
                                                messenger.showSnackBar(
                                                  SnackBar(
                                                    content: Text(
                                                      friendlyAdminError(e),
                                                    ),
                                                  ),
                                                );
                                              }
                                            },
                                    ),
                                    onTap: connecting
                                        ? null
                                        : () => _selectProfile(p),
                                  );
                                },
                              ),
                      ),
                      const Divider(height: 1),
                      ListTile(
                        dense: true,
                        leading: const Icon(Icons.info_outline, size: 20),
                        title: Text(l10n.commonAbout),
                        subtitle: Text(
                          l10n.connectAboutSubtitle(kAdminAppVersion),
                          style: const TextStyle(fontSize: 12),
                        ),
                        trailing: const Icon(Icons.chevron_right, size: 18),
                        onTap: () => showAdminAboutDialog(context),
                      ),
                      Padding(
                        padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                        child: Text(
                          l10n.connectSidebarFooter,
                          style: TextStyle(
                            fontSize: 11,
                            color: cs.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              // 右侧连接表单（顶部含语言切换器）
              Expanded(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(20, 14, 20, 0),
                      child: Row(
                        children: const [
                          Spacer(),
                          LanguageSwitcherButton(),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Center(
                        child: SingleChildScrollView(
                          padding: const EdgeInsets.fromLTRB(32, 16, 32, 32),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 520),
                            child: Card(
                              elevation: 0,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                                side: BorderSide(color: cs.outlineVariant),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.all(28),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.stretch,
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Text(
                                      l10n.connectFormTitle,
                                      style: Theme.of(context)
                                          .textTheme
                                          .headlineSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      l10n.connectFormSubtitle,
                                      style:
                                          TextStyle(color: cs.onSurfaceVariant),
                                    ),
                                    const SizedBox(height: 22),
                                    TextField(
                                      controller: _nameCtrl,
                                      enabled: !connecting,
                                      decoration: InputDecoration(
                                        labelText: l10n.connectRemarkLabel,
                                        hintText: l10n.connectRemarkHint,
                                        prefixIcon:
                                            const Icon(Icons.label_outline),
                                        border: const OutlineInputBorder(),
                                      ),
                                    ),
                                    const SizedBox(height: 14),
                                    Row(
                                      children: [
                                        Expanded(
                                          flex: 3,
                                          child: TextField(
                                            controller: _hostCtrl,
                                            enabled: !connecting,
                                            decoration: InputDecoration(
                                              labelText: l10n.connectHostLabel,
                                              hintText: l10n.connectHostHint,
                                              prefixIcon:
                                                  const Icon(Icons.language),
                                              border:
                                                  const OutlineInputBorder(),
                                            ),
                                          ),
                                        ),
                                        const SizedBox(width: 12),
                                        Expanded(
                                          child: TextField(
                                            controller: _portCtrl,
                                            enabled: !connecting,
                                            keyboardType: TextInputType.number,
                                            inputFormatters: [
                                              FilteringTextInputFormatter
                                                  .digitsOnly,
                                            ],
                                            decoration: InputDecoration(
                                              labelText: l10n.connectPortLabel,
                                              border:
                                                  const OutlineInputBorder(),
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 14),
                                    TextField(
                                      controller: _userCtrl,
                                      enabled: !connecting,
                                      decoration: InputDecoration(
                                        labelText: l10n.connectUsernameLabel,
                                        hintText: 'root',
                                        prefixIcon:
                                            const Icon(Icons.person_outline),
                                        border: const OutlineInputBorder(),
                                      ),
                                    ),
                                    const SizedBox(height: 16),
                                    SegmentedButton<SshAuthMode>(
                                      segments: [
                                        ButtonSegment(
                                          value: SshAuthMode.password,
                                          icon: const Icon(
                                            Icons.password,
                                            size: 18,
                                          ),
                                          label: Text(l10n.connectAuthPassword),
                                        ),
                                        ButtonSegment(
                                          value: SshAuthMode.privateKey,
                                          icon: const Icon(
                                            Icons.key_outlined,
                                            size: 18,
                                          ),
                                          label:
                                              Text(l10n.connectAuthPrivateKey),
                                        ),
                                      ],
                                      selected: {_authMode},
                                      onSelectionChanged: connecting
                                          ? null
                                          : (s) => setState(() {
                                                _authMode = s.first;
                                                _errorText = null;
                                              }),
                                    ),
                                    const SizedBox(height: 14),
                                    if (_authMode ==
                                        SshAuthMode.privateKey) ...[
                                      Row(
                                        children: [
                                          Expanded(
                                            child: TextField(
                                              controller: _keyPathCtrl,
                                              enabled: !connecting,
                                              decoration: InputDecoration(
                                                labelText: l10n
                                                    .connectPrivateKeyPathLabel,
                                                hintText:
                                                    r'C:\Users\...\.ssh\id_ed25519',
                                                prefixIcon: const Icon(
                                                  Icons
                                                      .insert_drive_file_outlined,
                                                ),
                                                border:
                                                    const OutlineInputBorder(),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 10),
                                          OutlinedButton(
                                            onPressed: connecting
                                                ? null
                                                : _pickPrivateKey,
                                            child: Text(l10n.commonBrowse),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 14),
                                    ],
                                    TextField(
                                      controller: _secretCtrl,
                                      enabled: !connecting,
                                      obscureText: _obscureSecret,
                                      onSubmitted: (_) => _submitConnect(),
                                      decoration: InputDecoration(
                                        labelText:
                                            _authMode == SshAuthMode.password
                                                ? l10n.connectPasswordLabel
                                                : l10n.connectPassphraseLabel,
                                        prefixIcon:
                                            const Icon(Icons.lock_outline),
                                        border: const OutlineInputBorder(),
                                        suffixIcon: IconButton(
                                          tooltip: _obscureSecret
                                              ? l10n.commonShowContent
                                              : l10n.commonHideContent,
                                          icon: Icon(
                                            _obscureSecret
                                                ? Icons.visibility_off
                                                : Icons.visibility,
                                          ),
                                          onPressed: () => setState(
                                            () => _obscureSecret =
                                                !_obscureSecret,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(height: 8),
                                    Row(
                                      children: [
                                        Expanded(
                                          child: CheckboxListTile(
                                            contentPadding: EdgeInsets.zero,
                                            controlAffinity:
                                                ListTileControlAffinity.leading,
                                            dense: true,
                                            value: _rememberSecret,
                                            onChanged: connecting
                                                ? null
                                                : (v) => setState(
                                                      () => _rememberSecret =
                                                          v ?? false,
                                                    ),
                                            title: Text(
                                              l10n.connectRememberSecret,
                                            ),
                                          ),
                                        ),
                                        TextButton.icon(
                                          onPressed: () => setState(
                                            () =>
                                                _showAdvanced = !_showAdvanced,
                                          ),
                                          icon: Icon(
                                            _showAdvanced
                                                ? Icons.expand_less
                                                : Icons.expand_more,
                                            size: 18,
                                          ),
                                          label: Text(l10n.connectPathSettings),
                                        ),
                                      ],
                                    ),
                                    if (_showAdvanced) ...[
                                      const SizedBox(height: 8),
                                      Row(
                                        children: [
                                          Expanded(
                                            flex: 2,
                                            child: TextField(
                                              controller: _appDirCtrl,
                                              enabled: !connecting,
                                              decoration: InputDecoration(
                                                labelText:
                                                    l10n.connectAppDirLabel,
                                                border:
                                                    const OutlineInputBorder(),
                                                isDense: true,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 12),
                                          Expanded(
                                            child: TextField(
                                              controller: _serviceCtrl,
                                              enabled: !connecting,
                                              decoration: InputDecoration(
                                                labelText:
                                                    l10n.connectServiceNameLabel,
                                                border:
                                                    const OutlineInputBorder(),
                                                isDense: true,
                                              ),
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                    if (_errorText != null) ...[
                                      const SizedBox(height: 14),
                                      Container(
                                        padding: const EdgeInsets.all(12),
                                        decoration: BoxDecoration(
                                          color: cs.errorContainer,
                                          borderRadius:
                                              BorderRadius.circular(10),
                                        ),
                                        child: Row(
                                          children: [
                                            Icon(
                                              Icons.error_outline,
                                              size: 18,
                                              color: cs.onErrorContainer,
                                            ),
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                _errorText!,
                                                style: TextStyle(
                                                  color: cs.onErrorContainer,
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                      ),
                                    ],
                                    const SizedBox(height: 20),
                                    SizedBox(
                                      height: 46,
                                      child: FilledButton.icon(
                                        onPressed: connecting
                                            ? null
                                            : _submitConnect,
                                        icon: connecting
                                            ? const SizedBox(
                                                width: 18,
                                                height: 18,
                                                child:
                                                    CircularProgressIndicator(
                                                  strokeWidth: 2,
                                                ),
                                              )
                                            : const Icon(Icons.login),
                                        label: Text(
                                          connecting
                                              ? l10n.connectConnectingBtn
                                              : l10n.connectConnectBtn,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}
