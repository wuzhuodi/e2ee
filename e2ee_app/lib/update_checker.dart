import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:url_launcher/url_launcher.dart';

import 'app_info.dart';
import 'l10n/app_locale.dart';

/// 检查更新专用友好异常（消息均为可直接展示给用户的中文文案）。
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

  /// 提取 `YYYY-MM-DD` 发布日期用于界面展示。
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

/// GitHub Latest 正式版更新检查器：
/// - 优先查询 `/repos/<owner>/<repo>/releases/latest`，自动并二次校验排除 Draft 草稿与 Pre-release；
/// - 当共享代理出口 IP 触发 `api.github.com` 匿名限流（403/429）时，自动无缝回退至
///   `https://github.com/<owner>/<repo>/releases/latest`（同样严格只解析 Latest 正式版并排除草稿与预发布）；
/// - 支持「每次启动应用自动检查更新」开关（默认关闭）与手动检查更新。
class UpdateChecker {
  UpdateChecker._();

  static const String _autoCheckPrefKey = 'pref_check_update_on_startup';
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

  /// 读取「每次启动应用自动检查更新」偏好（默认关闭）。
  static Future<bool> readAutoCheckEnabled() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_autoCheckPrefKey) ?? false;
  }

  /// 保存「每次启动应用自动检查更新」偏好。
  static Future<void> setAutoCheckEnabled(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_autoCheckPrefKey, enabled);
  }

  /// 将版本号清洗为整数段列表（剥离前导 `v`/`V`、构建元数据 `+...` 及预发布后缀 `-...`）。
  /// 若不包含有效数字段则返回空列表。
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
      final trimmed = part.trim();
      final val = int.tryParse(trimmed);
      if (val == null || val < 0) return const [];
      parsed.add(val);
    }
    return parsed;
  }

  /// 规范化版本号文本（如 `v1.2.0+6` -> `1.2.0`）。
  static String normalizeVersionString(String raw) {
    final parts = parseVersionParts(raw);
    if (parts.isEmpty) return raw.trim();
    return parts.join('.');
  }

  /// 提取预发布标识段（剥离前导 `v` 与 `+build` 后 `-` 右侧部分），无预发布标识返回 null。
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

  /// 语义化版本比较（遵循 SemVer 2.0 预发布优先级：`1.4.0-rc.2 < 1.4.0-rc.3 < 1.4.0`）：
  /// `a > b` 返回 `1`，`a < b` 返回 `-1`，相等返回 `0`。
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
    if (preA == null) return 1; // 正式版大于同版本号预发布版
    if (preB == null) return -1;
    final preLen = min(preA.length, preB.length);
    for (var i = 0; i < preLen; i++) {
      final sa = preA[i];
      final sb = preB[i];
      if (sa == sb) continue;
      final na = int.tryParse(sa);
      final nb = int.tryParse(sb);
      if (na != null && nb != null) {
        return na > nb ? 1 : -1;
      }
      if (na != null) return -1; // SemVer: 纯数字段优先级低于非数字段
      if (nb != null) return 1;
      return sa.compareTo(sb) > 0 ? 1 : -1;
    }
    if (preA.length == preB.length) return 0;
    return preA.length > preB.length ? 1 : -1;
  }

  /// 严格校验 GitHub Release 跳转地址，防范恶意重定向或非 GitHub 钓鱼域名。
  static bool _isTrustedGitHubReleaseUrl(String rawUrl, String repo) {
    final uri = Uri.tryParse(rawUrl.trim());
    if (uri == null) return false;
    if (uri.scheme.toLowerCase() != 'https') return false;
    if (uri.host.toLowerCase() != 'github.com') return false;
    final expectedPrefix = '/${repo.toLowerCase()}/releases';
    final path = uri.path.toLowerCase();
    return path == expectedPrefix || path.startsWith('$expectedPrefix/');
  }

  /// 查询 GitHub `Latest` 正式版（严格排除 Draft 草稿与 Pre-release）。
  static Future<UpdateCheckResult> checkLatestRelease({
    String currentVersion = kAppVersion,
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
              'User-Agent': 'Qivern/$currentVersion',
            },
          )
          .timeout(timeout);

      if (resp.statusCode == 404) {
        // 仓库尚无非草稿、非预发布的正式版 Release
        return UpdateCheckResult(
          currentVersion: currentVersion,
          hasUpdate: false,
        );
      }
      if (resp.statusCode == 403 || resp.statusCode == 429) {
        // 共享代理出口 IP 常触发 api.github.com 60 次/小时匿名限流，自动回退 Web Latest 接口
        return await _checkLatestViaWebFallback(
          client: client,
          currentVersion: currentVersion,
          repo: repo,
          timeout: timeout,
        );
      }
      if (resp.statusCode >= 500) {
        throw UpdateCheckException(appL10n.updateErrGitHubUnavailable);
      }
      if (resp.statusCode != 200) {
        throw UpdateCheckException(appL10n.updateErrFetchFailed);
      }

      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        throw UpdateCheckException(appL10n.updateErrInvalidFormat);
      }

      // 二次校验：绝不把草稿（draft）或预发布版本（prerelease）当作最新正式版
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
      throw UpdateCheckException(appL10n.updateErrTimeout);
    } on HandshakeException {
      throw UpdateCheckException(appL10n.updateErrTls);
    } on TlsException {
      throw UpdateCheckException(appL10n.updateErrTls);
    } on SocketException {
      throw UpdateCheckException(appL10n.updateErrNetwork);
    } on http.ClientException {
      throw UpdateCheckException(appL10n.updateErrNetwork);
    } on FormatException {
      throw UpdateCheckException(appL10n.updateErrParseFailed);
    } catch (_) {
      throw UpdateCheckException(appL10n.updateErrGeneric);
    } finally {
      if (ownsClient) {
        client.close();
      }
    }
  }

  /// 免 REST API 限流回退通道：
  /// 请求 `https://github.com/<repo>/releases/latest`（GitHub Web 仅将其解析到唯一标记为 Latest 的正式版，
  /// 自动排除一切 Draft 草稿与 Pre-release），若存在新版本再从 `releases.atom` 提取对应标签的更新说明。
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
        'User-Agent': 'Qivern/$currentVersion',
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
      throw UpdateCheckException(appL10n.updateErrRateLimited);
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

      // 兼容自定义 HTTP 客户端已代为跟随重定向并返回最终 request.url 的情况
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
      throw UpdateCheckException(appL10n.updateErrFetchFailed);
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
              headers: {'User-Agent': 'Qivern/$currentVersion'},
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
      } catch (_) {
        // Atom 补充说明拉取失败不影响主版本判断与跳转下载
      }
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

  /// 从 `releases.atom` 中仅提取与已确认的 `Latest` 标签精确匹配的条目，避免混入未正式发布的普通标签。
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
    final lines = s
        .split('\n')
        .map((line) => line.trimRight())
        .toList();
    return lines.join('\n').replaceAll(RegExp(r'\n{3,}'), '\n\n').trim();
  }

  /// 冷启动自动检查入口（单次进程仅执行一次；关闭或无新版或网络失败时静默忽略）。
  static Future<void> checkOnStartupIfNeeded(
    BuildContext context, {
    bool Function()? canShowDialog,
    http.Client? httpClient,
  }) async {
    if (_checkedThisLaunch) return;
    _checkedThisLaunch = true;

    final enabled = await readAutoCheckEnabled();
    if (!enabled) return;

    try {
      final result = await checkLatestRelease(httpClient: httpClient);
      if (!result.hasUpdate || result.latestRelease == null) return;
      if (!context.mounted) return;
      if (canShowDialog != null && !canShowDialog()) return;
      await showUpdateDialog(context, result.latestRelease!);
    } catch (e) {
      debugPrint('启动时自动检查更新静默忽略: $e');
    }
  }

  /// 展示发现新版本对话框（提供查看更新日志、复制下载链接与外部浏览器打开下载页）。
  static Future<void> showUpdateDialog(
    BuildContext context,
    ReleaseUpdateInfo info, {
    String currentVersion = kAppVersion,
  }) async {
    final cs = Theme.of(context).colorScheme;
    final dateLabel = info.publishedDateLabel;
    await showDialog<void>(
      context: context,
      builder: (ctx) {
        final l10n = ctx.l10n;
        return AlertDialog(
          title: Row(
            children: [
              Icon(Icons.system_update_alt, color: cs.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(l10n.updateDialogTitle(info.normalizedVersion)),
              ),
            ],
          ),
          content: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 440, maxHeight: 380),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dateLabel != null
                      ? l10n.updateDialogVersionLineWithDate(
                          currentVersion,
                          info.normalizedVersion,
                          dateLabel,
                        )
                      : l10n.updateDialogVersionLine(
                          currentVersion,
                          info.normalizedVersion,
                        ),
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
                            : l10n.updateDialogDefaultBody,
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
                    SnackBar(content: Text(context.l10n.updateLinkCopiedSnack)),
                  );
                }
              },
              child: Text(l10n.commonCopyLink),
            ),
            FilledButton.icon(
              onPressed: () async {
                Navigator.pop(ctx);
                await openReleaseUrl(context, info.htmlUrl);
              },
              icon: const Icon(Icons.open_in_new, size: 18),
              label: Text(l10n.updateGoDownloadButton),
            ),
          ],
        );
      },
    );
  }

  /// 调用系统默认浏览器打开 GitHub Release 页面（仅允许受信任的本仓库 Release HTTPS 地址）；
  /// 若系统不支持直接唤起则回退为复制链接。
  static Future<void> openReleaseUrl(
    BuildContext context,
    String url, {
    String repo = kGitHubRepo,
  }) async {
    if (!_isTrustedGitHubReleaseUrl(url, repo)) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.l10n.updateUntrustedUrlSnack)),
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
      SnackBar(
        content: Text(context.l10n.updateOpenBrowserFailedCopiedSnack),
      ),
    );
  }

  /// 服务端返回 426 / 4426 要求强制升级时调用：一键检查最新正式版并弹出更新对话框，未命中时引导至 GitHub Releases。
  static Future<void> promptUpgradeCheck(BuildContext context) async {
    final messenger = ScaffoldMessenger.of(context);
    const releasesUrl = 'https://github.com/$kGitHubRepo/releases';
    messenger.showSnackBar(
      SnackBar(
        content: Text(context.l10n.updateCheckingSnack),
        duration: const Duration(seconds: 2),
      ),
    );
    try {
      final result = await checkLatestRelease();
      if (!context.mounted) return;
      messenger.hideCurrentSnackBar();
      if (result.hasUpdate && result.latestRelease != null) {
        await showUpdateDialog(context, result.latestRelease!);
        return;
      }
      final l10n = context.l10n;
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.updateNoNewerReleaseSnack),
          action: SnackBarAction(
            label: l10n.updateOpenReleasesAction,
            onPressed: () {
              if (context.mounted) {
                unawaited(openReleaseUrl(context, releasesUrl));
              }
            },
          ),
        ),
      );
    } catch (_) {
      if (!context.mounted) return;
      messenger.hideCurrentSnackBar();
      final l10n = context.l10n;
      messenger.showSnackBar(
        SnackBar(
          content: Text(l10n.updateCheckFailedOpenReleasesSnack),
          action: SnackBarAction(
            label: l10n.updateOpenReleasesAction,
            onPressed: () {
              if (context.mounted) {
                unawaited(openReleaseUrl(context, releasesUrl));
              }
            },
          ),
        ),
      );
    }
  }
}
