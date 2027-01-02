import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'app_info.dart';
import 'l10n/app_locale.dart';
import 'pages/connect_page.dart';
import 'pages/dashboard_page.dart';
import 'pages/language_selection_page.dart';
import 'profile_store.dart';
import 'ssh_admin_controller.dart';
import 'update_checker.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  var hasExistingUserData = false;
  try {
    final store = ProfileStore();
    final profiles = await store.loadProfiles();
    final lastId = await store.loadLastProfileId();
    hasExistingUserData = profiles.isNotEmpty || lastId != null;
  } catch (_) {
    hasExistingUserData = false;
  }
  await AppLocaleController.instance.init(
    hasExistingUserData: hasExistingUserData,
  );
  runApp(const E2eeAdminApp());
}

class E2eeAdminApp extends StatefulWidget {
  const E2eeAdminApp({super.key, this.showLanguageSetup});

  final bool? showLanguageSetup;

  @override
  State<E2eeAdminApp> createState() => _E2eeAdminAppState();
}

class _E2eeAdminAppState extends State<E2eeAdminApp> {
  final _controller = SshAdminController();
  final _navigatorKey = GlobalKey<NavigatorState>();
  bool _languageSelectionDone = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(UpdateChecker.checkOnStartupIfNeeded(_navigatorKey));
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppLocaleController.instance,
      builder: (context, _) {
        final localeCtrl = AppLocaleController.instance;
        final fontFamily =
            localeCtrl.isChinese ? 'Microsoft YaHei UI' : 'Segoe UI';
        const fontFamilyFallback = ['Microsoft YaHei UI'];

        final shouldShowLanguageSetup = !_languageSelectionDone &&
            (widget.showLanguageSetup ?? localeCtrl.needsFirstLaunchSelection);

        return MaterialApp(
          navigatorKey: _navigatorKey,
          title: kAdminAppName,
          debugShowCheckedModeBanner: false,
          locale: localeCtrl.locale,
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: AppLocalizations.localizationsDelegates,
          themeMode: ThemeMode.system,
          theme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF006A60),
              brightness: Brightness.light,
            ),
            fontFamily: fontFamily,
            fontFamilyFallback: fontFamilyFallback,
          ),
          darkTheme: ThemeData(
            useMaterial3: true,
            colorScheme: ColorScheme.fromSeed(
              seedColor: const Color(0xFF006A60),
              brightness: Brightness.dark,
            ),
            fontFamily: fontFamily,
            fontFamilyFallback: fontFamilyFallback,
          ),
          home: shouldShowLanguageSetup
              ? LanguageSelectionPage(
                  onCompleted: () {
                    if (mounted) {
                      setState(() => _languageSelectionDone = true);
                    }
                  },
                )
              : ListenableBuilder(
                  listenable: _controller,
                  builder: (context, _) {
                    if (_controller.isReady) {
                      return DashboardPage(controller: _controller);
                    }
                    return ConnectPage(controller: _controller);
                  },
                ),
        );
      },
    );
  }
}
