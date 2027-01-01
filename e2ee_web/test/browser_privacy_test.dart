import 'package:e2ee_web/api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  for (final policy in [
    'force_prevent_screen_recording',
    'force_prevent_screenshot',
  ]) {
    test('saved sessions cannot unlock with $policy enabled', () async {
      await http.runWithClient(
        () async {
          final api = Api('https://example.test', 'saved-token');
          try {
            await expectLater(
              api.verifyWebScreenPolicy(),
              throwsA(
                isA<ApiException>().having((e) => e.statusCode, 'status', 426),
              ),
            );
          } finally {
            api.close();
          }
        },
        () => MockClient((request) async {
          expect(request.url.path, '/api/server-config');
          return http.Response('{"$policy":true}', 200);
        }),
      );
    });
  }
}

