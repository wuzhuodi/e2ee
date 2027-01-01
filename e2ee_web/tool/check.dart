// Separate browser test entry point. Run on a different origin from the app.
import 'dart:convert';
import 'dart:typed_data';

import 'package:e2ee_web/account_storage.dart';
import 'package:e2ee_web/api.dart';
import 'package:e2ee_web/attachment_crypto.dart';
import 'package:e2ee_web/crypto.dart';
import 'package:e2ee_web/db.dart';
import 'package:e2ee_web/stores.dart';
import 'package:e2ee_web/vault.dart';
import 'package:flutter/widgets.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:libsignal/libsignal.dart';
import 'package:web/web.dart' as web;

void expect(bool ok, String name) {
  if (!ok) throw StateError(name);
}

void report(String message) {
  web.document.getElementById('startup')!.textContent = message;
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  var step = 'initialization';
  final ns = 'test_${DateTime.now().microsecondsSinceEpoch}';
  final aliceId = accountStorageId('https://a.invalid', ns);
  final bobId = accountStorageId('https://b.invalid', ns);
  final vault = VaultManager();
  try {
    await LibSignal.init();
    report(step = 'Server address + mock login');
    expect(aliceId != bobId, 'server isolation');
    for (final value in [
      'http://localhost',
      'https://user@a.invalid',
      'https://a.invalid?token=a',
      'file:///tmp',
      'https://a.invalid#abc',
      'https://',
    ]) {
      try {
        Api.serverBase(value);
        throw StateError('invalid server accepted');
      } on FormatException {
        // Expected invalid input.
      }
    }
    final selected = Api.serverBase(' HTTPS://B.invalid:9443/chat/// ');
    expect(selected == 'https://b.invalid:9443/chat', 'normalization');
    final api = await http.runWithClient(
      () => Api.login(selected, 'tester', 'test-only'),
      () => MockClient((req) async {
        expect(
          req.url.toString() == 'https://b.invalid:9443/chat/api/login',
          'login URL',
        );
        expect(jsonDecode(req.body)['username'] == 'tester', 'body');
        return http.Response('{"token":"test"}', 200);
      }),
    );
    expect(
      api.socketUri.toString() == 'wss://b.invalid:9443/chat/ws',
      'websocket URL',
    );
    expect(api.base == selected && api.token == 'test', 'selected endpoint');
    report(step = 'Attachments');
    final bytes = Uint8List.fromList(utf8.encode('附件'));
    for (final encrypted in [
      await encryptAttachmentBytesAsync(bytes),
      encryptAttachmentChunkedBytes(bytes),
    ]) {
      final restored = await decryptAttachmentBytesAutoAsync(
        ciphertext: encrypted.ciphertext,
        keyBase64: encrypted.keyBase64,
        nonceBase64: encrypted.nonceBase64,
      );
      expect(utf8.decode(restored) == '附件', 'attachment round-trip');
    }
    report(step = 'Vault creation');
    final session = await vault.createVault(aliceId, ns);
    report(step = 'IndexedDB');
    Future<ChatDatabase> open(VaultSession s) => ChatDatabase.open(
      aliceId,
      dbSubkey: s.dbSubkey,
      dbSubkeyHex: s.dbSubkeyHex,
    );
    final db = await open(session);
    await db.insertMessage(peer: 'bob', outgoing: true, text: 'first');
    await db.insertMessage(peer: 'other', outgoing: false, text: 'other');
    final id = await db.insertMessage(
      peer: 'bob',
      outgoing: false,
      text: 'latest',
    );
    expect(
      (await db.loadMessages('bob', beforeId: id, limit: 1)).single.text ==
          'first',
      'pagination',
    );
    expect((await db.getPeers()).length == 2, 'peers');
    await db.lock();
    session.lock();
    report(step = 'Vault unlock + PIN');
    final unlocked = await vault.unlock(aliceId, ns);
    final reopened = await open(unlocked);
    expect((await reopened.loadLastMessage('bob'))?.text == 'latest', 'reopen');
    await reopened.deletePeerMessages('bob');
    expect((await reopened.getPeers()).single == 'other', 'remove');
    await reopened.clearAllMessages();
    expect((await reopened.getPeers()).isEmpty, 'clear');
    await reopened.close();
    await vault.enablePinUnlock(aliceId, ns, '123456');
    final pinned = await vault.unlockWithPin(aliceId, '123456');
    expect(unlocked.dbSubkeyHex == pinned.dbSubkeyHex, 'PIN');
    pinned.lock();
    SignalStoreKeyRing.setKey(unlocked.signalSubkey);
    report(step = 'Signal key bundles');
    final alice = await CryptoSession.create('alice', storageId: aliceId);
    final bob = await CryptoSession.create('bob', storageId: bobId);
    final bundle = await bob.generateBundle(ecOpkCount: 1, kyberOpkCount: 1);
    report(step = 'Signal session');
    await alice.establishSession('bob', bundle);
    report(step = 'Signal messages');
    final first = await alice.encrypt('bob', '你好');
    expect(await bob.decrypt('alice', first) == '你好', 'first message');
    final reply = await bob.encrypt('alice', 'hi');
    expect(await alice.decrypt('bob', reply) == 'hi', 'reply');
    unlocked.lock();
    report(
      'PASS · Server selection, mock login, attachments v1/v2, vault, PIN, IndexedDB, Signal round-trip',
    );
  } catch (error, stack) {
    report('FAIL · $step · $error');
    debugPrint('$step: $error $stack');
  } finally {
    SignalStoreKeyRing.clearKey();
    await ChatDatabase.deleteDatabaseFiles(aliceId);
    await vault.wipeVault(aliceId);
    await wipeUserKeys(aliceId);
    await wipeUserKeys(bobId);
  }
}
