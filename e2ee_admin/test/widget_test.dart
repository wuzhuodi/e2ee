import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Size;

import 'package:dartssh2/dartssh2.dart';
import 'package:e2ee_admin/app_info.dart';
import 'package:e2ee_admin/error_utils.dart';
import 'package:e2ee_admin/l10n/app_locale.dart';
import 'package:e2ee_admin/main.dart';
import 'package:e2ee_admin/models.dart';
import 'package:e2ee_admin/update_checker.dart';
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
    AppLocaleController.instance.resetForTest(
      language: AppLanguage.zh,
      needsFirstLaunchSelection: false,
    );
  });

  test('ServerProfile, HostKeyPromptInfo, and DashboardSnapshot parse cleanly',
      () {
    const profile = ServerProfile(
      id: 'p1',
      name: '主服务器',
      host: '203.0.113.10',
      port: 22,
      username: 'root',
      appDir: '/opt/chat',
      serviceName: 'chat',
      authMode: SshAuthMode.privateKey,
      privateKeyPath: r'C:\keys\id_ed25519',
      rememberSecret: true,
    );
    final roundtrip = ServerProfile.fromJson(profile.toJson());
    expect(roundtrip.displayTitle, '主服务器');
    expect(roundtrip.hostPortKey, '203.0.113.10:22');
    expect(roundtrip.authMode, SshAuthMode.privateKey);
    expect(roundtrip.privateKeyPath, r'C:\keys\id_ed25519');
    expect(roundtrip.rememberSecret, isTrue);

    const firstHost = HostKeyPromptInfo(
      host: '203.0.113.10',
      port: 22,
      keyType: 'ssh-ed25519',
      fingerprint: 'aa:bb:cc',
    );
    expect(firstHost.isChanged, isFalse);

    const changedHost = HostKeyPromptInfo(
      host: '203.0.113.10',
      port: 22,
      keyType: 'ssh-ed25519',
      fingerprint: 'dd:ee:ff',
      previousFingerprint: 'aa:bb:cc',
    );
    expect(changedHost.isChanged, isTrue);

    final snap = DashboardSnapshot.fromJson({
      'overview': {
        'hostname': 'e2ee-node',
        'os_pretty_name': 'Debian GNU/Linux 13 (trixie)',
        'uptime_text': '3 天 4 小时 10 分钟',
        'load_avg': '0.02 / 0.05 / 0.01',
        'mem_used': 512 * 1024 * 1024,
        'mem_total': 2048 * 1024 * 1024,
        'disk_used': 5 * 1024 * 1024 * 1024,
        'disk_total': 40 * 1024 * 1024 * 1024,
        'chat_active': true,
        'chat_status': 'active (running)',
        'chat_since': '2026-12-26 10:00:00 UTC',
        'nginx_active': true,
        'nginx_status': 'active (running)',
        'live_features_supported': true,
      },
      'features': {
        'show_users': true,
        'show_online': false,
      },
      'users': [
        {
          'id': 1,
          'username': 'wu',
          'created_at': '2026-12-26 08:00:00',
          'online': true,
          'online_since': '2026-12-26 09:30:00',
          'active_sessions': 2,
          'pending_count': 0,
          'has_keys': true,
        },
      ],
      'groups': [
        {
          'id': 'g1',
          'name': '研发群',
          'created_by': 'wu',
          'created_at': '2026-12-26 09:00:00',
          'members': ['wu', 'shao'],
          'pending_count': 1,
        },
      ],
      'storage': {
        'db_path': '/opt/chat/data/chat.db',
        'db_bytes': 65536,
        'session_count': 2,
        'expired_session_count': 0,
        'pending_count': 1,
        'pending_bytes': 512,
        'attachment_count': 0,
        'attachment_db_bytes': 0,
        'attachment_disk_files': 0,
        'attachment_disk_bytes': 0,
      },
    });

    expect(snap.overview.chatServiceActive, isTrue);
    expect(snap.features.showUsers, isTrue);
    expect(snap.features.showOnline, isFalse);
    expect(snap.users.single.username, 'wu');
    expect(snap.users.single.online, isTrue);
    expect(snap.groups.single.members, ['wu', 'shao']);
    expect(formatBytes(snap.storage.dbBytes), '64.0 KB');
  });

  test('friendlyAdminError maps technical SSH exceptions to friendly Chinese',
      () {
    expect(
      friendlyAdminError(SSHAuthFailError('auth failed')),
      contains('SSH 认证失败'),
    );
    expect(
      friendlyAdminError(TimeoutException('timed out')),
      contains('超时'),
    );
    expect(
      friendlyAdminError(const AdminOperationException('用户 wu 已存在')),
      '用户 wu 已存在',
    );
  });

  test('UpdateChecker compares versions and filters out drafts/older releases',
      () async {
    expect(await UpdateChecker.readAutoCheckEnabled(), isFalse);
    await UpdateChecker.setAutoCheckEnabled(true);
    expect(await UpdateChecker.readAutoCheckEnabled(), isTrue);

    expect(UpdateChecker.compareVersions('v$kAdminAppVersion', kAdminAppVersion), 0);
    expect(UpdateChecker.compareVersions('v2.1.0', kAdminAppVersion), 0);
    expect(UpdateChecker.compareVersions('v2.1.0', '2.1.0-rc.1'), 1);
    expect(UpdateChecker.compareVersions('v2.2.0', kAdminAppVersion), 1);
    expect(UpdateChecker.compareVersions('v2.0.0', kAdminAppVersion), -1);

    final draftClient = _FakeHttpClient((_) async {
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'tag_name': 'v2.2.0',
          'draft': true,
          'prerelease': false,
        })),
        200,
      );
    });
    final draftRes =
        await UpdateChecker.checkLatestRelease(httpClient: draftClient);
    expect(draftRes.hasUpdate, isFalse);

    final newerClient = _FakeHttpClient((_) async {
      return http.Response.bytes(
        utf8.encode(jsonEncode({
          'tag_name': 'v2.2.0',
          'draft': false,
          'prerelease': false,
          'body': '新增管理端功能',
          'html_url': 'https://github.com/wuzhuodi/qivern/releases/tag/v2.2.0',
        })),
        200,
      );
    });
    final newerRes =
        await UpdateChecker.checkLatestRelease(httpClient: newerClient);
    expect(newerRes.hasUpdate, isTrue);
    expect(newerRes.latestRelease?.normalizedVersion, '2.2.0');
  });

  testWidgets('E2eeAdminApp renders SSH ConnectPage and opens About dialog',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    await tester.pumpWidget(const E2eeAdminApp());
    await tester.pumpAndSettle();

    expect(find.text('SSH 远程连接配置'), findsOneWidget);
    expect(find.text('新建服务器连接'), findsOneWidget);
    expect(find.text('连接服务器'), findsOneWidget);
    expect(find.text('关于'), findsOneWidget);

    await tester.tap(find.text('关于'));
    await tester.pumpAndSettle();

    expect(find.text(kAdminAppName), findsOneWidget);
    expect(find.text('v$kAdminAppVersion'), findsOneWidget);
    expect(find.text('每次启动应用自动检查更新'), findsOneWidget);
    expect(find.text('检查更新'), findsOneWidget);
  });
}
