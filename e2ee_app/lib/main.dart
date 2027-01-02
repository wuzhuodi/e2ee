import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:libsignal/libsignal.dart';

import 'app_info.dart';
import 'chat_client.dart';
import 'l10n/app_locale.dart';
import 'pages/language_selection_page.dart';
import 'pages/login_page.dart';
import 'screen_security.dart';
import 'temp_cleanup.dart';
import 'widgets/implicit_watermark.dart';
import 'window_prefs.dart';

Future<bool> _detectExistingUserData() async {
  try {
    if (await ChatClient.readSavedSession() != null) return true;
  } catch (_) {}
  try {
    final hints = await ChatClient.readLastLoginHints();
    if ((hints.base != null && hints.base!.isNotEmpty) ||
        (hints.username != null && hints.username!.isNotEmpty)) {
      return true;
    }
  } catch (_) {}
  try {
    const storage = FlutterSecureStorage();
    final raw = await storage.read(key: 'app_recent_servers');
    if (raw != null && raw.isNotEmpty) {
      final decoded = jsonDecode(raw);
      if (decoded is List && decoded.isNotEmpty) return true;
    }
  } catch (_) {}
  return false;
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LibSignal.init();

  AppLocaleController.instance.setOnLanguageChanged((_) {
    final l10n = appL10n;
    unawaited(
      WindowCloseBehavior.syncTrayLabels(
        showLabel: l10n.trayShowWindow,
        exitLabel: l10n.trayExitApp,
      ),
    );
    unawaited(
      ScreenSecurity.syncRecordingOverlayMessage(
        l10n.chatRecordingPrivacyOverlay,
      ),
    );
  });

  final hasExistingUserData = await _detectExistingUserData();
  await AppLocaleController.instance.init(
    hasExistingUserData: hasExistingUserData,
  );

  unawaited(TempPreviewCleaner.purgeAll());
  unawaited(WindowCloseBehavior.applySaved());
  unawaited(ScreenSecurity.applySaved());
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key, this.showLanguageSetup});

  final bool? showLanguageSetup;

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppLocaleController.instance,
      builder: (context, _) {
        final shouldShowLangSetup =
            showLanguageSetup ??
            AppLocaleController.instance.needsFirstLaunchSelection;
        return MaterialApp(
          title: kAppName,
          debugShowCheckedModeBanner: false,
          locale: AppLocaleController.instance.locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            ...AppLocalizations.localizationsDelegates,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.teal,
              brightness: Brightness.light,
            ),
            useMaterial3: true,
          ),
          darkTheme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.teal,
              brightness: Brightness.dark,
            ),
            useMaterial3: true,
          ),
          themeMode: ThemeMode.system,
          builder: (context, child) {
            return Stack(
              children: [
                child ?? const SizedBox.shrink(),
                ValueListenableBuilder<WatermarkIdentity?>(
                  valueListenable: ScreenSecurity.watermarkIdentityNotifier,
                  builder: (ctx, identity, _) {
                    if (identity == null) return const SizedBox.shrink();
                    return Positioned.fill(
                      child: ImplicitWatermarkOverlay(identity: identity),
                    );
                  },
                ),
                ValueListenableBuilder<bool>(
                  valueListenable: ScreenSecurity.showRecordingPrivacyOverlay,
                  builder: (ctx, blocked, _) {
                    if (!blocked) return const SizedBox.shrink();
                    return Positioned.fill(
                      child: Material(
                        color: Theme.of(ctx).colorScheme.surface,
                        child: Center(
                          child: Padding(
                            padding: const EdgeInsets.all(32),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(Icons.videocam_off_outlined, size: 56),
                                const SizedBox(height: 16),
                                Text(
                                  ctx.l10n.chatRecordingPrivacyOverlay,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontSize: 16),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ],
            );
          },
          home: shouldShowLangSetup
              ? const LanguageSelectionPage()
              : const LoginPage(),
        );
      },
    );
  }
}
