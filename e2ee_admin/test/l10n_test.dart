import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:ui' show Locale, Size;

import 'package:dartssh2/dartssh2.dart';
import 'package:e2ee_admin/error_utils.dart';
import 'package:e2ee_admin/l10n/app_locale.dart';
import 'package:e2ee_admin/l10n/remote_messages.dart';
import 'package:e2ee_admin/main.dart';
import 'package:e2ee_admin/update_checker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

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

  test('ARB files have 100% key, placeholder, and metadata parity', () {
    final zhRaw = File('lib/l10n/app_zh.arb').readAsStringSync();
    final enRaw = File('lib/l10n/app_en.arb').readAsStringSync();
    final zh = jsonDecode(zhRaw) as Map<String, dynamic>;
    final en = jsonDecode(enRaw) as Map<String, dynamic>;

    final zhKeys = zh.keys.where((k) => !k.startsWith('@')).toSet();
    final enKeys = en.keys.where((k) => !k.startsWith('@')).toSet();

    expect(zhKeys, equals(enKeys));
    expect(zhKeys.length, greaterThanOrEqualTo(150));

    final placeholderRe = RegExp(r'\{([A-Za-z0-9_]+)\}');
    for (final key in zhKeys) {
      final zhVal = zh[key] as String;
      final enVal = en[key] as String;
      expect(zhVal.trim(), isNotEmpty, reason: 'Empty zh value for $key');
      expect(enVal.trim(), isNotEmpty, reason: 'Empty en value for $key');

      final zhPh = placeholderRe.allMatches(zhVal).map((m) => m.group(1)!).toSet();
      final enPh = placeholderRe.allMatches(enVal).map((m) => m.group(1)!).toSet();
      expect(enPh, equals(zhPh), reason: 'Placeholder mismatch on $key');

      if (zhPh.isNotEmpty) {
        final meta = zh['@$key'] as Map<String, dynamic>?;
        expect(meta, isNotNull, reason: 'Missing @$key metadata in app_zh.arb');
        final metaPh =
            (meta!['placeholders'] as Map<String, dynamic>?)?.keys.toSet() ?? {};
        expect(
          metaPh,
          equals(zhPh),
          reason: 'Metadata placeholder mismatch on @$key',
        );
      }
    }
  });

  test('AppLocaleController handles fresh install, upgrade, saved pref, and preview',
      () async {
    final ctrl = AppLocaleController.instance;

    // 1. Fresh install with English system locale -> needsFirstLaunchSelection
    await ctrl.init(
      hasExistingUserData: false,
      systemLocaleOverride: const Locale('en', 'US'),
    );
    expect(ctrl.language, AppLanguage.en);
    expect(ctrl.needsFirstLaunchSelection, isTrue);

    // Live preview changes language without writing SharedPreferences
    ctrl.previewLanguage(AppLanguage.zh);
    expect(ctrl.language, AppLanguage.zh);
    expect(ctrl.needsFirstLaunchSelection, isTrue);
    final prefsAfterPreview = await SharedPreferences.getInstance();
    expect(prefsAfterPreview.getString(AppLocaleController.storageKey), isNull);

    // 2. Existing user upgrade (no saved language) -> defaults to zh and skips selection
    SharedPreferences.setMockInitialValues({});
    await ctrl.init(
      hasExistingUserData: true,
      systemLocaleOverride: const Locale('en', 'US'),
    );
    expect(ctrl.language, AppLanguage.zh);
    expect(ctrl.needsFirstLaunchSelection, isFalse);
    final prefsAfterUpgrade = await SharedPreferences.getInstance();
    expect(prefsAfterUpgrade.getString(AppLocaleController.storageKey), 'zh');

    // 3. Saved preference 'en' -> loads English and skips selection
    SharedPreferences.setMockInitialValues({
      AppLocaleController.storageKey: 'en',
    });
    await ctrl.init(hasExistingUserData: false);
    expect(ctrl.language, AppLanguage.en);
    expect(ctrl.needsFirstLaunchSelection, isFalse);

    // 4. setLanguage persists selection
    await ctrl.setLanguage(AppLanguage.zh);
    expect(ctrl.language, AppLanguage.zh);
    expect(ctrl.needsFirstLaunchSelection, isFalse);
    final prefsAfterSet = await SharedPreferences.getInstance();
    expect(prefsAfterSet.getString(AppLocaleController.storageKey), 'zh');
  });

  test('friendlyAdminError and remote message translation work in zh and en', () {
    final ctrl = AppLocaleController.instance;

    // Chinese mode
    ctrl.resetForTest(language: AppLanguage.zh);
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
    expect(
      translateRemoteMessage('__E2EE_VENV_NOT_FOUND__'),
      contains('Python 虚拟环境'),
    );
    expect(translateRemoteUptime('3 天 4 小时 10 分钟'), '3 天 4 小时 10 分钟');

    // English mode
    ctrl.resetForTest(language: AppLanguage.en);
    expect(
      friendlyAdminError(SSHAuthFailError('auth failed')),
      contains('SSH authentication failed'),
    );
    expect(
      friendlyAdminError(TimeoutException('timed out')),
      contains('timed out'),
    );
    expect(
      friendlyAdminError(const AdminOperationException('用户 wu 已存在')),
      'User wu already exists.',
    );
    expect(
      friendlyAdminError(const AdminOperationException('用户 alice 不存在')),
      'User alice does not exist.',
    );
    expect(
      friendlyAdminError(
        const AdminOperationException('未在 /opt/chat 找到服务端程序目录，请检查部署路径'),
      ),
      contains('/opt/chat'),
    );
    expect(
      friendlyAdminError(const AdminOperationException('该群组不存在或已被解散')),
      contains('group does not exist'),
    );
    expect(
      translateRemoteMessage('__E2EE_VENV_NOT_FOUND__'),
      contains('Python virtual environment'),
    );
    expect(
      translateRemoteMessage('服务端执行异常: disk full'),
      'Server execution error: disk full',
    );
    expect(translateRemoteUptime('3 天 4 小时 10 分钟'), '3d 4h 10m');
    expect(translateRemoteUptime('4 小时 10 分钟'), '4h 10m');
    expect(translateRemoteUptime('10 分钟'), '10m');

    // English errors are NOT filtered out by a Chinese-only heuristic
    expect(
      friendlyAdminError(Exception('Custom server error message')),
      'Custom server error message',
    );
    expect(
      friendlyAdminError(const FormatException('Custom readable format error')),
      'Custom readable format error',
    );
    // Technical Dart errors still map to friendly fallback
    expect(
      friendlyAdminError(StateError('bad state')),
      contains('Operation failed'),
    );
    expect(
      friendlyAdminError(const FormatException('Unexpected character')),
      contains('Invalid key or response format'),
    );
  });

  testWidgets(
      'LanguageSelectionPage previews live, navigates to ConnectPage, and top bar switches language',
      (WidgetTester tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);

    AppLocaleController.instance.resetForTest(
      language: AppLanguage.zh,
      needsFirstLaunchSelection: true,
    );

    await tester.pumpWidget(const E2eeAdminApp(showLanguageSetup: true));
    await tester.pumpAndSettle();

    // Initially Chinese
    expect(find.text('选择语言'), findsOneWidget);
    expect(find.text('继续'), findsOneWidget);

    // Tap English card -> live preview switches UI immediately
    await tester.tap(find.text('English'));
    await tester.pumpAndSettle();
    expect(find.text('Choose Your Language'), findsOneWidget);
    expect(find.text('Continue'), findsOneWidget);

    // Tap Continue -> persists English and transitions to ConnectPage in English
    await tester.tap(find.text('Continue'));
    await tester.pumpAndSettle();

    expect(AppLocaleController.instance.language, AppLanguage.en);
    expect(AppLocaleController.instance.needsFirstLaunchSelection, isFalse);
    expect(find.text('SSH Remote Connection'), findsOneWidget);
    expect(find.text('Connect to Server'), findsOneWidget);
    expect(find.text('EN'), findsOneWidget);

    // Use top-bar switcher on ConnectPage to switch back to Simplified Chinese
    await tester.tap(find.text('EN'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('简体中文'));
    await tester.pumpAndSettle();

    expect(AppLocaleController.instance.language, AppLanguage.zh);
    expect(find.text('SSH 远程连接配置'), findsOneWidget);
    expect(find.text('连接服务器'), findsOneWidget);
    expect(find.text('中文'), findsOneWidget);
  });
}
