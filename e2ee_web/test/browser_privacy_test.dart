import 'dart:typed_data';

import 'package:e2ee_web/api.dart';
import 'package:e2ee_web/image_utils.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('attachment downloads check the declared size and accept small bodies', () async {
    const attachmentId = '0123456789abcdef0123456789abcdef';
    var oversized = true;
    await http.runWithClient(() async {
      final api = Api('https://example.test', 'test-token');
      await expectLater(api.downloadAttachment(attachmentId), throwsFormatException);
      oversized = false;
      expect(await api.downloadAttachment(attachmentId), [1, 2, 3]);
    }, () => MockClient.streaming((request, _) async => http.StreamedResponse(
      Stream.value([1, 2, 3]), 200,
      contentLength: oversized ? 50 * 1024 * 1024 + 1 : null,
    )));
  });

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

  test('M-11: rejects decompression bomb PNG header exceeding 40 MP before decoding', () async {
    final bomb100mp = Uint8List.fromList([
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
      0x00, 0x00, 0x00, 0x0D,
      0x49, 0x48, 0x44, 0x52,
      0x00, 0x00, 0x27, 0x10, // width = 10000
      0x00, 0x00, 0x27, 0x10, // height = 10000
      0x08, 0x02, 0x00, 0x00, 0x00,
      0x00, 0x00, 0x00, 0x00,
    ]);
    await expectLater(
      () => prepareImageForSending(bomb100mp, filename: 'bomb100.png'),
      throwsFormatException,
    );
    final bomb400mp = Uint8List.fromList([
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
      0x00, 0x00, 0x00, 0x0D,
      0x49, 0x48, 0x44, 0x52,
      0x00, 0x00, 0x4E, 0x20, // width = 20000
      0x00, 0x00, 0x4E, 0x20, // height = 20000
      0x08, 0x02, 0x00, 0x00, 0x00,
      0x00, 0x00, 0x00, 0x00,
    ]);
    await expectLater(
      () => prepareImageForSending(bomb400mp, filename: 'bomb400.png'),
      throwsFormatException,
    );
  });
}

