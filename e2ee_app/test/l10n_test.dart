import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:e2ee_app/api.dart';
import 'package:e2ee_app/chat_client.dart';
import 'package:e2ee_app/error_utils.dart';
import 'package:e2ee_app/l10n/app_locale.dart';
import 'package:e2ee_app/l10n/server_messages.dart';
import 'package:e2ee_app/main.dart';
import 'package:e2ee_app/message_payload.dart';
import 'package:e2ee_app/pages/language_selection_page.dart';
import 'package:e2ee_app/pages/login_page.dart';
import 'package:e2ee_app/pages/settings_page.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppLocaleController.instance.resetForTest(
      language: AppLanguage.zh,
      needsFirstLaunchSelection: false,
    );
  });

  tearDown(() {
    AppLocaleController.instance.resetForTest(
      language: AppLanguage.zh,
      needsFirstLaunchSelection: false,
    );
  });

  group('ARB language packs parity', () {
    test('app_zh.arb and app_en.arb have identical keys, placeholders, and non-empty values', () {
      final zhFile = File('lib/l10n/app_zh.arb');
      final enFile = File('lib/l10n/app_en.arb');
      expect(zhFile.existsSync(), isTrue);
      expect(enFile.existsSync(), isTrue);

      final zhMap =
          jsonDecode(zhFile.readAsStringSync()) as Map<String, dynamic>;
      final enMap =
          jsonDecode(enFile.readAsStringSync()) as Map<String, dynamic>;

      final zhKeys = zhMap.keys.where((k) => !k.startsWith('@')).toSet();
      final enKeys = enMap.keys.where((k) => !k.startsWith('@')).toSet();

      expect(zhKeys, isNotEmpty);
      expect(zhKeys, equals(enKeys));

      final placeholderRe = RegExp(r'\{([a-zA-Z0-9_]+)\}');
      for (final key in zhKeys) {
        final zhVal = zhMap[key];
        final enVal = enMap[key];
        expect(zhVal, isA<String>(), reason: 'zh[$key] must be a String');
        expect(enVal, isA<String>(), reason: 'en[$key] must be a String');
        expect((zhVal as String).trim(), isNotEmpty, reason: 'zh[$key] empty');
        expect((enVal as String).trim(), isNotEmpty, reason: 'en[$key] empty');

        final zhPh = placeholderRe.allMatches(zhVal).map((m) => m.group(1)!).toSet();
        final enPh = placeholderRe.allMatches(enVal).map((m) => m.group(1)!).toSet();
        expect(zhPh, equals(enPh), reason: 'Placeholder mismatch for key "$key"');

        if (zhPh.isNotEmpty) {
          final meta = zhMap['@$key'] as Map<String, dynamic>?;
          expect(meta, isNotNull, reason: 'Missing @$key metadata in app_zh.arb');
          final metaPh = (meta!['placeholders'] as Map<String, dynamic>?)?.keys.toSet();
          expect(metaPh, equals(zhPh), reason: 'Metadata placeholder mismatch for @$key');
        }
      }
    });
  });

  group('AppLocaleController initialization & persistence', () {
    test('fresh install with Chinese system locale selects zh and requires selection', () async {
      await AppLocaleController.instance.init(
        hasExistingUserData: false,
        systemLocaleOverride: const Locale('zh', 'CN'),
      );
      expect(AppLocaleController.instance.language, AppLanguage.zh);
      expect(AppLocaleController.instance.needsFirstLaunchSelection, isTrue);
    });

    test('fresh install with English system locale selects en and requires selection', () async {
      await AppLocaleController.instance.init(
        hasExistingUserData: false,
        systemLocaleOverride: const Locale('en', 'US'),
      );
      expect(AppLocaleController.instance.language, AppLanguage.en);
      expect(AppLocaleController.instance.needsFirstLaunchSelection, isTrue);
    });

    test('upgrade with existing user data defaults silently to zh and skips selection', () async {
      await AppLocaleController.instance.init(
        hasExistingUserData: true,
        systemLocaleOverride: const Locale('en', 'US'),
      );
      expect(AppLocaleController.instance.language, AppLanguage.zh);
      expect(AppLocaleController.instance.needsFirstLaunchSelection, isFalse);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(AppLocaleController.storageKey), 'zh');
    });

    test('saved language persists across re-init and skips first-launch selection', () async {
      await AppLocaleController.instance.setLanguage(AppLanguage.en);
      expect(AppLocaleController.instance.language, AppLanguage.en);
      expect(AppLocaleController.instance.needsFirstLaunchSelection, isFalse);

      AppLocaleController.instance.resetForTest(
        language: AppLanguage.zh,
        needsFirstLaunchSelection: true,
      );
      await AppLocaleController.instance.init(
        hasExistingUserData: false,
        systemLocaleOverride: const Locale('zh', 'CN'),
      );
      expect(AppLocaleController.instance.language, AppLanguage.en);
      expect(AppLocaleController.instance.needsFirstLaunchSelection, isFalse);
    });
  });

  group('translateServerMessage & friendlyErrorMessage across zh/en', () {
    test('translates exact and parameterized server errors in English and preserves Chinese in zh', () {
      expect(
        translateServerMessage('用户名或密码错误', language: AppLanguage.en),
        'Invalid username or password.',
      );
      expect(
        translateServerMessage('附件过大，上限 50 MB', language: AppLanguage.en),
        'Attachment is too large (limit: 50 MB).',
      );
      expect(
        translateServerMessage('未找到用户：ghost', language: AppLanguage.en),
        'User not found: ghost.',
      );
      expect(
        translateServerMessage('未知的自定义服务端错误', language: AppLanguage.en),
        isNull,
      );
      expect(
        translateServerMessage('用户名或密码错误', language: AppLanguage.zh),
        '用户名或密码错误',
      );
    });

    test('friendlyErrorMessage translates server errors and masks technical leaks in English', () {
      AppLocaleController.instance.resetForTest(language: AppLanguage.en);

      expect(
        friendlyErrorMessage(
          ApiException.fromResponse(401, 'Login failed', '{"detail":"用户名或密码错误"}'),
        ),
        'Invalid username or password.',
      );
      expect(
        friendlyErrorMessage(
          ApiException.fromResponse(413, 'Upload failed', '{"detail":"附件过大，上限 50 MB"}'),
        ),
        'Attachment is too large (limit: 50 MB).',
      );
      // Unrecognized Chinese server detail must NOT leak raw Chinese in English mode
      final fallback404 = friendlyErrorMessage(
        ApiException.fromResponse(404, 'Not found', '{"detail":"某些未映射的后端中文详情"}'),
      );
      expect(fallback404, appL10n.errHttp404);
      expect(RegExp(r'[\u4e00-\u9fff]').hasMatch(fallback404), isFalse);

      // Technical exceptions remain masked
      expect(
        friendlyErrorMessage(TimeoutException('Future not completed')),
        appL10n.errTimeout,
      );
      expect(
        friendlyErrorMessage(const FormatException('Unexpected character at 0')),
        appL10n.errFormat,
      );
      expect(
        friendlyErrorMessage(
          Exception('Keychain failure (OSStatus=-25299)'),
          fallback: 'Custom fallback message.',
        ),
        'Custom fallback message.',
      );
      // Friendly English exception passes through cleanly
      expect(
        friendlyErrorMessage(const FormatException('Video exceeds the 50 MB limit.')),
        'Video exceeds the 50 MB limit.',
      );
      // Raw Chinese exception is masked in English mode
      expect(
        friendlyErrorMessage(
          Exception('未翻译的中文异常'),
          fallback: 'Operation failed.',
        ),
        'Operation failed.',
      );
    });

    test('MessagePayload previews adapt dynamically to active locale', () {
      final imgWire = MessagePayload.encodeImage(
        bytes: Uint8List.fromList([1, 2, 3]),
        mime: 'image/png',
        name: 'a.png',
      );
      final vidWire = MessagePayload.encodeAttachment(
        isVideo: true,
        attachmentId: '0123456789abcdef0123456789abcdef',
        key: 'k',
        nonce: 'n',
        name: 'clip.mp4',
        mime: 'video/mp4',
        size: 100,
      );
      final fileWire = MessagePayload.encodeAttachment(
        isVideo: false,
        attachmentId: '0123456789abcdef0123456789abcdef',
        key: 'k',
        nonce: 'n',
        name: 'doc.pdf',
        mime: 'application/pdf',
        size: 100,
      );

      final imgPayload = MessagePayload.decode(imgWire);
      final vidPayload = MessagePayload.decode(vidWire);
      final filePayload = MessagePayload.decode(fileWire);

      AppLocaleController.instance.resetForTest(language: AppLanguage.zh);
      expect(imgPayload.text, '[图片]');
      expect(vidPayload.text, '[视频] clip.mp4');
      expect(filePayload.text, '[文件] doc.pdf');

      AppLocaleController.instance.resetForTest(language: AppLanguage.en);
      expect(imgPayload.text, '[Image]');
      expect(vidPayload.text, '[Video] clip.mp4');
      expect(filePayload.text, '[File] doc.pdf');
    });
  });

  group('Language UI widgets & live switching', () {
    testWidgets('LanguageSelectionPage live-previews on tap and navigates to LoginPage on Continue', (tester) async {
      AppLocaleController.instance.resetForTest(
        language: AppLanguage.zh,
        needsFirstLaunchSelection: true,
      );

      await tester.pumpWidget(const MyApp(showLanguageSetup: true));
      await tester.pumpAndSettle();

      expect(find.byType(LanguageSelectionPage), findsOneWidget);
      expect(find.text('选择语言'), findsOneWidget);
      expect(find.text('继续'), findsOneWidget);

      // Tap English card -> live preview switches UI copy immediately
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();

      expect(find.text('Choose Your Language'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);
      expect(AppLocaleController.instance.language, AppLanguage.en);

      // Tap Continue -> persists en and opens LoginPage
      await tester.tap(find.text('Continue'));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));

      expect(find.byType(LoginPage), findsOneWidget);
      expect(AppLocaleController.instance.needsFirstLaunchSelection, isFalse);
      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(AppLocaleController.storageKey), 'en');
    });

    testWidgets('SettingsPage language switcher updates UI live between zh and en', (tester) async {
      AppLocaleController.instance.resetForTest(
        language: AppLanguage.zh,
        needsFirstLaunchSelection: false,
      );
      final client = ChatClient('https://chat.example.com', 'alice');
      addTearDown(client.dispose);

      await tester.pumpWidget(
        ListenableBuilder(
          listenable: AppLocaleController.instance,
          builder: (context, _) => MaterialApp(
            locale: AppLocaleController.instance.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              ...AppLocalizations.localizationsDelegates,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            home: SettingsPage(client: client),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('设置'), findsOneWidget);
      expect(find.text('语言'), findsOneWidget);
      expect(find.text('简体中文'), findsOneWidget);

      await tester.tap(find.text('语言'));
      await tester.pumpAndSettle();

      expect(find.text('选择语言'), findsOneWidget);
      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();

      expect(AppLocaleController.instance.language, AppLanguage.en);
      expect(find.text('Settings'), findsOneWidget);
      expect(find.text('Language'), findsOneWidget);
      expect(find.text('English'), findsOneWidget);
    });
  });
}
