import 'dart:convert';

import 'package:e2ee_app/error_utils.dart';
import 'package:e2ee_app/update_checker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

class _FakeHttpClient extends http.BaseClient {
  _FakeHttpClient(this._handler);

  final Future<http.Response> Function(http.BaseRequest request) _handler;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final resp = await _handler(request);
    return http.StreamedResponse(
      Stream.value(resp.bodyBytes),
      resp.statusCode,
      headers: resp.headers,
      request: request,
    );
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    UpdateChecker.debugResetStartupCheck();
  });

  test('compareVersions handles v prefix, multi-digit segments, and build numbers',
      () {
    expect(UpdateChecker.compareVersions('v1.1.0', '1.1.0'), 0);
    expect(UpdateChecker.compareVersions('v1.1.0', '1.1.0+5'), 0);
    expect(UpdateChecker.compareVersions('v1.2.0', '1.1.0'), 1);
    expect(UpdateChecker.compareVersions('v1.0.2', '1.1.0'), -1);
    expect(UpdateChecker.compareVersions('v1.10.0', '1.2.0'), 1);
    expect(UpdateChecker.compareVersions('1.1.1', 'v1.1.0'), 1);
    expect(UpdateChecker.normalizeVersionString('v1.1.0+5'), '1.1.0');
  });

  test('auto check preference defaults to false and persists changes', () async {
    expect(await UpdateChecker.readAutoCheckEnabled(), isFalse);
    await UpdateChecker.setAutoCheckEnabled(true);
    expect(await UpdateChecker.readAutoCheckEnabled(), isTrue);
    await UpdateChecker.setAutoCheckEnabled(false);
    expect(await UpdateChecker.readAutoCheckEnabled(), isFalse);
  });

  test('checkLatestRelease detects newer Latest release with UTF-8 Chinese notes',
      () async {
    final fakeClient = _FakeHttpClient((req) async {
      expect(
        req.url.toString(),
        'https://api.github.com/repos/wuzhuodi/e2ee/releases/latest',
      );
      final payload = jsonEncode({
        'tag_name': 'v1.2.0',
        'name': 'E2EE Chat v1.2.0',
        'draft': false,
        'prerelease': false,
        'html_url': 'https://github.com/wuzhuodi/e2ee/releases/tag/v1.2.0',
        'published_at': '2026-12-27T10:00:00Z',
        'body': '## 更新内容\n- 新增检查更新功能',
      });
      return http.Response.bytes(
        utf8.encode(payload),
        200,
        headers: {'content-type': 'application/json'},
      );
    });

    final res = await UpdateChecker.checkLatestRelease(
      currentVersion: '1.1.0',
      httpClient: fakeClient,
    );
    expect(res.hasUpdate, isTrue);
    expect(res.latestRelease, isNotNull);
    expect(res.latestRelease!.normalizedVersion, '1.2.0');
    expect(res.latestRelease!.body, contains('新增检查更新功能'));
    expect(res.latestRelease!.publishedDateLabel, isNotNull);
  });

  test(
      'checkLatestRelease excludes drafts/prereleases and older Latest versions',
      () async {
    // 1. 线上 Latest 比本地版本旧（例如 v1.1.0 仍是草稿，线上 Latest 为 v1.0.2）
    final olderClient = _FakeHttpClient((_) async {
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'tag_name': 'v1.0.2',
          'draft': false,
          'prerelease': false,
          'html_url': 'https://github.com/wuzhuodi/e2ee/releases/tag/v1.0.2',
        })),
        200,
      );
    });
    final olderRes = await UpdateChecker.checkLatestRelease(
      currentVersion: '1.1.0',
      httpClient: olderClient,
    );
    expect(olderRes.hasUpdate, isFalse);

    // 2. 防御性过滤：即使响应中 draft=true 也绝不提示更新
    final draftClient = _FakeHttpClient((_) async {
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'tag_name': 'v9.9.9',
          'draft': true,
          'prerelease': false,
        })),
        200,
      );
    });
    final draftRes = await UpdateChecker.checkLatestRelease(
      currentVersion: '1.1.0',
      httpClient: draftClient,
    );
    expect(draftRes.hasUpdate, isFalse);
    expect(draftRes.latestRelease, isNull);

    // 3. 404（尚无正式版）视为已是最新
    final notFoundClient = _FakeHttpClient((_) async {
      return http.Response('', 404);
    });
    final notFoundRes = await UpdateChecker.checkLatestRelease(
      currentVersion: '1.1.0',
      httpClient: notFoundClient,
    );
    expect(notFoundRes.hasUpdate, isFalse);
  });

  test('checkLatestRelease maps rate limit 403 to friendly Chinese message',
      () async {
    final rateLimitedClient = _FakeHttpClient((_) async {
      return http.Response('{"message":"API rate limit exceeded"}', 403);
    });
    try {
      await UpdateChecker.checkLatestRelease(
        currentVersion: '1.1.0',
        httpClient: rateLimitedClient,
      );
      fail('expected UpdateCheckException');
    } catch (e) {
      expect(e, isA<UpdateCheckException>());
      expect(friendlyErrorMessage(e), contains('频繁'));
    }
  });
}
