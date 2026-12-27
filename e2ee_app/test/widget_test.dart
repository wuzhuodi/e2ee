import 'package:e2ee_app/main.dart';
import 'package:e2ee_app/pages/login_page.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('MyApp renders LoginPage without crashing', (tester) async {
    await tester.pumpWidget(const MyApp());
    expect(find.byType(MyApp), findsOneWidget);
    expect(find.byType(LoginPage), findsOneWidget);
  });
}
