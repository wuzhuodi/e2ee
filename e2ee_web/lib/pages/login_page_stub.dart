import 'package:material_ui/material_ui.dart';

/// VM-test stub for [LoginPage] so [LanguageSelectionPage] can be widget-tested
/// on the Dart VM without pulling in browser-only `package:web` imports.
class LoginPage extends StatelessWidget {
  const LoginPage({super.key});

  @override
  Widget build(BuildContext context) => const Scaffold(body: SizedBox.shrink());
}
