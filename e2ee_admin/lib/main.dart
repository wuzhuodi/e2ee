import 'dart:async';

import 'package:material_ui/material_ui.dart';

import 'app_info.dart';
import 'pages/connect_page.dart';
import 'pages/dashboard_page.dart';
import 'ssh_admin_controller.dart';
import 'update_checker.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const E2eeAdminApp());
}

class E2eeAdminApp extends StatefulWidget {
  const E2eeAdminApp({super.key});

  @override
  State<E2eeAdminApp> createState() => _E2eeAdminAppState();
}

class _E2eeAdminAppState extends State<E2eeAdminApp> {
  final _controller = SshAdminController();
  final _navigatorKey = GlobalKey<NavigatorState>();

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
    return MaterialApp(
      navigatorKey: _navigatorKey,
      title: kAdminAppName,
      debugShowCheckedModeBanner: false,
      themeMode: ThemeMode.system,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF006A60),
          brightness: Brightness.light,
        ),
        fontFamily: 'Microsoft YaHei UI',
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF006A60),
          brightness: Brightness.dark,
        ),
        fontFamily: 'Microsoft YaHei UI',
      ),
      home: ListenableBuilder(
        listenable: _controller,
        builder: (context, _) {
          if (_controller.isConnected) {
            return DashboardPage(controller: _controller);
          }
          return ConnectPage(controller: _controller);
        },
      ),
    );
  }
}
