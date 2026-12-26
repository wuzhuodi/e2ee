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
/// - 仅查询 `/repos/<owner>/<repo>/releases/latest`，自动并二次校验排除 Draft 草稿与 Pre-release；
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

  /// 规范化版本号文本（如 `v1.1.0+5` -> `1.1.0`）。
  static String normalizeVersionString(String raw) {
    final parts = parseVersionParts(raw);
    if (parts.isEmpty) return raw.trim();
    return parts.join('.');
  }

  /// 语义化版本比较：`a > b` 返回 `1`，`a < b` 返回 `-1`，相等返回 `0`。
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
    return 0;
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
              'User-Agent': 'E2EE-App/$currentVersion',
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
        throw const UpdateCheckException('检查更新过于频繁，请稍后再试');
      }
      if (resp.statusCode >= 500) {
        throw const UpdateCheckException('GitHub 服务暂时不可用，请稍后再试');
      }
      if (resp.statusCode != 200) {
        throw const UpdateCheckException('获取版本更新信息失败，请稍后重试');
      }

      final decoded = jsonDecode(utf8.decode(resp.bodyBytes));
      if (decoded is! Map<String, dynamic>) {
        throw const UpdateCheckException('版本信息格式异常，请稍后重试');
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
      final safeUrl = rawUrl.startsWith('https://')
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
      throw const UpdateCheckException('连接 GitHub 检查更新超时，请稍后重试');
    } on HandshakeException {
      throw const UpdateCheckException('连接 GitHub 安全校验失败，请检查网络环境');
    } on TlsException {
      throw const UpdateCheckException('连接 GitHub 安全校验失败，请检查网络环境');
    } on SocketException {
      throw const UpdateCheckException('无法连接 GitHub 检查更新，请检查网络连接');
    } on http.ClientException {
      throw const UpdateCheckException('无法连接 GitHub 检查更新，请检查网络连接');
    } on FormatException {
      throw const UpdateCheckException('解析版本更新信息失败，请稍后重试');
    } catch (_) {
      throw const UpdateCheckException('检查更新失败，请稍后重试');
    } finally {
      if (ownsClient) {
        client.close();
      }
    }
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
      builder: (ctx) => AlertDialog(
        title: Row(
          children: [
            Icon(Icons.system_update_alt, color: cs.primary),
            const SizedBox(width: 8),
            Expanded(
              child: Text('发现新版本 v${info.normalizedVersion}'),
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
                '当前版本：v$currentVersion  ->  最新正式版：v${info.normalizedVersion}'
                '${dateLabel != null ? "（$dateLabel）" : ""}',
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
                      info.body.isNotEmpty ? info.body : '请前往 GitHub Release 页面查看详情并下载安装包。',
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
            child: const Text('稍后'),
          ),
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: info.htmlUrl));
              if (!ctx.mounted) return;
              Navigator.pop(ctx);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('已复制下载页面链接到剪贴板')),
              );
            },
            child: const Text('复制链接'),
          ),
          FilledButton.icon(
            onPressed: () async {
              Navigator.pop(ctx);
              await openReleaseUrl(context, info.htmlUrl);
            },
            icon: const Icon(Icons.open_in_new, size: 18),
            label: const Text('前往下载'),
          ),
        ],
      ),
    );
  }

  /// 调用系统默认浏览器打开 GitHub Release 页面；若系统不支持直接唤起则回退为复制链接。
  static Future<void> openReleaseUrl(BuildContext context, String url) async {
    final uri = Uri.tryParse(url);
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
      const SnackBar(content: Text('无法直接打开浏览器，已将下载链接复制到剪贴板')),
    );
  }
}
