import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:flutter/foundation.dart';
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

/// 跨平台加密聊天记录存储（由 VaultSession 内存态 db_subkey 驱动，绝不持久化明文库密钥）。
///
/// - Android / iOS：SQLCipher（整库加密，原生支持）
/// - Windows / Linux / macOS：sqflite_common_ffi + 逐字段 AES-256-GCM-SIV 加密
class ChatDatabase {
  ChatDatabase._(this._impl);

  final _ChatDbImpl _impl;

  static bool get _usesFfi =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  static Future<String> _dbPath(String username) async {
    if (_usesFfi) {
      sqfliteFfiInit();
      return p.join(
        await databaseFactoryFfi.getDatabasesPath(),
        'chat_$username.db',
      );
    }
    return p.join(await sqlcipher.getDatabasesPath(), 'chat_$username.db');
  }

  /// 使用解锁态派生的 db_subkey 打开（或创建）加密数据库。
  static Future<ChatDatabase> open(
    String username, {
    required Uint8List dbSubkey,
    required String dbSubkeyHex,
  }) async {
    final path = await _dbPath(username);
    if (_usesFfi) {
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
      return ChatDatabase._(_FfiImpl(db, Uint8List.fromList(dbSubkey)));
    }

    // Android / iOS：SQLCipher 整库加密
    final db = await sqlcipher.openDatabase(
      path,
      password: dbSubkeyHex,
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

  /// 将旧版明文 db_key 加密的数据库平滑重加密到新的 HKDF 派生 db_subkey。
  static Future<void> migrateLegacyDatabase(
    String username, {
    required String legacyKeyHex,
    required Uint8List newDbSubkey,
    required String newDbSubkeyHex,
  }) async {
    final path = await _dbPath(username);
    if (!await File(path).exists()) return;

    if (_usesFfi) {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(path);
      final oldKey = _hexToBytes(legacyKeyHex);
      final oldCipher = Aes256GcmSiv(key: oldKey);
      final newCipher = Aes256GcmSiv(key: newDbSubkey);
      try {
        final rows = await db.query(
          'messages',
          columns: ['id', 'peer_id', 'direction', 'ciphertext', 'timestamp'],
        );
        await db.transaction((txn) async {
          for (final r in rows) {
            final id = r['id'] as int;
            final peerId = r['peer_id'] as String? ?? '';
            final dir = r['direction'] as int? ?? 0;
            final ts = r['timestamp'] as int? ?? 0;
            final ct = r['ciphertext'] as String?;
            if (ct == null || ct.isEmpty) continue;
            try {
              final aad = _dbRowAad(peerId, dir, ts);
              final plain = _decryptWith(oldCipher, ct, aad: aad);
              final reEncrypted = _encryptWith(newCipher, plain, aad: aad);
              await txn.update(
                'messages',
                {'ciphertext': reEncrypted},
                where: 'id = ?',
                whereArgs: [id],
              );
            } catch (e) {
              debugPrint('迁移单条消息失败(id=$id): $e');
            }
          }
        });
      } finally {
        oldKey.fillRange(0, oldKey.length, 0);
        await db.close();
      }
      return;
    }

    // Android / iOS SQLCipher：使用 PRAGMA rekey 就地更换数据库密钥
    final db = await sqlcipher.openDatabase(path, password: legacyKeyHex);
    try {
      final safeHex = newDbSubkeyHex.replaceAll("'", "''");
      await db.rawQuery("PRAGMA rekey = '$safeHex'");
    } finally {
      await db.close();
    }
  }

  /// 物理删除该用户的聊天数据库文件（含 -wal 与 -shm 附属文件）。
  static Future<void> deleteDatabaseFiles(String username) async {
    final basePath = await _dbPath(username);
    for (final suffix in const ['', '-wal', '-shm', '-journal']) {
      final file = File('$basePath$suffix');
      try {
        if (await file.exists()) {
          await file.delete();
        }
      } catch (e) {
        debugPrint('删除数据库文件失败($basePath$suffix): $e');
      }
    }
  }

  /// 是否存在指定命名空间的本地数据库文件。
  static Future<bool> databaseExists(String storageId) async {
    try {
      return await File(await _dbPath(storageId)).exists();
    } catch (_) {
      return false;
    }
  }

  /// 将旧命名空间的数据库文件（含附属文件）重命名到新命名空间；目标已存在时不覆盖。
  static Future<void> renameDatabaseFiles(String fromId, String toId) async {
    final fromBase = await _dbPath(fromId);
    final toBase = await _dbPath(toId);
    if (await File(toBase).exists()) return;
    for (final suffix in const ['', '-wal', '-shm', '-journal']) {
      final src = File('$fromBase$suffix');
      try {
        if (await src.exists()) {
          await src.rename('$toBase$suffix');
        }
      } catch (e) {
        debugPrint('迁移数据库文件失败($fromBase$suffix): $e');
      }
    }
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

  /// 删除指定会话（单聊 peer 或群聊 `group:<id>`）的全部本地历史消息。
  Future<void> deletePeerMessages(String peer) =>
      _impl.deletePeerMessages(peer);

  /// 清空本地数据库中的全部聊天记录（含所有单聊与群聊会话名称）。
  Future<void> clearAllMessages() => _impl.clearAllMessages();

  /// 锁定数据库：关闭连接并清零内存中的密钥副本。
  Future<void> lock() => _impl.lock();

  Future<void> close() => _impl.lock();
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

  Future<void> deletePeerMessages(String peer);

  Future<void> clearAllMessages();

  Future<void> lock();
}

// ---------------------------------------------------------------------------
// SQLCipher 实现（Android / iOS，整库加密）
// ---------------------------------------------------------------------------
class _SqlCipherImpl implements _ChatDbImpl {
  _SqlCipherImpl(this._db);

  final sqlcipher.Database _db;
  bool _closed = false;

  @override
  Future<int> insertMessage({
    required String peer,
    required bool outgoing,
    required String text,
  }) async {
    if (_closed) throw StateError('数据库已锁定');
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
    if (_closed) throw StateError('数据库已锁定');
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
    if (_closed) throw StateError('数据库已锁定');
    final rows = await _db.rawQuery(
      'SELECT peer_id FROM messages GROUP BY peer_id ORDER BY MAX(timestamp) DESC',
    );
    return rows.map((r) => r['peer_id'] as String).toList();
  }

  @override
  Future<void> deletePeerMessages(String peer) async {
    if (_closed) throw StateError('数据库已锁定');
    await _db.delete('messages', where: 'peer_id = ?', whereArgs: [peer]);
  }

  @override
  Future<void> clearAllMessages() async {
    if (_closed) throw StateError('数据库已锁定');
    await _db.delete('messages');
  }

  @override
  Future<void> lock() async {
    if (_closed) return;
    _closed = true;
    await _db.close();
  }
}

// ---------------------------------------------------------------------------
// FFI 实现（Windows / Linux / macOS，逐字段 AES-GCM-SIV 加密）
// ---------------------------------------------------------------------------
class _FfiImpl implements _ChatDbImpl {
  _FfiImpl(this._db, this._keyBytes) : _cipher = Aes256GcmSiv(key: _keyBytes);

  final Database _db;
  final Uint8List _keyBytes;
  Aes256GcmSiv? _cipher;
  bool _closed = false;

  Aes256GcmSiv get _activeCipher {
    if (_closed || _cipher == null) throw StateError('数据库已锁定');
    return _cipher!;
  }

  @override
  Future<int> insertMessage({
    required String peer,
    required bool outgoing,
    required String text,
  }) async {
    final dir = outgoing ? 0 : 1;
    final ts = DateTime.now().millisecondsSinceEpoch;
    final aad = _dbRowAad(peer, dir, ts);
    return _db.insert('messages', {
      'peer_id': peer,
      'direction': dir,
      'ciphertext': _encryptWith(_activeCipher, text, aad: aad),
      'timestamp': ts,
    });
  }

  @override
  Future<List<StoredMessage>> loadMessages(
    String peer, {
    int limit = 50,
    int? beforeId,
  }) async {
    final cipher = _activeCipher;
    final rows = await _db.query(
      'messages',
      where: beforeId == null ? 'peer_id = ?' : 'peer_id = ? AND id < ?',
      whereArgs: beforeId == null ? [peer] : [peer, beforeId],
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.reversed.map((r) {
      final ct = r['ciphertext'] as String?;
      final peerId = r['peer_id'] as String;
      final dir = r['direction'] as int;
      final ts = r['timestamp'] as int;
      String text;
      try {
        text = ct == null
            ? ''
            : _decryptWith(cipher, ct, aad: _dbRowAad(peerId, dir, ts));
      } catch (e) {
        text = '[解密失败]';
        debugPrint('消息解密失败: $e');
      }
      return StoredMessage(
        id: r['id'] as int?,
        peer: peerId,
        outgoing: dir == 0,
        text: text,
        time: DateTime.fromMillisecondsSinceEpoch(ts),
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
    if (_closed) throw StateError('数据库已锁定');
    final rows = await _db.rawQuery(
      'SELECT peer_id FROM messages GROUP BY peer_id ORDER BY MAX(timestamp) DESC',
    );
    return rows.map((r) => r['peer_id'] as String).toList();
  }

  @override
  Future<void> deletePeerMessages(String peer) async {
    if (_closed) throw StateError('数据库已锁定');
    await _db.delete('messages', where: 'peer_id = ?', whereArgs: [peer]);
  }

  @override
  Future<void> clearAllMessages() async {
    if (_closed) throw StateError('数据库已锁定');
    await _db.delete('messages');
  }

  @override
  Future<void> lock() async {
    if (_closed) return;
    _closed = true;
    _cipher = null;
    _keyBytes.fillRange(0, _keyBytes.length, 0);
    await _db.close();
  }
}

Uint8List _hexToBytes(String hex) {
  final out = Uint8List(hex.length ~/ 2);
  for (var i = 0; i < out.length; i++) {
    out[i] = int.parse(hex.substring(i * 2, i * 2 + 2), radix: 16);
  }
  return out;
}

const String _dbCipherV2Prefix = 'v2:';

Uint8List _dbRowAad(String peerId, int direction, int timestamp) =>
    Uint8List.fromList(utf8.encode('e2ee/db/v2/$peerId|$direction|$timestamp'));

String _encryptWith(
  Aes256GcmSiv cipher,
  String plaintext, {
  required Uint8List aad,
}) {
  final r = Random.secure();
  final nonce = Uint8List.fromList(List.generate(12, (_) => r.nextInt(256)));
  final ct = cipher.encrypt(
    plaintext: Uint8List.fromList(utf8.encode(plaintext)),
    nonce: nonce,
    associatedData: aad,
  );
  final out = Uint8List(12 + ct.length);
  out.setRange(0, 12, nonce);
  out.setRange(12, out.length, ct);
  return '$_dbCipherV2Prefix${base64Encode(out)}';
}

String _decryptWith(
  Aes256GcmSiv cipher,
  String encoded, {
  required Uint8List aad,
}) {
  final isV2 = encoded.startsWith(_dbCipherV2Prefix);
  final raw = base64Decode(
    isV2 ? encoded.substring(_dbCipherV2Prefix.length) : encoded,
  );
  final nonce = Uint8List.fromList(raw.sublist(0, 12));
  final ct = Uint8List.fromList(raw.sublist(12));
  final pt = cipher.decrypt(
    ciphertext: ct,
    nonce: nonce,
    associatedData: isV2 ? aad : Uint8List(0),
  );
  return utf8.decode(pt);
}
