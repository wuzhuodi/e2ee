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
      request: resp.request ?? request,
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
    expect(UpdateChecker.compareVersions('v1.2.0', '1.2.0'), 0);
    expect(UpdateChecker.compareVersions('v1.2.0', '1.2.0+6'), 0);
    expect(UpdateChecker.compareVersions('v1.3.0', '1.2.0'), 1);
    expect(UpdateChecker.compareVersions('v1.0.2', '1.2.0'), -1);
    expect(UpdateChecker.compareVersions('v1.10.0', '1.2.0'), 1);
    expect(UpdateChecker.compareVersions('1.2.1', 'v1.2.0'), 1);
    expect(UpdateChecker.normalizeVersionString('v1.2.0+6'), '1.2.0');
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
        'https://api.github.com/repos/wuzhuodi/qivern/releases/latest',
      );
      final payload = jsonEncode({
        'tag_name': 'v1.3.0',
        'name': 'E2EE Chat v1.3.0',
        'draft': false,
        'prerelease': false,
        'html_url': 'https://github.com/wuzhuodi/qivern/releases/tag/v1.3.0',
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
      currentVersion: '1.2.0',
      httpClient: fakeClient,
    );
    expect(res.hasUpdate, isTrue);
    expect(res.latestRelease, isNotNull);
    expect(res.latestRelease!.normalizedVersion, '1.3.0');
    expect(res.latestRelease!.body, contains('新增检查更新功能'));
    expect(res.latestRelease!.publishedDateLabel, isNotNull);
  });

  test(
      'checkLatestRelease excludes drafts/prereleases and older Latest versions',
      () async {
    final olderClient = _FakeHttpClient((_) async {
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'tag_name': 'v1.0.2',
          'draft': false,
          'prerelease': false,
          'html_url': 'https://github.com/wuzhuodi/qivern/releases/tag/v1.0.2',
        })),
        200,
      );
    });
    final olderRes = await UpdateChecker.checkLatestRelease(
      currentVersion: '1.2.0',
      httpClient: olderClient,
    );
    expect(olderRes.hasUpdate, isFalse);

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
      currentVersion: '1.2.0',
      httpClient: draftClient,
    );
    expect(draftRes.hasUpdate, isFalse);
    expect(draftRes.latestRelease, isNull);

    final notFoundClient = _FakeHttpClient((_) async {
      return http.Response('', 404);
    });
    final notFoundRes = await UpdateChecker.checkLatestRelease(
      currentVersion: '1.2.0',
      httpClient: notFoundClient,
    );
    expect(notFoundRes.hasUpdate, isFalse);
  });

  test(
      'checkLatestRelease falls back to github.com/releases/latest + atom on API 403 rate limit',
      () async {
    final fallbackClient = _FakeHttpClient((req) async {
      if (req.url.host == 'api.github.com') {
        return http.Response('{"message":"API rate limit exceeded"}', 403);
      }
      if (req.url.path.endsWith('/releases/latest')) {
        return http.Response.bytes(
          utf8.encode(jsonEncode({
            'id': 123,
            'tag_name': 'v1.3.0',
            'update_url': '/wuzhuodi/qivern/releases/tag/v1.3.0',
          })),
          200,
          headers: {'content-type': 'application/json'},
        );
      }
      if (req.url.path.endsWith('/releases.atom')) {
        const atom = '''
<?xml version="1.0" encoding="UTF-8"?>
<feed xmlns="http://www.w3.org/2005/Atom">
  <entry>
    <title>v9.9.9-draft-tag</title>
    <updated>2026-12-28T00:00:00Z</updated>
    <link rel="alternate" type="text/html" href="https://github.com/wuzhuodi/qivern/releases/tag/v9.9.9"/>
    <content type="html">&lt;p&gt;draft commit&lt;/p&gt;</content>
  </entry>
  <entry>
    <title>E2EE Chat v1.3.0</title>
    <updated>2026-12-27T12:00:00Z</updated>
    <link rel="alternate" type="text/html" href="https://github.com/wuzhuodi/qivern/releases/tag/v1.3.0"/>
    <content type="html">&lt;h2&gt;更新日志&lt;/h2&gt;&lt;ul&gt;&lt;li&gt;免限流回退通道&lt;/li&gt;&lt;/ul&gt;</content>
  </entry>
</feed>
''';
        return http.Response.bytes(utf8.encode(atom), 200);
      }
      return http.Response('', 404);
    });

    final res = await UpdateChecker.checkLatestRelease(
      currentVersion: '1.2.0',
      httpClient: fallbackClient,
    );
    expect(res.hasUpdate, isTrue);
    expect(res.latestRelease, isNotNull);
    expect(res.latestRelease!.normalizedVersion, '1.3.0');
    expect(res.latestRelease!.title, 'E2EE Chat v1.3.0');
    expect(res.latestRelease!.body, contains('免限流回退通道'));
    expect(res.latestRelease!.body, isNot(contains('draft commit')));

    // 当双端均返回 429 时仍映射为友好中文提示
    final hard429Client = _FakeHttpClient((_) async {
      return http.Response('Too Many Requests', 429);
    });
    try {
      await UpdateChecker.checkLatestRelease(
        currentVersion: '1.2.0',
        httpClient: hard429Client,
      );
      fail('expected UpdateCheckException');
    } catch (e) {
      expect(e, isA<UpdateCheckException>());
      expect(friendlyErrorMessage(e), contains('频繁'));
    }
  });
}
