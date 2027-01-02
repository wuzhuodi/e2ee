import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:libsignal/libsignal.dart';
import 'package:material_ui/material_ui.dart';

import 'app_info.dart';
import 'chat_client.dart';
import 'l10n/app_locale.dart';
import 'pages/language_selection_page.dart';
import 'pages/login_page.dart';

Future<bool> _detectExistingUserData() async {
  try {
    if (await ChatClient.readSavedSession() != null) return true;
  } catch (_) {}
  try {
    final hints = await ChatClient.readLastLoginHints();
    if ((hints.base?.trim().isNotEmpty ?? false) ||
        (hints.username?.trim().isNotEmpty ?? false)) {
      return true;
    }
  } catch (_) {}
  try {
    const storage = FlutterSecureStorage();
    final recent = await storage.read(key: 'web_recent_servers');
    if (recent != null && recent.trim().isNotEmpty && recent.trim() != '[]') {
      return true;
    }
  } catch (_) {}
  return false;
}

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final hasExistingUserData = await _detectExistingUserData();
  await AppLocaleController.instance.init(
    hasExistingUserData: hasExistingUserData,
  );
  if (kLocalPreview) {
    // The local preview can use an installed CJK font without a font CDN.
    try {
      final font = await http.readBytes(Uri.base.resolve('demo-font.ttf'));
      await (FontLoader(
        'Demo SC',
      )..addFont(Future.value(ByteData.sublistView(font)))).load();
    } catch (_) {
      // Fall back to Flutter font selection on other machines.
    }
  }
  try {
    await LibSignal.init();
  } catch (error) {
    debugPrint('LibSignal.init: $error');
    runApp(
      MaterialApp(
        locale: AppLocaleController.instance.locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        home: Scaffold(
          body: Center(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Text(
                appL10n.errWasmInitFailed,
                textAlign: TextAlign.center,
              ),
            ),
          ),
        ),
      ),
    );
    return;
  }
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
        final needsSetup =
            showLanguageSetup ??
            AppLocaleController.instance.needsFirstLaunchSelection;
        return MaterialApp(
          title: kAppName,
          debugShowCheckedModeBanner: false,
          locale: AppLocaleController.instance.locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.teal,
              brightness: Brightness.light,
            ),
            fontFamilyFallback: kLocalPreview ? const ['Demo SC'] : null,
            useMaterial3: true,
          ),
          darkTheme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: Colors.teal,
              brightness: Brightness.dark,
            ),
            fontFamilyFallback: kLocalPreview ? const ['Demo SC'] : null,
            useMaterial3: true,
          ),
          themeMode: ThemeMode.system,
          builder: (context, child) {
            return _PrivacyCover(child: child ?? const SizedBox.shrink());
          },
          home: needsSetup
              ? const LanguageSelectionPage()
              : const LoginPage(),
        );
      },
    );
  }
}

/// Cover every route, including dialogs, when the browser hides the page.
class _PrivacyCover extends StatefulWidget {
  const _PrivacyCover({required this.child});
  final Widget child;
  @override
  State<_PrivacyCover> createState() => _PrivacyCoverState();
}

class _PrivacyCoverState extends State<_PrivacyCover> {
  late final AppLifecycleListener _listener;
  bool _hidden = false;

  @override
  void initState() {
    super.initState();
    _listener = AppLifecycleListener(
      onHide: () => setState(() => _hidden = true),
      onShow: () => setState(() => _hidden = false),
    );
  }

  @override
  void dispose() {
    _listener.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Stack(
    children: [
      widget.child,
      if (_hidden)
        Positioned.fill(
          child: Material(
            color: Theme.of(context).colorScheme.surface,
            child: const Center(child: Icon(Icons.lock_outline, size: 48)),
          ),
        ),
    ],
  );
}
