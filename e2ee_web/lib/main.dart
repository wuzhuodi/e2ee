import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:libsignal/libsignal.dart';

import 'app_info.dart';
import 'pages/login_page.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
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
      const MaterialApp(
        home: Scaffold(
          body: Center(child: Text('加密模块加载失败，请检查浏览器是否支持 WebAssembly，并重新加载页面。')),
        ),
      ),
    );
    return;
  }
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
      home: const LoginPage(),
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
