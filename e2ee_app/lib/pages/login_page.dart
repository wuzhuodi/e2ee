import 'dart:async';

import 'package:flutter/material.dart';

import '../account_storage.dart';
import '../api.dart';
import '../app_info.dart';
import '../chat_client.dart';
import '../error_utils.dart';
import '../screen_security.dart';
import '../update_checker.dart';
import 'home_page.dart';
import 'unlock_page.dart';

class LoginPage extends StatefulWidget {
  const LoginPage({super.key});

  @override
  State<LoginPage> createState() => _LoginPageState();
}

class _LoginPageState extends State<LoginPage> {
  final _username = TextEditingController();
  final _password = TextEditingController();
  final _server = TextEditingController(text: 'http://127.0.0.1:8000');
  bool _loading = false;
  bool _restoring = true;
  bool _obscurePassword = true;
  bool _autoLogin = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _server.addListener(_onServerChanged);
    _tryRestore();
  }

  void _onServerChanged() {
    if (mounted) setState(() {});
  }

  /// 是否为公网明文 HTTP 地址（排除本机回环及 RFC1918/IPv6 本地私有地址，与 Api.validateServerBaseUrl 保持一致）。
  bool get _isInsecureRemoteHttp {
    final raw = _server.text.trim();
    if (!raw.toLowerCase().startsWith('http://')) return false;
    final uri = Uri.tryParse(raw);
    if (uri == null || uri.host.isEmpty) return false;
    return !Api.isLocalOrPrivateHost(uri.host);
  }

  /// 冷启动检查已保存的登录态：
  /// - 仅当上次勾选「自动登录」并落盘了 session_token 时，才以锁定态恢复会话并进入解锁页；
  /// - 若未勾选「自动登录」，token 从未落盘，冷启动必回到登录页（保留上次填写的服务器地址和用户名方便回填）。
  Future<void> _tryRestore() async {
    final autoLoginPref = await ChatClient.readAutoLoginPref();
    final hints = await ChatClient.readLastLoginHints();
    final saved = await ChatClient.readSavedSession();
    if (!mounted) return;

    if (saved != null) {
      final client = await ChatClient.createLocked(
        base: saved.base,
        username: saved.username,
        token: saved.token,
        autoLogin: saved.autoLogin,
      );
      if (!mounted) {
        client.dispose();
        return;
      }
      Navigator.pushReplacement(
        context,
        MaterialPageRoute(builder: (_) => HomePage(client: client)),
      );
    } else {
      if (hints.base != null && hints.base!.isNotEmpty) {
        _server.text = hints.base!;
      }
      if (hints.username != null && hints.username!.isNotEmpty) {
        _username.text = hints.username!;
      }
      setState(() {
        _autoLogin = autoLoginPref;
        _restoring = false;
      });
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        unawaited(
          UpdateChecker.checkOnStartupIfNeeded(
            context,
            canShowDialog: () => mounted && !_loading,
          ),
        );
      });
    }
  }

  void _goToUnlock(SavedSessionInfo sessionInfo, {required bool allowOffline}) {
    Navigator.pushReplacement(
      context,
      MaterialPageRoute(
        builder: (_) => UnlockPage(
          username: sessionInfo.username,
          serverBase: sessionInfo.base,
          storageId:
              accountStorageId(sessionInfo.base, sessionInfo.username),
          onBeforeResetLocalData: () async {
            final tempApi = Api(sessionInfo.base, sessionInfo.token);
            try {
              await tempApi.clearServerConversations();
            } finally {
              tempApi.close();
            }
          },
          onUnlocked: (unlockContext, vaultSession) async {
            try {
              final client = await ChatClient.openUnlocked(
                base: sessionInfo.base,
                username: sessionInfo.username,
                token: sessionInfo.token,
                vaultSession: vaultSession,
                allowOffline: allowOffline,
                autoLogin: sessionInfo.autoLogin,
              );
              if (!unlockContext.mounted) {
                client.dispose();
                return;
              }
              Navigator.of(unlockContext).pushAndRemoveUntil(
                MaterialPageRoute(builder: (_) => HomePage(client: client)),
                (route) => false,
              );
            } on ApiException catch (e) {
              if (e.isUnauthorized) {
                await ChatClient.clearSavedSession();
                if (!unlockContext.mounted) return;
                Navigator.of(unlockContext).pushAndRemoveUntil(
                  MaterialPageRoute(builder: (_) => const LoginPage()),
                  (route) => false,
                );
                return;
              }
              rethrow;
            }
          },
          onSwitchAccount: (unlockContext) async {
            // 先尽力吊销旧令牌（logout 已使用一次性客户端），再清理本地会话与原账号强制屏幕策略
            final tempApi = Api(sessionInfo.base, sessionInfo.token);
            unawaited(tempApi.logout().whenComplete(tempApi.close));
            await ScreenSecurity.clearServerPolicy();
            await ChatClient.clearSavedSession();
            if (!unlockContext.mounted) return;
            Navigator.of(unlockContext).pushAndRemoveUntil(
              MaterialPageRoute(builder: (_) => const LoginPage()),
              (route) => false,
            );
          },
        ),
      ),
    );
  }

  @override
  void dispose() {
    _server.removeListener(_onServerChanged);
    _username.dispose();
    _password.dispose();
    _server.dispose();
    super.dispose();
  }

  Future<void> _login() async {
    if (_loading) return;
    final server = _server.text.trim();
    final user = _username.text.trim();
    final pwd = _password.text;
    if (server.isEmpty) {
      setState(() => _error = '请输入服务器地址');
      return;
    }
    final uri = Uri.tryParse(server);
    if (uri == null ||
        !(uri.scheme == 'http' || uri.scheme == 'https') ||
        uri.host.isEmpty) {
      setState(() => _error = '服务器地址格式不正确，请以 http:// 或 https:// 开头');
      return;
    }
    if (user.isEmpty) {
      setState(() => _error = '请输入用户名');
      return;
    }
    if (pwd.isEmpty) {
      setState(() => _error = '请输入密码');
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final saved = await ChatClient.authenticateAndSave(
        server,
        user,
        pwd,
        autoLogin: _autoLogin,
      );
      if (!mounted) return;
      _goToUnlock(saved, allowOffline: false);
    } catch (e) {
      debugPrint('登录失败: $e');
      if (!mounted) return;
      setState(() => _error = friendlyErrorMessage(e, fallback: '登录失败，请稍后重试'));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_restoring) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    final cs = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(title: const Text(kAppName)),
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 400),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  controller: _server,
                  keyboardType: TextInputType.url,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: '服务器地址',
                    hintText: 'https://chat.example.com',
                    border: OutlineInputBorder(),
                  ),
                ),
                if (_isInsecureRemoteHttp) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: cs.tertiaryContainer,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 18,
                          color: cs.onTertiaryContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            '当前使用明文 HTTP 连接非本机服务器，登录凭据可能被网络嗅探；公网部署请务必使用 HTTPS。',
                            style: TextStyle(
                              fontSize: 12,
                              color: cs.onTertiaryContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _username,
                  textInputAction: TextInputAction.next,
                  decoration: const InputDecoration(
                    labelText: '用户名',
                    border: OutlineInputBorder(),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _password,
                  obscureText: _obscurePassword,
                  textInputAction: TextInputAction.done,
                  decoration: InputDecoration(
                    labelText: '密码',
                    border: const OutlineInputBorder(),
                    suffixIcon: IconButton(
                      tooltip: _obscurePassword ? '显示密码' : '隐藏密码',
                      icon: Icon(
                        _obscurePassword
                            ? Icons.visibility_off
                            : Icons.visibility,
                      ),
                      onPressed: () =>
                          setState(() => _obscurePassword = !_obscurePassword),
                    ),
                  ),
                  onSubmitted: (_) {
                    if (!_loading) _login();
                  },
                ),
                const SizedBox(height: 4),
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  controlAffinity: ListTileControlAffinity.leading,
                  title: const Text('自动登录'),
                  subtitle: Text(
                    _autoLogin
                        ? '清后台重启后自动恢复会话并进入解锁页'
                        : '令牌不落盘，清后台或退出后立即退出登录（保留本地加密记录）',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  value: _autoLogin,
                  onChanged: _loading
                      ? null
                      : (v) {
                          final next = v ?? true;
                          setState(() => _autoLogin = next);
                          unawaited(ChatClient.saveAutoLoginPref(next));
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
                  onPressed: _loading ? null : _login,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(double.infinity, 48),
                  ),
                  child: _loading
                      ? const SizedBox(
                          height: 20,
                          width: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Text('登录'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
