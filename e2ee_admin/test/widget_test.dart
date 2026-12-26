import 'dart:async';
import 'dart:ui' show Size;

import 'package:dartssh2/dartssh2.dart';
import 'package:e2ee_admin/error_utils.dart';
import 'package:e2ee_admin/main.dart';
import 'package:e2ee_admin/models.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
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

  testWidgets('E2eeAdminApp renders SSH ConnectPage on launch',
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
  });
}
