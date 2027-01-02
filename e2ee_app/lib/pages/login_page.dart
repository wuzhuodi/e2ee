import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

import '../account_storage.dart';
import '../api.dart';
import '../app_info.dart';
import '../chat_client.dart';
import '../error_utils.dart';
import '../l10n/app_locale.dart';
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
  final _server = TextEditingController();
  bool _loading = false;
  bool _restoring = true;
  bool _obscurePassword = true;
  bool _autoLogin = true;
  static const _storage = FlutterSecureStorage();
  static const _recentKey = 'app_recent_servers';
  final List<String> _recent = [];
  String? _error;

  @override
  void initState() {
    super.initState();
    _server.addListener(_onServerChanged);
    _tryRestore();
  }

  Future<void> _rememberServer(String server) async {
    _recent.remove(server);
    _recent.insert(0, server);
    try {
      await _storage.write(
        key: _recentKey,
        value: jsonEncode(_recent.take(6).toList()),
      );
    } catch (_) {
      // 保存最近服务器历史失败不影响正常登录流程
    }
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
    try {
      final recent = await _storage.read(key: _recentKey);
      if (recent != null) {
        _recent.addAll((jsonDecode(recent) as List).whereType<String>());
      }
    } catch (_) {}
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
      setState(() => _error = context.l10n.loginErrEmptyServer);
      return;
    }
    final String normalizedServer;
    try {
      normalizedServer = Api.normalizeServerBaseUrl(server);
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
        normalizedServer,
        user,
        pwd,
        autoLogin: _autoLogin,
      );
      if (!mounted) return;
      await _rememberServer(saved.base);
      if (!mounted) return;
      _goToUnlock(saved, allowOffline: false);
    } catch (e) {
      debugPrint('登录失败: $e');
      if (!mounted) return;
      setState(
        () => _error = friendlyErrorMessage(
          e,
          fallback: context.l10n.loginErrFallback,
        ),
      );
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
    final tt = Theme.of(context).textTheme;
    final l10n = context.l10n;
    final currentLang = AppLocaleController.instance.language;
    InputDecoration field(
      String label,
      IconData icon, {
      String? hint,
      Widget? suffix,
    }) =>
        InputDecoration(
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
              cs.primaryContainer.withValues(alpha: 0.52),
              cs.surface,
              cs.secondaryContainer.withValues(alpha: 0.45),
            ],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Material(
                  color: cs.surface,
                  elevation: 8,
                  shadowColor: cs.shadow.withValues(alpha: 0.16),
                  shape: RoundedRectangleBorder(
                    side: BorderSide(
                      color: cs.outlineVariant.withValues(alpha: 0.6),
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
                            Text(
                              kAppName,
                              style: tt.headlineSmall?.copyWith(
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            const Spacer(),
                            PopupMenuButton<AppLanguage>(
                              tooltip: l10n.langSwitcherTooltip,
                              initialValue: currentLang,
                              onSelected: (lang) {
                                unawaited(
                                  AppLocaleController.instance
                                      .setLanguage(lang),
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
                                          lang == currentLang
                                              ? Icons.check
                                              : Icons.circle_outlined,
                                          size: 16,
                                          color: lang == currentLang
                                              ? cs.primary
                                              : Colors.transparent,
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
                          autocorrect: false,
                          keyboardType: TextInputType.url,
                          textInputAction: TextInputAction.next,
                          decoration: field(
                            l10n.loginServerLabel,
                            Icons.dns_outlined,
                            hint: l10n.loginServerHint,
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
                        if (_isInsecureRemoteHttp) ...[
                          const SizedBox(height: 8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: cs.tertiaryContainer,
                              borderRadius: BorderRadius.circular(10),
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
                                    l10n.loginInsecureHttpWarning,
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
                          onSubmitted: (_) {
                            if (!_loading) _login();
                          },
                        ),
                        const SizedBox(height: 4),
                        CheckboxListTile(
                          contentPadding: EdgeInsets.zero,
                          controlAffinity: ListTileControlAffinity.leading,
                          title: Text(l10n.loginAutoLoginTitle),
                          subtitle: Text(
                            _autoLogin
                                ? l10n.loginAutoLoginEnabledSubtitle
                                : l10n.loginAutoLoginDisabledSubtitle,
                            style: tt.bodySmall,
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
                        const SizedBox(height: 12),
                        if (_error != null) ...[
                          Text(
                            _error!,
                            style: tt.bodyMedium?.copyWith(color: cs.error),
                            textAlign: TextAlign.center,
                          ),
                          const SizedBox(height: 12),
                        ],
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
                      ],
                    ),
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
