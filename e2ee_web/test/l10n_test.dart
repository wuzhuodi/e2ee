import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:e2ee_web/api.dart';
import 'package:e2ee_web/error_utils.dart';
import 'package:e2ee_web/l10n/app_locale.dart';
import 'package:e2ee_web/l10n/server_messages.dart';
import 'package:e2ee_web/message_payload.dart';
import 'package:e2ee_web/pages/language_selection_page.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    AppLocaleController.instance.resetForTest();
  });

  group('ARB language pack symmetry', () {
    test('app_zh.arb and app_en.arb have 100% key and placeholder parity', () {
      final zhJson =
          jsonDecode(File('lib/l10n/app_zh.arb').readAsStringSync())
              as Map<String, dynamic>;
      final enJson =
          jsonDecode(File('lib/l10n/app_en.arb').readAsStringSync())
              as Map<String, dynamic>;

      final zhKeys = zhJson.keys.where((k) => !k.startsWith('@')).toSet();
      final enKeys = enJson.keys.where((k) => !k.startsWith('@')).toSet();

      expect(zhKeys, isNotEmpty);
      expect(zhKeys, equals(enKeys));

      final placeholderRe = RegExp(r'\{([a-zA-Z0-9_]+)\}');
      for (final key in zhKeys) {
        final zhVal = zhJson[key] as String;
        final enVal = enJson[key] as String;
        expect(zhVal.trim(), isNotEmpty, reason: 'Empty zh value for $key');
        expect(enVal.trim(), isNotEmpty, reason: 'Empty en value for $key');

        final zhPh = placeholderRe
            .allMatches(zhVal)
            .map((m) => m.group(1)!)
            .toSet();
        final enPh = placeholderRe
            .allMatches(enVal)
            .map((m) => m.group(1)!)
            .toSet();
        expect(
          enPh,
          equals(zhPh),
          reason: 'Placeholder mismatch for $key: zh=$zhPh en=$enPh',
        );

        if (zhPh.isNotEmpty) {
          final meta = zhJson['@$key'] as Map<String, dynamic>?;
          expect(
            meta,
            isNotNull,
            reason: 'Missing @$key metadata in app_zh.arb',
          );
          final declared = (meta!['placeholders'] as Map<String, dynamic>?)
              ?.keys
              .toSet();
          expect(
            declared,
            equals(zhPh),
            reason: 'Metadata placeholder mismatch for @$key',
          );
        }
      }
    });

    test('AppLocalizations loads both zh and en cleanly', () {
      final zh = lookupAppLocalizations(const Locale('zh'));
      final en = lookupAppLocalizations(const Locale('en'));
      expect(zh.langTitle, '选择语言');
      expect(en.langTitle, 'Choose Your Language');
      expect(zh.settingsLanguage, '语言');
      expect(en.settingsLanguage, 'Language');
    });
  });

  group('AppLocaleController startup and persistence', () {
    test('fresh install follows system locale and requires selection', () async {
      await AppLocaleController.instance.init(
        hasExistingUserData: false,
        systemLocaleOverride: const Locale('en', 'US'),
      );
      expect(AppLocaleController.instance.language, AppLanguage.en);
      expect(AppLocaleController.instance.needsFirstLaunchSelection, isTrue);

      await AppLocaleController.instance.init(
        hasExistingUserData: false,
        systemLocaleOverride: const Locale('zh', 'CN'),
      );
      expect(AppLocaleController.instance.language, AppLanguage.zh);
      expect(AppLocaleController.instance.needsFirstLaunchSelection, isTrue);
    });

    test('upgrade with existing data defaults to zh and skips selection', () async {
      await AppLocaleController.instance.init(
        hasExistingUserData: true,
        systemLocaleOverride: const Locale('en', 'US'),
      );
      expect(AppLocaleController.instance.language, AppLanguage.zh);
      expect(AppLocaleController.instance.needsFirstLaunchSelection, isFalse);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(AppLocaleController.storageKey), 'zh');
    });

    test('restores previously saved language and skips selection', () async {
      SharedPreferences.setMockInitialValues({
        AppLocaleController.storageKey: 'en',
      });
      await AppLocaleController.instance.init(
        hasExistingUserData: false,
        systemLocaleOverride: const Locale('zh', 'CN'),
      );
      expect(AppLocaleController.instance.language, AppLanguage.en);
      expect(AppLocaleController.instance.needsFirstLaunchSelection, isFalse);
    });

    test('previewLanguage does not persist while setLanguage persists', () async {
      await AppLocaleController.instance.init(
        hasExistingUserData: false,
        systemLocaleOverride: const Locale('zh', 'CN'),
      );
      AppLocaleController.instance.previewLanguage(AppLanguage.en);
      expect(AppLocaleController.instance.language, AppLanguage.en);
      expect(AppLocaleController.instance.needsFirstLaunchSelection, isTrue);

      var prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(AppLocaleController.storageKey), isNull);

      await AppLocaleController.instance.setLanguage(AppLanguage.en);
      expect(AppLocaleController.instance.needsFirstLaunchSelection, isFalse);
      prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(AppLocaleController.storageKey), 'en');
    });
  });

  group('translateServerMessage and friendlyErrorMessage', () {
    test('translates known exact and patterned server messages in en', () {
      expect(
        translateServerMessage('用户名或密码错误', language: AppLanguage.en),
        'Invalid username or password.',
      );
      expect(
        translateServerMessage('附件过大，上限 50 MB', language: AppLanguage.en),
        'Attachment is too large (limit: 50 MB).',
      );
      expect(
        translateServerMessage('未找到用户：alice', language: AppLanguage.en),
        'User not found: alice.',
      );
      expect(
        translateServerMessage('用户名或密码错误', language: AppLanguage.zh),
        '用户名或密码错误',
      );
      expect(
        translateServerMessage('未知的后端中文提示', language: AppLanguage.en),
        isNull,
      );
    });

    test('friendlyErrorMessage never leaks raw Chinese or tech details in en', () {
      final cjk = RegExp(r'[\u4e00-\u9fff]');

      AppLocaleController.instance.resetForTest(language: AppLanguage.en);
      final knownApiErr = ApiException(
        401,
        'HTTP 401',
        serverDetail: '用户名或密码错误',
      );
      expect(
        friendlyErrorMessage(knownApiErr),
        'Invalid username or password.',
      );

      final unknownApiErr = ApiException(
        400,
        'HTTP 400',
        serverDetail: '某个未登记的中文服务端错误',
      );
      final unknownMsg = friendlyErrorMessage(unknownApiErr);
      expect(cjk.hasMatch(unknownMsg), isFalse);
      expect(unknownMsg, appL10n.errHttp400);

      final screenPolicyErr = ApiException(426, 'HTTP 426');
      expect(
        friendlyErrorMessage(screenPolicyErr),
        appL10n.errScreenPolicyWebUnsupported,
      );

      final techErr = Exception('Null check operator used on a null value');
      expect(friendlyErrorMessage(techErr), appL10n.errGenericFallback);

      final timeoutErr = TimeoutException('连接超时');
      final timeoutMsg = friendlyErrorMessage(timeoutErr);
      expect(cjk.hasMatch(timeoutMsg), isFalse);
      expect(timeoutMsg, appL10n.errTimeout);

      AppLocaleController.instance.resetForTest(language: AppLanguage.zh);
      expect(friendlyErrorMessage(knownApiErr), '用户名或密码错误');
      expect(friendlyErrorMessage(unknownApiErr), '某个未登记的中文服务端错误');
    });

    test('MessagePayload previews localize dynamically without changing wire JSON', () {
      final wire = MessagePayload.encodeAttachment(
        isVideo: true,
        attachmentId: '0123456789abcdef0123456789abcdef',
        key: 'k',
        nonce: 'n',
        name: 'clip.mp4',
        mime: 'video/mp4',
        size: 1234,
      );
      final decodedJson = jsonDecode(wire) as Map<String, dynamic>;
      expect(decodedJson['__e2ee_v'], 1);
      expect(decodedJson['type'], 'video');
      expect(decodedJson['name'], 'clip.mp4');

      final payload = MessagePayload.decode(wire);
      AppLocaleController.instance.resetForTest(language: AppLanguage.zh);
      expect(payload.text, '[视频] clip.mp4');

      AppLocaleController.instance.resetForTest(language: AppLanguage.en);
      expect(payload.text, '[Video] clip.mp4');

      final imgPayload = MessagePayload.image(
        bytes: Uint8List.fromList([1, 2, 3]),
        mime: 'image/png',
      );
      expect(imgPayload.text, '[Image]');
      AppLocaleController.instance.resetForTest(language: AppLanguage.zh);
      expect(imgPayload.text, '[图片]');
    });
  });

  group('LanguageSelectionPage widget flow', () {
    testWidgets('live previews selection and persists on Continue', (
      tester,
    ) async {
      AppLocaleController.instance.resetForTest(
        language: AppLanguage.zh,
        needsFirstLaunchSelection: true,
      );
      AppLanguage? completedLang;

      await tester.pumpWidget(
        ListenableBuilder(
          listenable: AppLocaleController.instance,
          builder: (context, _) => MaterialApp(
            locale: AppLocaleController.instance.locale,
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            home: LanguageSelectionPage(
              onCompleted: (lang) async {
                completedLang = lang;
              },
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('选择语言'), findsOneWidget);
      expect(find.text('继续'), findsOneWidget);

      await tester.tap(find.text('English'));
      await tester.pumpAndSettle();

      expect(AppLocaleController.instance.language, AppLanguage.en);
      expect(find.text('Choose Your Language'), findsOneWidget);
      expect(find.text('Continue'), findsOneWidget);

      await tester.tap(find.text('Continue'));
      await tester.pumpAndSettle();

      expect(completedLang, AppLanguage.en);
      expect(AppLocaleController.instance.needsFirstLaunchSelection, isFalse);

      final prefs = await SharedPreferences.getInstance();
      expect(prefs.getString(AppLocaleController.storageKey), 'en');
    });
  });
}
