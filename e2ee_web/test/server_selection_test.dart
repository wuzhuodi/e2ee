import 'dart:convert';

import 'package:e2ee_web/account_storage.dart';
import 'package:e2ee_web/api.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('Login, REST and WSS keep the selected origin, port and path', () async {
    const base = 'https://chat.example.test:9443/team';
    final requests = <String>[];
    await http.runWithClient(
      () async {
        final api = await Api.login(' $base/// ', 'sam', 'test-only');
        expect(api.base, base);
        expect(
          api.socketUri.toString(),
          'wss://chat.example.test:9443/team/ws',
        );
        expect(api.socketUri.hasQuery, isFalse);
        await api.listGroups();
        api.close();
      },
      () => MockClient((request) async {
        requests.add(request.url.toString());
        expect(request.followRedirects, isFalse);
        if (request.method == 'POST') {
          expect(request.headers.containsKey('Authorization'), isFalse);
          expect(jsonDecode(request.body)['username'], 'sam');
          return http.Response('{"token":"test"}', 200);
        }
        expect(request.headers['Authorization'], 'Bearer test');
        return http.Response('[]', 200);
      }),
    );
    expect(requests, ['$base/api/login', '$base/api/groups']);
  });

  test(
    'Bare hostnames default to HTTPS and malformed or non-HTTPS addresses fail before login',
    () {
      expect(Api.serverBase('host.test'), 'https://host.test');
      expect(
        Api.serverBase(' chat.example.test:9443/team/// '),
        'https://chat.example.test:9443/team',
      );
      expect(Api.serverBase('HTTPS://A.TEST/'), 'https://a.test');
      for (final raw in [
        '',
        '://a.test',
        '//a.test',
        'ws://a.test',
        'ftp://a.test',
        'http://127.0.0.1:8000',
        'http://a.test',
        'javascript:alert(1)',
        'https://',
        'https://a.test:99999',
        'https://a.test?x=1',
        'https://a.test/path#x',
        'https://user:pass@a.test',
        'user:pass@a.test',
        'https://a test',
        'a test',
      ]) {
        expect(() => Api.serverBase(raw), throwsFormatException, reason: raw);
      }
    },
  );

  test('User history belongs only to its own endpoint', () {
    String id(String url, [String user = 'sam']) =>
        accountStorageId(Api.serverBase(url), user);
    final account = id('https://a.test');
    expect(account, id('a.test'));
    expect(account, id('https://A.test:443///'));
    expect(account, isNot(id('https://a.test/team')));
    expect(account, isNot(id('https://b.test')));
    expect(account, isNot(id('https://a.test', 'lee')));
    expect(
      Api.clientCapabilities,
      isNot(contains('split_force_screen_security')),
    );
  });
}
