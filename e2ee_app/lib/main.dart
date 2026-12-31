import 'dart:async';

import 'package:flutter/material.dart';
import 'package:libsignal/libsignal.dart';

import 'app_info.dart';
import 'pages/login_page.dart';
import 'screen_security.dart';
import 'temp_cleanup.dart';
import 'widgets/implicit_watermark.dart';
import 'window_prefs.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LibSignal.init();
  unawaited(TempPreviewCleaner.purgeAll());
  unawaited(WindowCloseBehavior.applySaved());
  unawaited(ScreenSecurity.applySaved());
  runApp(const MyApp());
}

class MyApp extends StatelessWidget {
  const MyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: kAppName,
      debugShowCheckedModeBanner: false,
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
                    child: const Center(
                      child: Padding(
                        padding: EdgeInsets.all(32),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.videocam_off_outlined, size: 56),
                            SizedBox(height: 16),
                            Text(
                              '检测到正在录屏或投屏，已自动隐藏聊天内容',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 16),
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
      home: const LoginPage(),
    );
  }
}
