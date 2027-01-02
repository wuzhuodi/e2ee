import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_info.dart';
import 'error_utils.dart';
import 'l10n/app_locale.dart';

/// 检查更新专用友好异常。
class UpdateCheckException implements Exception {
  const UpdateCheckException(this.message);

  final String message;

  @override
  String toString() => message;
}

/// GitHub 最新正式版（Latest Release）信息。
class ReleaseUpdateInfo {
  const ReleaseUpdateInfo({
    required this.tagName,
    required this.normalizedVersion,
    required this.title,
    required this.body,
    required this.htmlUrl,
    this.publishedAt,
  });

  final String tagName;
  final String normalizedVersion;
  final String title;
  final String body;
  final String htmlUrl;
  final String? publishedAt;

  String? get publishedDateLabel {
    final raw = publishedAt?.trim();
    if (raw == null || raw.isEmpty) return null;
    final dt = DateTime.tryParse(raw);
    if (dt == null) return null;
    final local = dt.toLocal();
    final m = local.month.toString().padLeft(2, '0');
    final d = local.day.toString().padLeft(2, '0');
    return '${local.year}-$m-$d';
  }
}

/// 单次更新检查结果。
class UpdateCheckResult {
  const UpdateCheckResult({
    required this.currentVersion,
    required this.hasUpdate,
    this.latestRelease,
  });

  final String currentVersion;
  final bool hasUpdate;
  final ReleaseUpdateInfo? latestRelease;
}

/// GitHub Latest 正式版更新检查服务（严格排除 Draft 草稿与 Pre-release）。
class UpdateChecker {
  UpdateChecker._();

  static const String _autoCheckPrefKey = 'admin_check_update_on_startup';
  static const Duration defaultTimeout = Duration(seconds: 10);

  static bool _checkedThisLaunch = false;

  @visibleForTesting
  static void debugResetStartupCheck() {
    _checkedThisLaunch = false;
  }

  static Uri latestReleaseUri([String repo = kGitHubRepo]) =>
      Uri.parse('https://api.github.com/repos/$repo/releases/latest');

  static Uri webLatestReleaseUri([String repo = kGitHubRepo]) =>
      Uri.parse('https://github.com/$repo/releases/latest');

  static Uri releasesAtomUri([String repo = kGitHubRepo]) =>
      Uri.parse('https://github.com/$repo/releases.atom');

  static String fallbackReleasesUrl([String repo = kGitHubRepo]) =>
      'https://github.com/$repo/releases/latest';

  static Future<bool> readAutoCheckEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoCheckPrefKey) ?? false;
  }

  static Future<void> setAutoCheckEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoCheckPrefKey, enabled);
  }

  static List<int> parseVersionParts(String raw) {
    var s = raw.trim();
    if (s.startsWith('v') || s.startsWith('V')) {
      s = s.substring(1).trim();
    }
    final plusIdx = s.indexOf('+');
    if (plusIdx >= 0) s = s.substring(0, plusIdx);
    final dashIdx = s.indexOf('-');
    if (dashIdx >= 0) s = s.substring(0, dashIdx);
    s = s.trim();
    if (s.isEmpty) return const [];

    final parts = s.split('.');
    final parsed = <int>[];
    for (final part in parts) {
      final val = int.tryParse(part.trim());
      if (val == null || val < 0) return const [];
      parsed.add(val);
    }
    return parsed;
  }

  static String normalizeVersionString(String raw) {
    final parts = parseVersionParts(raw);
    if (parts.isEmpty) return raw.trim();
    return parts.join('.');
  }

  static List<String>? _parsePrereleaseParts(String raw) {
    var s = raw.trim();
    if (s.startsWith('v') || s.startsWith('V')) {
      s = s.substring(1).trim();
    }
    final plusIdx = s.indexOf('+');
    if (plusIdx >= 0) s = s.substring(0, plusIdx);
    final dashIdx = s.indexOf('-');
    if (dashIdx < 0) return null;
    final pre = s.substring(dashIdx + 1).trim();
    if (pre.isEmpty) return null;
    return pre.split('.').map((e) => e.trim()).where((e) => e.isNotEmpty).toList();
  }

  static int compareVersions(String a, String b) {
    final pa = parseVersionParts(a);
    final pb = parseVersionParts(b);
    if (pa.isEmpty || pb.isEmpty) return 0;
    final len = max(pa.length, pb.length);
    for (var i = 0; i < len; i++) {
      final va = i < pa.length ? pa[i] : 0;
      final vb = i < pb.length ? pb[i] : 0;
      if (va > vb) return 1;
      if (va < vb) return -1;
    }
    final preA = _parsePrereleaseParts(a);
    final preB = _parsePrereleaseParts(b);
    if (preA == null && preB == null) return 0;
    if (preA == null) return 1;
    if (preB == null) return -1;
    final preLen = min(preA.length, preB.length);
    for (var i = 0; i < preLen; i++) {
      final sa = preA[i];
      final sb = preB[i];
      if (sa == sb) continue;
      final na = int.tryParse(sa);
      final nb = int.tryParse(sb);
      if (na != null && nb != null) return na > nb ? 1 : -1;
      if (na != null) return -1;
      if (nb != null) return 1;
      return sa.compareTo(sb) > 0 ? 1 : -1;
    }
    if (preA.length == preB.length) return 0;
    return preA.length > preB.length ? 1 : -1;
  }

  static bool _isTrustedGitHubReleaseUrl(String rawUrl, String repo) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return false;
    if (uri.scheme.toLowerCase() != 'https') return false;
    if (uri.host.toLowerCase() != 'github.com') return false;
    final expectedPrefix = '/${repo.toLowerCase()}/releases';
    final path = uri.path.toLowerCase();
    return path == expectedPrefix || path.startsWith('$expectedPrefix/');
  }

  static Future<UpdateCheckResult> checkLatestRelease({
    String currentVersion = kAdminAppVersion,
    String repo = kGitHubRepo,
    http.Client? httpClient,
    Duration timeout = defaultTimeout,
  }) async {
    final ownsClient = httpClient == null;
    final client = httpClient ?? http.Client();
    try {
      final resp = await client
          .get(
            latestReleaseUri(repo),
            headers: {
              'Accept': 'application/vnd.github+json',
              'X-GitHub-Api-Version': '2022-11-28',
              'User-Agent': 'Qivern-Server-Admin/$currentVersion',
            },
          )
          .timeout(timeout);

      if (resp.statusCode == 404) {
        return UpdateCheckResult(
          currentVersion: currentVersion,
          hasUpdate: false,
        );
      }
      if (resp.statusCode == 403 || resp.statusCode == 429) {
        return await _checkLatestViaWebFallback(
          client: client,
          currentVersion: currentVersion,
          repo: repo,
          timeout: timeout,
        );
      }
      if (resp.statusCode >= 500) {
        throw UpdateCheckException(appL10n.updateGitHubUnavailable);
      }
      if (resp.statusCode != 200) {
        throw UpdateCheckException(appL10n.updateFetchFailed);
      }

      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        throw UpdateCheckException(appL10n.updateFormatError);
      }

      if (decoded['draft'] == true || decoded['prerelease'] == true) {
        return UpdateCheckResult(
          currentVersion: currentVersion,
          hasUpdate: false,
        );
      }

      final tagName = (decoded['tag_name'] as String? ?? '').trim();
      final parts = parseVersionParts(tagName);
      if (tagName.isEmpty || parts.isEmpty) {
        return UpdateCheckResult(
          currentVersion: currentVersion,
          hasUpdate: false,
        );
      }

      final normalized = parts.join('.');
      final rawUrl = (decoded['html_url'] as String? ?? '').trim();
      final safeUrl = _isTrustedGitHubReleaseUrl(rawUrl, repo)
          ? rawUrl
          : fallbackReleasesUrl(repo);
      final rawName = (decoded['name'] as String? ?? '').trim();
      final rawBody = (decoded['body'] as String? ?? '').trim();

      final info = ReleaseUpdateInfo(
        tagName: tagName,
        normalizedVersion: normalized,
        title: rawName.isNotEmpty ? rawName : 'v$normalized',
        body: rawBody,
        htmlUrl: safeUrl,
        publishedAt: decoded['published_at'] as String?,
      );

      final hasNewer = compareVersions(tagName, currentVersion) > 0;
      return UpdateCheckResult(
        currentVersion: currentVersion,
        hasUpdate: hasNewer,
        latestRelease: info,
      );
    } on UpdateCheckException {
      rethrow;
    } on TimeoutException {
      throw UpdateCheckException(appL10n.updateTimeout);
    } on HandshakeException {
      throw UpdateCheckException(appL10n.updateTlsFailed);
    } on TlsException {
      throw UpdateCheckException(appL10n.updateTlsFailed);
    } on SocketException {
      throw UpdateCheckException(appL10n.updateNetworkFailed);
    } on http.ClientException {
      throw UpdateCheckException(appL10n.updateNetworkFailed);
    } on FormatException {
      throw UpdateCheckException(appL10n.updateParseFailed);
    } catch (_) {
      throw UpdateCheckException(appL10n.updateCheckFailed);
    } finally {
      if (ownsClient) {
        client.close();
      }
    }
  }

  static Future<UpdateCheckResult> _checkLatestViaWebFallback({
    required http.Client client,
    required String currentVersion,
    required String repo,
    required Duration timeout,
  }) async {
    final req = http.Request('GET', webLatestReleaseUri(repo))
      ..followRedirects = false
      ..headers.addAll({
        'Accept': 'application/json',
        'User-Agent': 'Qivern-Server-Admin/$currentVersion',
      });
    final streamed = await client.send(req).timeout(timeout);
    final webResp = await http.Response.fromStream(streamed).timeout(timeout);

    if (webResp.statusCode == 404) {
      return UpdateCheckResult(
        currentVersion: currentVersion,
        hasUpdate: false,
      );
    }
    if (webResp.statusCode == 429) {
      throw UpdateCheckException(appL10n.updateRateLimited);
    }

    String tagName = '';
    if (webResp.statusCode >= 300 && webResp.statusCode < 400) {
      // M-11: IOClient 跟随重定向后不会更新 response.request.url，禁用自动重定向后直接解析 Location 头
      final loc = webResp.headers['location']?.trim() ?? '';
      if (loc.isNotEmpty) {
        final targetUri = webLatestReleaseUri(repo).resolve(loc);
        if (targetUri.scheme.toLowerCase() == 'https' &&
            targetUri.host.toLowerCase() == 'github.com') {
          final finalPath = targetUri.path;
          final expectedPrefix = '/${repo.toLowerCase()}/releases/tag/';
          if (finalPath.toLowerCase().startsWith(expectedPrefix)) {
            final rest =
                finalPath.substring(expectedPrefix.length).split('/').first;
            tagName = Uri.decodeComponent(rest).trim();
          }
        }
      }
    } else if (webResp.statusCode == 200) {
      final bodyText =
          utf8.decode(webResp.bodyBytes, allowMalformed: true).trim();
      if (bodyText.startsWith('{')) {
        try {
          final j = jsonDecode(bodyText);
          if (j is Map<String, dynamic>) {
            if (j['draft'] == true || j['prerelease'] == true) {
              return UpdateCheckResult(
                currentVersion: currentVersion,
                hasUpdate: false,
              );
            }
            tagName = (j['tag_name'] as String? ?? '').trim();
          }
        } catch (_) {}
      }

      if (tagName.isEmpty) {
        final finalUri = webResp.request?.url;
        if (finalUri != null &&
            finalUri.scheme.toLowerCase() == 'https' &&
            finalUri.host.toLowerCase() == 'github.com') {
          final finalPath = finalUri.path;
          final expectedPrefix = '/${repo.toLowerCase()}/releases/tag/';
          if (finalPath.toLowerCase().startsWith(expectedPrefix)) {
            final rest =
                finalPath.substring(expectedPrefix.length).split('/').first;
            tagName = Uri.decodeComponent(rest).trim();
          }
        }
      }
    } else {
      throw UpdateCheckException(appL10n.updateFetchFailed);
    }

    final parts = parseVersionParts(tagName);
    if (tagName.isEmpty || parts.isEmpty) {
      return UpdateCheckResult(
        currentVersion: currentVersion,
        hasUpdate: false,
      );
    }

    final normalized = parts.join('.');
    final hasNewer = compareVersions(tagName, currentVersion) > 0;
    final tagUrl =
        'https://github.com/$repo/releases/tag/${Uri.encodeComponent(tagName)}';

    String title = 'v$normalized';
    String notes = '';
    String? publishedAt;

    if (hasNewer) {
      try {
        final atomResp = await client
            .get(
              releasesAtomUri(repo),
              headers: {'User-Agent': 'Qivern-Server-Admin/$currentVersion'},
            )
            .timeout(const Duration(seconds: 6));
        if (atomResp.statusCode == 200) {
          final parsedAtom = _extractAtomEntryForTag(
            utf8.decode(atomResp.bodyBytes, allowMalformed: true),
            tagName,
          );
          if (parsedAtom != null) {
            if (parsedAtom.title.isNotEmpty) title = parsedAtom.title;
            notes = parsedAtom.body;
            publishedAt = parsedAtom.publishedAt;
          }
        }
      } catch (_) {}
    }

    return UpdateCheckResult(
      currentVersion: currentVersion,
      hasUpdate: hasNewer,
      latestRelease: ReleaseUpdateInfo(
        tagName: tagName,
        normalizedVersion: normalized,
        title: title,
        body: notes,
        htmlUrl: tagUrl,
        publishedAt: publishedAt,
      ),
    );
  }

  static ({String title, String body, String? publishedAt})?
      _extractAtomEntryForTag(String atomXml, String targetTag) {
    final entryRegex = RegExp(r'<entry>([\s\S]*?)</entry>');
    final escapedTag = RegExp.escape(targetTag);
    final linkRegex = RegExp('/releases/tag/$escapedTag(?:["\'/?#]|\\s|\$)');

    for (final m in entryRegex.allMatches(atomXml)) {
      final block = m.group(1) ?? '';
      if (!linkRegex.hasMatch(block)) continue;

      final titleMatch = RegExp(r'<title>([\s\S]*?)</title>').firstMatch(block);
      final updatedMatch =
          RegExp(r'<updated>([\s\S]*?)</updated>').firstMatch(block);
      final contentMatch =
          RegExp(r'<content[^>]*>([\s\S]*?)</content>').firstMatch(block);

      final title = _unescapeXml(titleMatch?.group(1)?.trim() ?? '');
      final updated = updatedMatch?.group(1)?.trim();
      final rawContent = _unescapeXml(contentMatch?.group(1) ?? '');
      final plainBody = _htmlToReadableText(rawContent);
      return (title: title, body: plainBody, publishedAt: updated);
    }
    return null;
  }

  static String _unescapeXml(String input) {
    return input
        .replaceAll('&lt;', '<')
        .replaceAll('&gt;', '>')
        .replaceAll('&quot;', '"')
        .replaceAll('&#39;', "'")
        .replaceAll('&apos;', "'")
        .replaceAll('&amp;', '&');
  }

  static String _htmlToReadableText(String html) {
    if (html.trim().isEmpty) return '';
    var s = html
        .replaceAll(RegExp(r'<br\s*/?>', caseSensitive: false), '\n')
        .replaceAll(RegExp(r'<li[^>]*>', caseSensitive: false), '• ')
        .replaceAll(
          RegExp(r'</(p|div|li|h[1-6]|ul|ol|tr)>', caseSensitive: false),
          '\n',
        )
        .replaceAll(RegExp(r'<[^>]+>'), '');
    s = _unescapeXml(s);
    final lines = s.split('\n').map((line) => line.trimRight()).toList();
    return lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  static Future<void> checkOnStartupIfNeeded(
    GlobalKey<NavigatorState> navigatorKey, {
    http.Client? httpClient,
  }) async {
    if (_checkedThisLaunch) return;
    _checkedThisLaunch = true;

    final enabled = await readAutoCheckEnabled();
    if (!enabled) return;

    try {
      final result = await checkLatestRelease(httpClient: httpClient);
      if (!result.hasUpdate || result.latestRelease == null) return;
      final ctx = navigatorKey.currentContext;
      if (ctx == null || !ctx.mounted) return;
      await showUpdateDialog(ctx, result.latestRelease!);
    } catch (e) {
      debugPrint('启动时自动检查更新静默忽略: $e');
    }
  }

  static Future<void> showUpdateDialog(
    BuildContext context,
    ReleaseUpdateInfo info, {
    String currentVersion = kAdminAppVersion,
  }) async {
    final cs = Theme.of(context).colorScheme;
    final dateLabel = info.publishedDateLabel;
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final l10n = ctx.l10n;
        final compareText = dateLabel != null
            ? l10n.updateVersionCompareWithDate(
                currentVersion,
                info.normalizedVersion,
                dateLabel,
              )
            : l10n.updateVersionCompare(
                currentVersion,
                info.normalizedVersion,
              );
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.system_update_alt, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(l10n.updateNewVersionTitle(info.normalizedVersion)),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 480, maxHeight: 380),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  compareText,
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        color: cs.onSurfaceVariant,
                      ),
                ),
                const SizedBox(height: 12),
                Flexible(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: cs.surfaceContainerHighest.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        info.body.isNotEmpty
                            ? info.body
                            : l10n.updateDefaultReleaseNotes,
                        style: const TextStyle(fontSize: 13, height: 1.45),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.commonLater),
            ),
            TextButton(
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: info.htmlUrl));
                if (!ctx.mounted) return;
                Navigator.pop(ctx);
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text(context.l10n.updateLinkCopied)),
                  );
                }
              },
              child: Text(l10n.updateCopyLink),
            ),
            FilledButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                await openReleaseUrl(context, info.htmlUrl);
              },
              icon: const Icon(Icons.open_in_new, size: 18),
              label: Text(l10n.updateGoDownload),
            ),
          ],
        );
      },
    );
  }

  static Future<void> openReleaseUrl(
    BuildContext context,
    String url, {
    String repo = kGitHubRepo,
  }) async {
    if (!_isTrustedGitHubReleaseUrl(url, repo)) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.updateUntrustedUrlBlocked)),
      );
      return;
    }
    final uri = Uri.tryParse(url.trim());
    if (uri != null) {
      try {
        final ok = await launchUrl(
          uri,
          mode: LaunchMode.externalApplication,
        );
        if (ok) return;
      } catch (e) {
        debugPrint('打开外部浏览器失败: $e');
      }
    }
    await Clipboard.setData(ClipboardData(text: url));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(context.l10n.updateBrowserFallbackCopied)),
    );
  }
}

enum _UpdatePanelStatus { idle, checking, found, upToDate, error }

/// 可复用的「关于与版本更新」面板（既可在连接页弹窗展示，也可在控制台关于标签页内展示）。
class AdminAboutPanel extends StatefulWidget {
  const AdminAboutPanel({super.key});

  @override
  State<AdminAboutPanel> createState() => _AdminAboutPanelState();
}

class _AdminAboutPanelState extends State<AdminAboutPanel> {
  bool _autoCheck = false;
  bool _checking = false;
  _UpdatePanelStatus _status = _UpdatePanelStatus.idle;
  String? _foundVersion;
  String? _errorMsg;

  @override
  void initState() {
    super.initState();
    UpdateChecker.readAutoCheckEnabled().then((v) {
      if (mounted) setState(() => _autoCheck = v);
    }).catchError((Object e) {
      debugPrint('读取自动检查更新偏好失败: $e');
    });
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _toggleAutoCheck(bool enabled) async {
    await UpdateChecker.setAutoCheckEnabled(enabled);
    if (!mounted) return;
    setState(() => _autoCheck = enabled);
    final l10n = context.l10n;
    _snack(enabled ? l10n.updateAutoCheckEnabled : l10n.updateAutoCheckDisabled);
  }

  Future<void> _manualCheck() async {
    if (_checking) return;
    setState(() {
      _checking = true;
      _status = _UpdatePanelStatus.checking;
      _errorMsg = null;
    });
    try {
      final result = await UpdateChecker.checkLatestRelease();
      if (!mounted) return;
      if (result.hasUpdate && result.latestRelease != null) {
        final latest = result.latestRelease!;
        setState(() {
          _checking = false;
          _status = _UpdatePanelStatus.found;
          _foundVersion = latest.normalizedVersion;
        });
        await UpdateChecker.showUpdateDialog(context, latest);
      } else {
        setState(() {
          _checking = false;
          _status = _UpdatePanelStatus.upToDate;
        });
        _snack(context.l10n.updateUpToDate(kAdminAppVersion));
      }
    } catch (e) {
      if (!mounted) return;
      final msg = e is UpdateCheckException
          ? e.message
          : friendlyAdminError(e, fallback: context.l10n.updateCheckFailed);
      setState(() {
        _checking = false;
        _status = _UpdatePanelStatus.error;
        _errorMsg = msg;
      });
      _snack(msg);
    }
  }

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final l10n = context.l10n;
    final statusSubtitle = switch (_status) {
      _UpdatePanelStatus.idle => l10n.updateOnlyLatestHint,
      _UpdatePanelStatus.checking => l10n.updateCheckingStatus,
      _UpdatePanelStatus.found => l10n.updateFoundSubtitle(_foundVersion ?? ''),
      _UpdatePanelStatus.upToDate => l10n.updateUpToDate(kAdminAppVersion),
      _UpdatePanelStatus.error => _errorMsg ?? l10n.updateCheckFailed,
    };

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(
            l10n.updateSectionAppInfo,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: cs.primary,
                ),
          ),
        ),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: Column(
            children: [
              ListTile(
                leading: const Icon(Icons.apps_outlined),
                title: Text(l10n.updateAppNameLabel),
                trailing: const Text(kAdminAppName),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.tag),
                title: Text(l10n.updateVersionLabel),
                trailing: const Text('v$kAdminAppVersion'),
              ),
              const Divider(height: 1),
              ListTile(
                leading: const Icon(Icons.copyright_outlined),
                title: Text(l10n.updateCopyrightLabel),
                trailing: const Text(kCopyrightOwner),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 0, 4, 8),
          child: Text(
            l10n.updateSectionUpdates,
            style: Theme.of(context).textTheme.labelLarge?.copyWith(
                  color: cs.primary,
                ),
          ),
        ),
        Card(
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(color: cs.outlineVariant),
          ),
          child: Column(
            children: [
              SwitchListTile(
                secondary: const Icon(Icons.autorenew_outlined),
                title: Text(l10n.updateAutoCheckTitle),
                subtitle: Text(l10n.updateAutoCheckSubtitle),
                value: _autoCheck,
                onChanged: _toggleAutoCheck,
              ),
              const Divider(height: 1),
              ListTile(
                enabled: !_checking,
                leading: const Icon(Icons.system_update_outlined),
                title: Text(l10n.updateCheckAction),
                subtitle: Text(statusSubtitle),
                trailing: _checking
                    ? const SizedBox(
                        width: 18,
                        height: 18,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.chevron_right),
                onTap: _checking ? null : _manualCheck,
              ),
            ],
          ),
        ),
      ],
    );
  }
}

/// 控制台右侧「关于」标签页布局。
class AdminAboutTabView extends StatelessWidget {
  const AdminAboutTabView({super.key});

  @override
  Widget build(BuildContext context) {
    return ListView(
      padding: const EdgeInsets.all(24),
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 680),
          child: const AdminAboutPanel(),
        ),
      ],
    );
  }
}

/// 在连接页等未进入主控制台的场景下弹出「关于」设置对话框。
Future<void> showAdminAboutDialog(BuildContext context) async {
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: Text(ctx.l10n.commonAbout),
      content: const SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: AdminAboutPanel(),
        ),
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.pop(ctx),
          child: Text(ctx.l10n.commonClose),
        ),
      ],
    ),
  );
}
