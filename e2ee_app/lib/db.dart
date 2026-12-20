import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:libsignal/libsignal.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as sqlcipher;

/// 一条持久化的聊天消息。
class StoredMessage {
  StoredMessage({
    this.id,
    required this.peer,
    required this.outgoing,
    required this.text,
    required this.time,
  });

  final int? id;
  final String peer;
  final bool outgoing;
  final String text;
  final DateTime time;
}

/// 跨平台加密聊天记录存储。
///
/// - Android / iOS：SQLCipher（整库加密，原生支持）
/// - Windows / Linux / macOS：sqflite_common_ffi + 逐字段 AES-256-GCM-SIV 加密
///   （sqflite_sqlcipher 不支持 Windows）
///
/// 密钥均存于 flutter_secure_storage（Windows 上为 DPAPI，Android 为 Keystore，
/// iOS 为 Keychain）。
class ChatDatabase {
  ChatDatabase._(this._impl);

  final _ChatDbImpl _impl;

  static const _storage = FlutterSecureStorage();
  static const _legacyDbKeyName = 'db_key';
  static String _dbKeyFor(String username) => 'db_key_$username';

  /// 打开（或创建）加密数据库，并初始化表结构与索引。
  static Future<ChatDatabase> open(String username) async {
    final keyName = _dbKeyFor(username);
    var key = await _storage.read(key: keyName);
    if (key == null) {
      // 兼容旧版本共用 db_key，平滑迁移到按用户隔离的密钥名
      final legacy = await _storage.read(key: _legacyDbKeyName);
      key = legacy ?? _randomHex(32);
      await _storage.write(key: keyName, value: key);
    }

    if (!kIsWeb && (Platform.isWindows || Platform.isLinux)) {
      // Windows / Linux：普通 SQLite + 字段级加密
      sqfliteFfiInit();
      final path = p.join(await databaseFactoryFfi.getDatabasesPath(),
          'chat_$username.db');
      final db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 1,
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE messages (
                id        INTEGER PRIMARY KEY AUTOINCREMENT,
                peer_id   TEXT NOT NULL,
                direction INTEGER NOT NULL,
                ciphertext TEXT NOT NULL,
                timestamp INTEGER NOT NULL
              )
            ''');
            await db.execute(
              'CREATE INDEX idx_messages_peer_ts ON messages (peer_id, timestamp, id)',
            );
          },
          onOpen: (db) async {
            await db.execute(
              'CREATE INDEX IF NOT EXISTS idx_messages_peer_ts ON messages (peer_id, timestamp, id)',
            );
          },
        ),
      );
      return ChatDatabase._(_FfiImpl(db, key));
    }

    // Android / iOS：SQLCipher 整库加密
    final path = p.join(await sqlcipher.getDatabasesPath(), 'chat_$username.db');
    final db = await sqlcipher.openDatabase(
      path,
      password: key,
      version: 1,
      onCreate: (db, version) async {
        await db.execute('''
          CREATE TABLE messages (
            id        INTEGER PRIMARY KEY AUTOINCREMENT,
            peer_id   TEXT NOT NULL,
            direction INTEGER NOT NULL,
            plaintext TEXT NOT NULL,
            timestamp INTEGER NOT NULL
          )
        ''');
        await db.execute(
          'CREATE INDEX idx_messages_peer_ts ON messages (peer_id, timestamp, id)',
        );
      },
      onOpen: (db) async {
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_messages_peer_ts ON messages (peer_id, timestamp, id)',
        );
      },
    );
    return ChatDatabase._(_SqlCipherImpl(db));
  }

  Future<int> insertMessage({
    required String peer,
    required bool outgoing,
    required String text,
  }) =>
      _impl.insertMessage(peer: peer, outgoing: outgoing, text: text);

  Future<List<StoredMessage>> loadMessages(
    String peer, {
    int limit = 50,
    int? beforeId,
  }) =>
      _impl.loadMessages(peer, limit: limit, beforeId: beforeId);

  Future<StoredMessage?> loadLastMessage(String peer) =>
      _impl.loadLastMessage(peer);

  Future<List<String>> getPeers() => _impl.getPeers();

  Future<void> close() => _impl.close();

  static String _randomHex(int bytes) {
    final r = Random.secure();
    final buf = StringBuffer();
    for (var i = 0; i < bytes; i++) {
      buf.write(r.nextInt(256).toRadixString(16).padLeft(2, '0'));
    }
    return buf.toString();
  }
}

abstract class _ChatDbImpl {
  Future<int> insertMessage({
    required String peer,
    required bool outgoing,
    required String text,
  });

  Future<List<StoredMessage>> loadMessages(
    String peer, {
    int limit = 50,
    int? beforeId,
  });

  Future<StoredMessage?> loadLastMessage(String peer);

  Future<List<String>> getPeers();

  Future<void> close();
}

// ---------------------------------------------------------------------------
// SQLCipher 实现（Android / iOS，整库加密）
// ---------------------------------------------------------------------------
class _SqlCipherImpl implements _ChatDbImpl {
  _SqlCipherImpl(this._db);

  final sqlcipher.Database _db;

  @override
  Future<int> insertMessage({
    required String peer,
    required bool outgoing,
    required String text,
  }) async {
    return _db.insert('messages', {
      'peer_id': peer,
      'direction': outgoing ? 0 : 1,
      'plaintext': text,
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  @override
  Future<List<StoredMessage>> loadMessages(
    String peer, {
    int limit = 50,
    int? beforeId,
  }) async {
    final rows = await _db.query(
      'messages',
      where: beforeId == null ? 'peer_id = ?' : 'peer_id = ? AND id < ?',
      whereArgs: beforeId == null ? [peer] : [peer, beforeId],
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.reversed
        .map((r) => StoredMessage(
              id: r['id'] as int?,
              peer: r['peer_id'] as String,
              outgoing: (r['direction'] as int) == 0,
              text: r['plaintext'] as String,
              time: DateTime.fromMillisecondsSinceEpoch(r['timestamp'] as int),
            ))
        .toList();
  }

  @override
  Future<StoredMessage?> loadLastMessage(String peer) async {
    final rows = await loadMessages(peer, limit: 1);
    return rows.isEmpty ? null : rows.last;
  }

  @override
  Future<List<String>> getPeers() async {
    final rows = await _db.rawQuery(
      'SELECT peer_id FROM messages GROUP BY peer_id ORDER BY MAX(timestamp) DESC',
    );
    return rows.map((r) => r['peer_id'] as String).toList();
  }

  @override
  Future<void> close() => _db.close();
}

// ---------------------------------------------------------------------------
// FFI 实现（Windows / Linux，逐字段 AES-GCM-SIV 加密）
// ---------------------------------------------------------------------------
class _FfiImpl implements _ChatDbImpl {
  _FfiImpl(this._db, this._keyHex);

  final Database _db;
  final String _keyHex;

  late final Aes256GcmSiv _cipher =
      Aes256GcmSiv(key: Uint8List.fromList(_hexToBytes(_keyHex)));

  static Uint8List _hexToBytes(String hex) {
    final out = Uint8List(hex.length ~/ 2);
    for (var i = 0; i < out.length; i++) {
      out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
    }
    return out;
  }

  /// 加密：随机 12 字节 nonce + AES-GCM-SIV，返回 base64(nonce|ciphertext)
  String _encrypt(String plaintext) {
    final r = Random.secure();
    final nonce = Uint8List.fromList(List.generate(12, (_) => r.nextInt(256)));
    final ct = _cipher.encrypt(
      plaintext: Uint8List.fromList(utf8.encode(plaintext)),
      nonce: nonce,
      associatedData: Uint8List(0),
    );
    final out = Uint8List(12 + ct.length);
    out.setRange(0, 12, nonce);
    out.setRange(12, out.length, ct);
    return base64Encode(out);
  }

  String _decrypt(String encoded) {
    final raw = base64Decode(encoded);
    final nonce = Uint8List.fromList(raw.sublist(0, 12));
    final ct = Uint8List.fromList(raw.sublist(12));
    final pt = _cipher.decrypt(
      ciphertext: ct,
      nonce: nonce,
      associatedData: Uint8List(0),
    );
    return utf8.decode(pt);
  }

  @override
  Future<int> insertMessage({
    required String peer,
    required bool outgoing,
    required String text,
  }) async {
    return _db.insert('messages', {
      'peer_id': peer,
      'direction': outgoing ? 0 : 1,
      'ciphertext': _encrypt(text),
      'timestamp': DateTime.now().millisecondsSinceEpoch,
    });
  }

  @override
  Future<List<StoredMessage>> loadMessages(
    String peer, {
    int limit = 50,
    int? beforeId,
  }) async {
    final rows = await _db.query(
      'messages',
      where: beforeId == null ? 'peer_id = ?' : 'peer_id = ? AND id < ?',
      whereArgs: beforeId == null ? [peer] : [peer, beforeId],
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.reversed.map((r) {
      final ct = r['ciphertext'] as String?;
      String text;
      try {
        text = ct == null ? '' : _decrypt(ct);
      } catch (e) {
        text = '[解密失败]';
        debugPrint('消息解密失败: $e');
      }
      return StoredMessage(
        id: r['id'] as int?,
        peer: r['peer_id'] as String,
        outgoing: (r['direction'] as int) == 0,
        text: text,
        time: DateTime.fromMillisecondsSinceEpoch(r['timestamp'] as int),
      );
    }).toList();
  }

  @override
  Future<StoredMessage?> loadLastMessage(String peer) async {
    final rows = await loadMessages(peer, limit: 1);
    return rows.isEmpty ? null : rows.last;
  }

  @override
  Future<List<String>> getPeers() async {
    final rows = await _db.rawQuery(
      'SELECT peer_id FROM messages GROUP BY peer_id ORDER BY MAX(timestamp) DESC',
    );
    return rows.map((r) => r['peer_id'] as String).toList();
  }

  @override
  Future<void> close() => _db.close();
}
