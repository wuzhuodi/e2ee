import 'dart:convert';
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:libsignal/libsignal.dart';

import 'db_crypto.dart';
import 'l10n/app_locale.dart';
export 'db_crypto.dart' show StoredMessage;

@JS('chatStorage')
external JSPromise<JSString> _storage(
  String id,
  String operation,
  String params,
);

/// Only ciphertext and blinded peer tags cross the IndexedDB bridge.
class ChatDatabase {
  ChatDatabase._(this.id, Uint8List key)
    : _cipher = Aes256GcmSiv(key: key),
      _indexKey = derivePeerIndexKey(key);

  final String id;
  Aes256GcmSiv? _cipher;
  final Uint8List _indexKey;
  Aes256GcmSiv get _active =>
      _cipher ?? (throw StateError(appL10n.errDbLocked));
  int get plaintextMigrationFailureCount => 0;

  static Future<ChatDatabase> open(
    String username, {
    required Uint8List dbSubkey,
    required String dbSubkeyHex,
  }) async {
    await _storage(username, 'open', '{}').toDart;
    return ChatDatabase._(username, dbSubkey);
  }

  static Future<void> deleteDatabaseFiles(String id) async {
    await _storage(id, 'delete', '{}').toDart;
  }

  Future<dynamic> _run(String op, Map<String, Object?> args) async {
    _active;
    final result = await _storage(id, op, jsonEncode(args)).toDart;
    _active;
    return jsonDecode(result.toDart);
  }

  Future<int> insertMessage({
    required String peer,
    required bool outgoing,
    required String text,
  }) async {
    final cipher = _active;
    final tag = hmacPeerTag(_indexKey, peer);
    final ts = DateTime.now().millisecondsSinceEpoch;
    final dir = outgoing ? 0 : 1;
    return await _run('insert', {
      'tag': tag,
      'ts': ts,
      'dir': dir,
      'peer': encryptWith(cipher, peer, aad: peerFieldAad(tag, dir, ts)),
      'body': encryptWith(cipher, text, aad: dbRowAadV3(tag, dir, ts)),
    }) as int;
  }

  Future<List<StoredMessage>> loadMessages(
    String peer, {
    int limit = 50,
    int? beforeId,
  }) async {
    final tag = hmacPeerTag(_indexKey, peer);
    final rows = await _run('page', {
      'tag': tag,
      'limit': limit,
      'before': beforeId,
    }) as List;
    return rows.reversed.map((row) {
      final int dir = row['dir'], ts = row['ts'];
      return StoredMessage(
        id: row['id'],
        peer: peer,
        outgoing: dir == 0,
        time: DateTime.fromMillisecondsSinceEpoch(ts),
        text: decryptWith(_active, row['body'], aad: dbRowAadV3(tag, dir, ts)),
      );
    }).toList();
  }

  Future<StoredMessage?> loadLastMessage(String peer) async =>
      (await loadMessages(peer, limit: 1)).firstOrNull;

  Future<List<String>> getPeers() async {
    final rows = await _run('peers', {}) as List;
    return rows
        .map(
          (r) => decryptWith(
            _active,
            r['peer'],
            aad: peerFieldAad(r['tag'], r['dir'], r['ts']),
          ),
        )
        .toList();
  }

  Future<void> deletePeerMessages(String peer) async {
    await _run('remove', {'tag': hmacPeerTag(_indexKey, peer)});
  }

  Future<void> clearAllMessages() async {
    await _run('clear', {});
  }

  Future<void> lock() async {
    _cipher = null;
    _indexKey.fillRange(0, _indexKey.length, 0);
  }

  Future<void> close() => lock();
}
