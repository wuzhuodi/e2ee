import 'dart:math';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../app_info.dart';
import '../error_utils.dart';
import '../models.dart';
import '../ssh_admin_controller.dart';
import '../update_checker.dart';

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
      acceptedTypeGroups: const [
        XTypeGroup(label: 'SSH 私钥文件'),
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
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(
              info.isChanged ? Icons.gpp_bad_outlined : Icons.verified_user_outlined,
              color: info.isChanged ? cs.error : cs.primary,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                info.isChanged ? '警告：服务器 SSH 指纹已变化' : '确认服务器 SSH 主机指纹',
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
                    ? '服务器 ${info.host}:${info.port} 返回的主机密钥与上次记录不一致！除非你确认重装过服务器系统或更换过 SSH 密钥，否则可能存在中间人攻击风险。'
                    : '首次连接到 ${info.host}:${info.port}，请核对该服务器的 SSH 主机密钥指纹：',
              ),
              const SizedBox(height: 12),
              Text(
                '密钥类型：${info.keyType}',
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
                  style: const TextStyle(fontFamily: 'Consolas', fontSize: 13),
                ),
              ),
              const SizedBox(height: 6),
              Text(
                info.fingerprint.startsWith('MD5:')
                    ? '核对提示：可在服务器执行 ssh-keygen -E md5 -lf /etc/ssh/ssh_host_*.pub 核对该 MD5 指纹。'
                    : '核对提示：可在服务器执行 ssh-keygen -lf /etc/ssh/ssh_host_*.pub 核对该 SHA256 指纹。',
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
                  '此前保存的算法与指纹：',
                  style: Theme.of(ctx)
                      .textTheme
                      .labelMedium
                      ?.copyWith(color: cs.error),
                ),
                const SizedBox(height: 4),
                SelectableText(
                  '${info.previousKeyType ?? ''} ${info.previousFingerprint ?? ''}'.trim(),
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
            child: const Text('断开并取消'),
          ),
          FilledButton(
            style: info.isChanged
                ? FilledButton.styleFrom(
                    backgroundColor: cs.error,
                    foregroundColor: cs.onError,
                  )
                : null,
            onPressed: () => Navigator.pop(ctx, true),
            child: Text(info.isChanged ? '确认更新指纹并继续' : '信任并连接'),
          ),
        ],
      ),
    );
    return approved == true;
  }

  Future<void> _submitConnect() async {
    final host = _hostCtrl.text.trim();
    final port = int.tryParse(_portCtrl.text.trim()) ?? 0;
    final username = _userCtrl.text.trim();
    final appDir = _appDirCtrl.text.trim();
    final serviceName = _serviceCtrl.text.trim();

    if (host.isEmpty) {
      setState(() => _errorText = '请输入服务器 IP 或域名');
      return;
    }
    if (port < 1 || port > 65535) {
      setState(() => _errorText = 'SSH 端口需在 1 ~ 65535 之间');
      return;
    }
    if (username.isEmpty) {
      setState(() => _errorText = '请输入 SSH 登录用户名（如 root）');
      return;
    }
    if (appDir.isEmpty || !appDir.startsWith('/')) {
      setState(() => _errorText = '服务端部署目录需为绝对路径（默认 /opt/chat）');
      return;
    }
    if (serviceName.isEmpty) {
      setState(() => _errorText = '请输入 systemd 服务名称（默认 chat）');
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
                              'Qivern 服务器管理',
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
                        label: const Text('新建服务器连接'),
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
                                  '暂无已保存的服务器\n连接成功后将自动保存在此处',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    color: cs.onSurfaceVariant,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                            )
                          : ListView.builder(
                              padding: const EdgeInsets.symmetric(vertical: 8),
                              itemCount: profiles.length,
                              itemBuilder: (context, i) {
                                final p = profiles[i];
                                final selected = p.id == _editingId;
                                return ListTile(
                                  selected: selected,
                                  selectedTileColor:
                                      cs.primaryContainer.withValues(alpha: 0.45),
                                  leading: const Icon(Icons.terminal_outlined),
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
                                    tooltip: '移除保存的配置',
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
                      title: const Text('关于'),
                      subtitle: const Text(
                        'v$kAdminAppVersion · 检查更新',
                        style: TextStyle(fontSize: 12),
                      ),
                      trailing: const Icon(Icons.chevron_right, size: 18),
                      onTap: () => showAdminAboutDialog(context),
                    ),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(14, 4, 14, 14),
                      child: Text(
                        '通过加密 SSH 通道直连管理，无需暴露公网后台端口',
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

              // 右侧连接表单
              Expanded(
                child: Center(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(32),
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
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'SSH 远程连接配置',
                                style: Theme.of(context)
                                    .textTheme
                                    .headlineSmall
                                    ?.copyWith(fontWeight: FontWeight.w700),
                              ),
                              const SizedBox(height: 6),
                              Text(
                                '连接部署了 Qivern 聊天服务端的 Linux 服务器（Debian / Ubuntu）',
                                style: TextStyle(color: cs.onSurfaceVariant),
                              ),
                              const SizedBox(height: 22),
                              TextField(
                                controller: _nameCtrl,
                                enabled: !connecting,
                                decoration: const InputDecoration(
                                  labelText: '备注名称（可选）',
                                  hintText: '例如：主服务器',
                                  prefixIcon: Icon(Icons.label_outline),
                                  border: OutlineInputBorder(),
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
                                      decoration: const InputDecoration(
                                        labelText: '服务器 IP 或域名',
                                        hintText: '例如：203.0.113.10 或 chat.example.com',
                                        prefixIcon: Icon(Icons.language),
                                        border: OutlineInputBorder(),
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
                                        FilteringTextInputFormatter.digitsOnly,
                                      ],
                                      decoration: const InputDecoration(
                                        labelText: 'SSH 端口',
                                        border: OutlineInputBorder(),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 14),
                              TextField(
                                controller: _userCtrl,
                                enabled: !connecting,
                                decoration: const InputDecoration(
                                  labelText: 'SSH 用户名',
                                  hintText: 'root',
                                  prefixIcon: Icon(Icons.person_outline),
                                  border: OutlineInputBorder(),
                                ),
                              ),
                              const SizedBox(height: 16),
                              SegmentedButton<SshAuthMode>(
                                segments: const [
                                  ButtonSegment(
                                    value: SshAuthMode.password,
                                    icon: Icon(Icons.password, size: 18),
                                    label: Text('密码认证'),
                                  ),
                                  ButtonSegment(
                                    value: SshAuthMode.privateKey,
                                    icon: Icon(Icons.key_outlined, size: 18),
                                    label: Text('SSH 私钥文件'),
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
                              if (_authMode == SshAuthMode.privateKey) ...[
                                Row(
                                  children: [
                                    Expanded(
                                      child: TextField(
                                        controller: _keyPathCtrl,
                                        enabled: !connecting,
                                        decoration: const InputDecoration(
                                          labelText: '私钥文件路径（OpenSSH / PEM）',
                                          hintText: r'C:\Users\...\.ssh\id_ed25519',
                                          prefixIcon:
                                              Icon(Icons.insert_drive_file_outlined),
                                          border: OutlineInputBorder(),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    OutlinedButton(
                                      onPressed:
                                          connecting ? null : _pickPrivateKey,
                                      child: const Text('浏览…'),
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
                                  labelText: _authMode == SshAuthMode.password
                                      ? 'SSH 登录密码'
                                      : '私钥口令 Passphrase（无口令可留空）',
                                  prefixIcon: const Icon(Icons.lock_outline),
                                  border: const OutlineInputBorder(),
                                  suffixIcon: IconButton(
                                    tooltip:
                                        _obscureSecret ? '显示内容' : '隐藏内容',
                                    icon: Icon(
                                      _obscureSecret
                                          ? Icons.visibility_off
                                          : Icons.visibility,
                                    ),
                                    onPressed: () => setState(
                                      () => _obscureSecret = !_obscureSecret,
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
                                      title: const Text(
                                        '在 Windows 凭据管理器中安全记住密码',
                                      ),
                                    ),
                                  ),
                                  TextButton.icon(
                                    onPressed: () => setState(
                                      () => _showAdvanced = !_showAdvanced,
                                    ),
                                    icon: Icon(
                                      _showAdvanced
                                          ? Icons.expand_less
                                          : Icons.expand_more,
                                      size: 18,
                                    ),
                                    label: const Text('路径设置'),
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
                                        decoration: const InputDecoration(
                                          labelText: '服务端部署目录',
                                          border: OutlineInputBorder(),
                                          isDense: true,
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: TextField(
                                        controller: _serviceCtrl,
                                        enabled: !connecting,
                                        decoration: const InputDecoration(
                                          labelText: 'systemd 服务名',
                                          border: OutlineInputBorder(),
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
                                    borderRadius: BorderRadius.circular(10),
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
                                  onPressed:
                                      connecting ? null : _submitConnect,
                                  icon: connecting
                                      ? const SizedBox(
                                          width: 18,
                                          height: 18,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2,
                                          ),
                                        )
                                      : const Icon(Icons.login),
                                  label: Text(
                                    connecting ? '正在连接并加载数据…' : '连接服务器',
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
        );
      },
    );
  }
}
