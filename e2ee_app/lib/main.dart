import 'dart:async';

import 'package:flutter/material.dart';
import 'package:libsignal/libsignal.dart';

import 'app_info.dart';
import 'pages/login_page.dart';
import 'temp_cleanup.dart';
import 'window_prefs.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await LibSignal.init();
  unawaited(TempPreviewCleaner.purgeAll());
  unawaited(WindowCloseBehavior.applySaved());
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
      home: const LoginPage(),
    );
  }
}
