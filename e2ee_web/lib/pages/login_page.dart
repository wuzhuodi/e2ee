import 'dart:async';

import 'dart:convert';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../account_storage.dart';
import '../api.dart';
import '../app_info.dart';
import '../chat_client.dart';
import '../error_utils.dart';
import '../l10n/app_locale.dart';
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
  final _server = TextEditingController();
  bool _loading = false;
  bool _restoring = true;
  bool _obscurePassword = true;
  bool _autoLogin = false;
  static const _storage = FlutterSecureStorage();
  static const _recentKey = 'web_recent_servers';
  final List<String> _recent = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _tryRestore();
  }

  Future<void> _remember(String server) async {
    _recent.remove(server);
    _recent.insert(0, server);
    try {
      await _storage.write(
        key: _recentKey,
        value: jsonEncode(_recent.take(6).toList()),
      );
    } catch (_) {
      // Failing to save a shortcut must not invalidate a successful login.
    }
  }

  /// 冷启动检查已保存的登录态：
  /// - 仅当上次勾选「自动登录」并落盘了 session_token 时，才以锁定态恢复会话并进入解锁页；
  /// - 若未勾选「自动登录」，token 从未落盘，冷启动必回到登录页（保留上次填写的服务器地址和用户名方便回填）。
  Future<void> _tryRestore() async {
    try {
      await _restoreSession();
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _restoring = false;
        _error = context.l10n.loginErrReadStorage;
      });
    }
  }

  Future<void> _restoreSession() async {
    final autoLoginPref = await ChatClient.readAutoLoginPref();
    final recent = await _storage.read(key: _recentKey);
    if (recent != null) {
      _recent.addAll((jsonDecode(recent) as List).whereType<String>());
    }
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
          storageId: accountStorageId(sessionInfo.base, sessionInfo.username),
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
      setState(() => _error = context.l10n.loginErrEmptyServer);
      return;
    }
    try {
      Api.serverBase(server);
    } on FormatException catch (e) {
      setState(() => _error = e.message);
      return;
    }
    if (user.isEmpty) {
      setState(() => _error = context.l10n.loginErrEmptyUsername);
      return;
    }
    if (pwd.isEmpty) {
      setState(() => _error = context.l10n.loginErrEmptyPassword);
      return;
    }

    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final saved = await ChatClient.authenticateAndSave(
        Api.serverBase(server),
        user,
        pwd,
        autoLogin: _autoLogin,
      );
      if (!mounted) return;
      await _remember(saved.base);
      if (mounted) _goToUnlock(saved, allowOffline: false);
    } catch (e) {
      debugPrint('登录失败: $e');
      if (!mounted) return;
      setState(
        () => _error = friendlyErrorMessage(
          e,
          fallback: context.l10n.loginErrFailed,
        ),
      );
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final tt = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final currentLang = AppLocaleController.instance.language;
    if (_restoring) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    InputDecoration field(
      String label,
      IconData icon, {
      String? hint,
      Widget? suffix,
    }) => InputDecoration(
      labelText: label,
      hintText: hint,
      prefixIcon: Icon(icon, size: 21),
      suffixIcon: suffix,
      border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
    );
    return Scaffold(
      body: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              cs.primaryContainer.withValues(alpha: .52),
              cs.surface,
              cs.secondaryContainer.withValues(alpha: .45),
            ],
          ),
        ),
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Material(
                color: cs.surface,
                elevation: 8,
                shadowColor: cs.shadow.withValues(alpha: .16),
                shape: RoundedRectangleBorder(
                  side: BorderSide(
                    color: cs.outlineVariant.withValues(alpha: .6),
                  ),
                  borderRadius: BorderRadius.circular(24),
                ),
                child: Padding(
                  padding: EdgeInsets.all(
                    MediaQuery.sizeOf(context).width < 450 ? 22 : 36,
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        children: [
                          ClipRRect(
                            borderRadius: BorderRadius.circular(14),
                            child: Image.asset(
                              Theme.of(context).brightness == Brightness.dark
                                  ? 'assets/logo_dark.png'
                                  : 'assets/logo_light.png',
                              width: 44,
                              height: 44,
                              fit: BoxFit.cover,
                              errorBuilder: (_, _, _) => Container(
                                width: 44,
                                height: 44,
                                decoration: BoxDecoration(
                                  color: cs.primary,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Icon(
                                  Icons.forum_rounded,
                                  color: cs.onPrimary,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Text(
                              kAppName,
                              style: tt.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                          PopupMenuButton<AppLanguage>(
                            tooltip: l10n.langSwitchTooltip,
                            initialValue: currentLang,
                            onSelected: (lang) async {
                              await AppLocaleController.instance.setLanguage(
                                lang,
                              );
                            },
                            itemBuilder: (_) => [
                              for (final lang in AppLanguage.values)
                                PopupMenuItem<AppLanguage>(
                                  value: lang,
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Icon(
                                        currentLang == lang
                                            ? Icons.check
                                            : Icons.radio_button_unchecked,
                                        size: 18,
                                        color: currentLang == lang
                                            ? cs.primary
                                            : cs.outline,
                                      ),
                                      const SizedBox(width: 8),
                                      Text(lang.nativeName),
                                    ],
                                  ),
                                ),
                            ],
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.language,
                                    size: 18,
                                    color: cs.onSurfaceVariant,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    currentLang == AppLanguage.zh
                                        ? l10n.langShortZh
                                        : l10n.langShortEn,
                                    style: tt.labelMedium?.copyWith(
                                      color: cs.onSurfaceVariant,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 22),
                      Text(
                        l10n.loginHeading,
                        style: tt.titleLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        l10n.loginSubheading,
                        style: tt.bodyMedium?.copyWith(
                          color: cs.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 24),
                      TextField(
                        controller: _server,
                        enabled: !_loading,
                        onChanged: (_) {
                          if (_password.text.isNotEmpty) _password.clear();
                        },
                        autocorrect: false,
                        keyboardType: TextInputType.url,
                        textInputAction: TextInputAction.next,
                        decoration: field(
                          l10n.loginServerLabel,
                          Icons.dns_outlined,
                          hint: 'chat.example.com',
                          suffix: _recent.isEmpty
                              ? null
                              : PopupMenuButton<String>(
                                  tooltip: l10n.loginRecentServersTooltip,
                                  icon: const Icon(Icons.history),
                                  onSelected: (base) {
                                    _server.text = base;
                                    _username.clear();
                                    _password.clear();
                                  },
                                  itemBuilder: (_) => [
                                    for (final base in _recent)
                                      PopupMenuItem(
                                        value: base,
                                        child: Text(base),
                                      ),
                                  ],
                                ),
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _username,
                        enabled: !_loading,
                        autocorrect: false,
                        textInputAction: TextInputAction.next,
                        decoration: field(
                          l10n.loginUsernameLabel,
                          Icons.person_outline,
                        ),
                      ),
                      const SizedBox(height: 16),
                      TextField(
                        controller: _password,
                        enabled: !_loading,
                        obscureText: _obscurePassword,
                        autocorrect: false,
                        enableSuggestions: false,
                        textInputAction: TextInputAction.done,
                        decoration: field(
                          l10n.loginPasswordLabel,
                          Icons.lock_outline,
                          suffix: IconButton(
                            tooltip: _obscurePassword
                                ? l10n.commonShowPassword
                                : l10n.commonHidePassword,
                            icon: Icon(
                              _obscurePassword
                                  ? Icons.visibility_off_outlined
                                  : Icons.visibility_outlined,
                            ),
                            onPressed: () => setState(
                              () => _obscurePassword = !_obscurePassword,
                            ),
                          ),
                        ),
                        onSubmitted: (_) => _login(),
                      ),
                      const SizedBox(height: 4),
                      CheckboxListTile(
                        contentPadding: EdgeInsets.zero,
                        controlAffinity: ListTileControlAffinity.leading,
                        title: Text(
                          l10n.loginAutoLoginLabel,
                          style: tt.bodyMedium,
                        ),
                        value: _autoLogin,
                        onChanged: _loading
                            ? null
                            : (v) => setState(() => _autoLogin = v ?? false),
                      ),
                      if (_error != null) ...[
                        Text(
                          _error!,
                          style: tt.bodyMedium?.copyWith(color: cs.error),
                        ),
                        const SizedBox(height: 12),
                      ],
                      const SizedBox(height: 4),
                      FilledButton(
                        onPressed: _loading ? null : _login,
                        style: FilledButton.styleFrom(
                          minimumSize: const Size.fromHeight(48),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: _loading
                            ? SizedBox.square(
                                dimension: 20,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                  color: cs.onPrimary,
                                ),
                              )
                            : Text(l10n.loginButton),
                      ),
                      const SizedBox(height: 18),
                      Text(
                        l10n.loginBrowserStorageNotice,
                        textAlign: TextAlign.center,
                        style: tt.bodySmall?.copyWith(
                          color: cs.onSurfaceVariant,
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
    );
  }
}
