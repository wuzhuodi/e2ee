import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:cryptography/dart.dart' as crypto_dart;
import 'package:flutter/foundation.dart';
import 'package:libsignal/libsignal.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';
import 'package:sqflite_sqlcipher/sqflite.dart' as sqlcipher;

import 'l10n/app_locale.dart';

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
/// - Windows / Linux / macOS：sqflite_common_ffi + 全列元数据保护：
///   * 消息正文与联系人名称均采用 `AES-256-GCM-SIV`（独立随机 Nonce + 行绑定 AAD）加密；
///   * 联系人索引采用从 `db_subkey` 派生的 `HMAC-SHA256` 确定性盲标签（`peer_tag`），磁盘不落任何明文用户名或群 ID；
///   * 强制开启 `PRAGMA secure_delete = ON`，并在首次迁移及清空历史时执行 `VACUUM` 擦除空闲页残留。
class ChatDatabase {
  ChatDatabase._(this._impl);

  final _ChatDbImpl _impl;

  static bool get _usesFfi =>
      !kIsWeb && (Platform.isWindows || Platform.isLinux || Platform.isMacOS);

  static String _safeDbFileStem(String username) {
    final sanitized = username
        .replaceAll(RegExp(r'[\\/:*?"<>|\x00-\x1F]'), '_')
        .replaceAll('..', '_')
        .trim();
    return sanitized.isEmpty ? 'default' : sanitized;
  }

  static Future<String> _dbPath(String username) async {
    final safeName = _safeDbFileStem(username);
    if (_usesFfi) {
      sqfliteFfiInit();
      return p.join(
        await databaseFactoryFfi.getDatabasesPath(),
        'chat_$safeName.db',
      );
    }
    return p.join(await sqlcipher.getDatabasesPath(), 'chat_$safeName.db');
  }

  /// 使用解锁态派生的 db_subkey 打开（或创建）加密数据库。
  static Future<ChatDatabase> open(
    String username, {
    required Uint8List dbSubkey,
    required String dbSubkeyHex,
    @visibleForTesting String? debugOverridePath,
    @visibleForTesting bool debugForceFfi = false,
  }) async {
    final useFfi = debugForceFfi || _usesFfi;
    final path = debugOverridePath ?? await _dbPath(username);
    if (useFfi) {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(
        path,
        options: OpenDatabaseOptions(
          version: 2,
          onConfigure: (db) async {
            await db.rawQuery('PRAGMA secure_delete = ON');
          },
          onCreate: (db, version) async {
            await db.execute('''
              CREATE TABLE messages (
                id         INTEGER PRIMARY KEY AUTOINCREMENT,
                peer_id    TEXT NOT NULL DEFAULT '',
                peer_tag   TEXT NOT NULL DEFAULT '',
                peer_enc   TEXT NOT NULL DEFAULT '',
                direction  INTEGER NOT NULL,
                ciphertext TEXT NOT NULL,
                timestamp  INTEGER NOT NULL
              )
            ''');
            await db.execute(
              'CREATE INDEX idx_messages_peertag_ts ON messages (peer_tag, timestamp, id)',
            );
          },
          onUpgrade: (db, oldVersion, newVersion) async {
            await _ensureFfiV2Columns(db);
          },
          onOpen: (db) async {
            await db.rawQuery('PRAGMA secure_delete = ON');
            await _ensureFfiV2Columns(db);
          },
        ),
      );
      final impl = _FfiImpl(db, Uint8List.fromList(dbSubkey));
      await impl.migratePlaintextPeersIfNeeded();
      return ChatDatabase._(impl);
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
        await db.rawQuery('PRAGMA secure_delete = ON');
        await db.execute(
          'CREATE INDEX IF NOT EXISTS idx_messages_peer_ts ON messages (peer_id, timestamp, id)',
        );
      },
    );
    return ChatDatabase._(_SqlCipherImpl(db));
  }

  static Future<void> _ensureFfiV2Columns(Database db) async {
    final info = await db.rawQuery('PRAGMA table_info(messages)');
    final cols = info.map((r) => r['name'] as String).toSet();
    if (!cols.contains('peer_tag')) {
      await db.execute(
        "ALTER TABLE messages ADD COLUMN peer_tag TEXT NOT NULL DEFAULT ''",
      );
    }
    if (!cols.contains('peer_enc')) {
      await db.execute(
        "ALTER TABLE messages ADD COLUMN peer_enc TEXT NOT NULL DEFAULT ''",
      );
    }
    await db.execute(
      'CREATE INDEX IF NOT EXISTS idx_messages_peertag_ts ON messages (peer_tag, timestamp, id)',
    );
  }

  /// 将旧版明文 db_key 加密的数据库平滑重加密到新的 HKDF 派生 db_subkey。
  /// 若任意一条消息解密失败，则自动回滚整个事务并抛出异常，确保调用方保留旧密钥防止历史消息丢失。
  static Future<void> migrateLegacyDatabase(
    String username, {
    required String legacyKeyHex,
    required Uint8List newDbSubkey,
    required String newDbSubkeyHex,
    @visibleForTesting String? debugOverridePath,
    @visibleForTesting bool debugForceFfi = false,
  }) async {
    final path = debugOverridePath ?? await _dbPath(username);
    if (!await File(path).exists()) return;

    if (debugForceFfi || _usesFfi) {
      sqfliteFfiInit();
      final db = await databaseFactoryFfi.openDatabase(path);
      final oldKey = _hexToBytes(legacyKeyHex);
      final oldIndexKey = _derivePeerIndexKey(oldKey);
      final newIndexKey = _derivePeerIndexKey(newDbSubkey);
      final oldCipher = Aes256GcmSiv(key: oldKey);
      final newCipher = Aes256GcmSiv(key: newDbSubkey);
      try {
        await db.rawQuery('PRAGMA secure_delete = ON');
        await _ensureFfiV2Columns(db);
        final rows = await db.query('messages');
        await db.transaction((txn) async {
          final failedIds = <int>[];
          for (final r in rows) {
            final id = r['id'] as int;
            final rawPeerId = r['peer_id'] as String? ?? '';
            final oldPeerTag = r['peer_tag'] as String? ?? '';
            final oldPeerEnc = r['peer_enc'] as String? ?? '';
            final dir = r['direction'] as int? ?? 0;
            final ts = r['timestamp'] as int? ?? 0;
            final ct = r['ciphertext'] as String?;
            if (ct == null || ct.isEmpty) continue;
            try {
              String plainPeer;
              String plainText;
              if (oldPeerTag.isNotEmpty && oldPeerEnc.isNotEmpty) {
                plainPeer = _decryptWith(
                  oldCipher,
                  oldPeerEnc,
                  aad: _peerFieldAad(oldPeerTag, dir, ts),
                );
                plainText = _decryptWith(
                  oldCipher,
                  ct,
                  aad: _dbRowAadV3(oldPeerTag, dir, ts),
                );
              } else {
                plainPeer = rawPeerId;
                plainText = _decryptWith(
                  oldCipher,
                  ct,
                  aad: _dbRowAadLegacy(rawPeerId, dir, ts),
                );
              }
              final newTag = _hmacPeerTag(newIndexKey, plainPeer);
              final newPeerEnc = _encryptWith(
                newCipher,
                plainPeer,
                aad: _peerFieldAad(newTag, dir, ts),
                prefix: _dbCipherV3Prefix,
              );
              final reEncrypted = _encryptWith(
                newCipher,
                plainText,
                aad: _dbRowAadV3(newTag, dir, ts),
                prefix: _dbCipherV3Prefix,
              );
              await txn.update(
                'messages',
                {
                  'peer_id': '',
                  'peer_tag': newTag,
                  'peer_enc': newPeerEnc,
                  'ciphertext': reEncrypted,
                },
                where: 'id = ?',
                whereArgs: [id],
              );
            } catch (e) {
              debugPrint('迁移单条消息失败(id=$id): $e');
              failedIds.add(id);
            }
          }
          if (failedIds.isNotEmpty) {
            throw StateError(
              appL10n.errDbMigrationFailed(failedIds.length),
            );
          }
        });
        await db.execute('VACUUM');
      } finally {
        oldKey.fillRange(0, oldKey.length, 0);
        oldIndexKey.fillRange(0, oldIndexKey.length, 0);
        newIndexKey.fillRange(0, newIndexKey.length, 0);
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

  /// 物理删除该用户的聊天数据库文件（含 -wal、-shm、-journal 附属文件）；主库或 WAL/SHM 删除失败会向上抛出。
  static Future<void> deleteDatabaseFiles(String username) async {
    final basePath = await _dbPath(username);
    Object? criticalError;
    for (final suffix in const ['', '-wal', '-shm', '-journal']) {
      final file = File('$basePath$suffix');
      try {
        if (await file.exists()) {
          await file.delete();
        }
      } catch (e) {
        debugPrint('删除数据库文件失败($basePath$suffix): $e');
        if (suffix != '-journal' && criticalError == null) {
          criticalError = e;
        }
      }
    }
    if (criticalError != null) {
      throw criticalError;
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

  /// 将旧命名空间的数据库文件（含附属文件）重命名到新命名空间；目标已存在时不覆盖，
  /// 主库或 -wal / -shm 任一重命名失败时尝试回滚已迁移文件并向上抛出。
  static Future<void> renameDatabaseFiles(String fromId, String toId) async {
    final fromBase = await _dbPath(fromId);
    final toBase = await _dbPath(toId);
    if (await File(toBase).exists()) return;
    // 若目标主库不存在但残留了前次异常中断遗留的孤儿附属文件，先清理再迁移，防止冲突或污染新库
    for (final orphanSuffix in const ['-wal', '-shm', '-journal']) {
      final orphan = File('$toBase$orphanSuffix');
      try {
        if (await orphan.exists()) {
          await orphan.delete();
        }
      } catch (e) {
        debugPrint('清理残留目标数据库附属文件失败($toBase$orphanSuffix): $e');
      }
    }
    final renamedSuffixes = <String>[];
    Object? criticalError;
    for (final suffix in const ['', '-wal', '-shm', '-journal']) {
      final src = File('$fromBase$suffix');
      try {
        if (await src.exists()) {
          await src.rename('$toBase$suffix');
          renamedSuffixes.add(suffix);
        }
      } catch (e) {
        debugPrint('迁移数据库文件失败($fromBase$suffix): $e');
        if (suffix != '-journal' && criticalError == null) {
          criticalError = e;
          break;
        }
      }
    }
    if (criticalError != null) {
      for (final suffix in renamedSuffixes.reversed) {
        try {
          final dst = File('$toBase$suffix');
          if (await dst.exists()) {
            await dst.rename('$fromBase$suffix');
          }
        } catch (rollbackErr) {
          debugPrint('回滚数据库文件迁移失败($toBase$suffix): $rollbackErr');
        }
      }
      throw criticalError;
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

  /// 最近一次桌面库明文 `peer_id` 自动迁移中因损坏而保留未迁移的记录条数（0 表示无异常）。
  int get plaintextMigrationFailureCount => _impl.plaintextMigrationFailureCount;

  /// 锁定数据库：关闭连接并清零内存中的密钥副本。
  Future<void> lock() => _impl.lock();

  Future<void> close() => _impl.lock();
}

abstract class _ChatDbImpl {
  int get plaintextMigrationFailureCount => 0;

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
  int get plaintextMigrationFailureCount => 0;

  @override
  Future<int> insertMessage({
    required String peer,
    required bool outgoing,
    required String text,
  }) async {
    if (_closed) throw StateError(appL10n.errDbLocked);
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
    if (_closed) throw StateError(appL10n.errDbLocked);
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
    if (_closed) throw StateError(appL10n.errDbLocked);
    final rows = await _db.rawQuery(
      'SELECT peer_id FROM messages GROUP BY peer_id ORDER BY MAX(timestamp) DESC',
    );
    return rows.map((r) => r['peer_id'] as String).toList();
  }

  @override
  Future<void> deletePeerMessages(String peer) async {
    if (_closed) throw StateError(appL10n.errDbLocked);
    await _db.delete('messages', where: 'peer_id = ?', whereArgs: [peer]);
  }

  @override
  Future<void> clearAllMessages() async {
    if (_closed) throw StateError(appL10n.errDbLocked);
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
// FFI 实现（Windows / Linux / macOS：HMAC 盲索引 + 联系人与正文全字段 AEAD + secure_delete）
// ---------------------------------------------------------------------------
class _FfiImpl implements _ChatDbImpl {
  _FfiImpl(this._db, this._keyBytes)
      : _cipher = Aes256GcmSiv(key: _keyBytes),
        _peerIndexKey = _derivePeerIndexKey(_keyBytes);

  final Database _db;
  final Uint8List _keyBytes;
  final Uint8List _peerIndexKey;
  Aes256GcmSiv? _cipher;
  bool _closed = false;

  Aes256GcmSiv get _activeCipher {
    if (_closed || _cipher == null) throw StateError(appL10n.errDbLocked);
    return _cipher!;
  }

  String _tagFor(String peer) {
    if (_closed) throw StateError(appL10n.errDbLocked);
    return _hmacPeerTag(_peerIndexKey, peer);
  }

  int lastPlaintextMigrationFailureCount = 0;

  @override
  int get plaintextMigrationFailureCount => lastPlaintextMigrationFailureCount;

  /// 打开现有 v1 桌面库时，自动将遗留的明文 `peer_id` 行就地迁移为 `peer_tag + peer_enc` 并执行 `VACUUM` 擦除旧页。
  Future<void> migratePlaintextPeersIfNeeded() async {
    lastPlaintextMigrationFailureCount = 0;
    final cipher = _activeCipher;
    final legacyRows = await _db.query(
      'messages',
      where: "peer_tag = '' AND peer_id != ''",
    );
    if (legacyRows.isEmpty) return;

    var migratedCount = 0;
    var failedCount = 0;
    await _db.transaction((txn) async {
      for (final r in legacyRows) {
        final id = r['id'] as int;
        final plainPeer = r['peer_id'] as String;
        final dir = r['direction'] as int;
        final ts = r['timestamp'] as int;
        final oldCt = r['ciphertext'] as String?;
        final tag = _tagFor(plainPeer);
        final peerEnc = _encryptWith(
          cipher,
          plainPeer,
          aad: _peerFieldAad(tag, dir, ts),
          prefix: _dbCipherV3Prefix,
        );
        String newCt = oldCt ?? '';
        var rowFailed = false;
        if (oldCt != null && oldCt.isNotEmpty) {
          try {
            final plainText = _decryptWith(
              cipher,
              oldCt,
              aad: _dbRowAadLegacy(plainPeer, dir, ts),
            );
            newCt = _encryptWith(
              cipher,
              plainText,
              aad: _dbRowAadV3(tag, dir, ts),
              prefix: _dbCipherV3Prefix,
            );
          } catch (e) {
            rowFailed = true;
            failedCount++;
            debugPrint('迁移桌面库单条记录失败(id=$id)，保留原行不破坏密文: $e');
          }
        }
        if (rowFailed) continue;
        await txn.update(
          'messages',
          {
            'peer_id': '',
            'peer_tag': tag,
            'peer_enc': peerEnc,
            'ciphertext': newCt,
          },
          where: 'id = ?',
          whereArgs: [id],
        );
        migratedCount++;
      }
    });
    lastPlaintextMigrationFailureCount = failedCount;
    if (failedCount > 0) {
      debugPrint(
        '警告：桌面库明文 peer_id 迁移完成 $migratedCount 条，仍有 $failedCount 条损坏行未能迁移',
      );
    }
    if (migratedCount > 0) {
      await _db.execute('VACUUM');
    }
  }

  @override
  Future<int> insertMessage({
    required String peer,
    required bool outgoing,
    required String text,
  }) async {
    final cipher = _activeCipher;
    final dir = outgoing ? 0 : 1;
    final ts = DateTime.now().millisecondsSinceEpoch;
    final tag = _tagFor(peer);
    return _db.insert('messages', {
      'peer_id': '',
      'peer_tag': tag,
      'peer_enc': _encryptWith(
        cipher,
        peer,
        aad: _peerFieldAad(tag, dir, ts),
        prefix: _dbCipherV3Prefix,
      ),
      'direction': dir,
      'ciphertext': _encryptWith(
        cipher,
        text,
        aad: _dbRowAadV3(tag, dir, ts),
        prefix: _dbCipherV3Prefix,
      ),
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
    final tag = _tagFor(peer);
    final rows = await _db.query(
      'messages',
      where: beforeId == null ? 'peer_tag = ?' : 'peer_tag = ? AND id < ?',
      whereArgs: beforeId == null ? [tag] : [tag, beforeId],
      orderBy: 'id DESC',
      limit: limit,
    );
    return rows.reversed.map((r) {
      final ct = r['ciphertext'] as String?;
      final rowTag = r['peer_tag'] as String? ?? tag;
      final dir = r['direction'] as int;
      final ts = r['timestamp'] as int;
      String text;
      try {
        if (ct == null || ct.isEmpty) {
          text = '';
        } else if (ct.startsWith(_dbCipherV3Prefix)) {
          text = _decryptWith(cipher, ct, aad: _dbRowAadV3(rowTag, dir, ts));
        } else {
          text = _decryptWith(cipher, ct, aad: _dbRowAadLegacy(peer, dir, ts));
        }
      } catch (e) {
        text = appL10n.errDbDecryptFailed;
        debugPrint('消息解密失败: $e');
      }
      return StoredMessage(
        id: r['id'] as int?,
        peer: peer,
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
    final cipher = _activeCipher;
    // 取每个 peer_tag（或未迁移行按 peer_id）最新的一条消息以解密对应的 peer_enc 并按最新消息时间倒序排列
    final rows = await _db.rawQuery('''
      SELECT m.peer_tag, m.peer_enc, m.peer_id, m.direction, m.timestamp
      FROM messages m
      INNER JOIN (
        SELECT MAX(id) AS max_id
        FROM messages
        GROUP BY CASE WHEN peer_tag != '' THEN peer_tag ELSE 'legacy:' || peer_id END
      ) latest ON m.id = latest.max_id
      ORDER BY m.timestamp DESC, m.id DESC
    ''');
    final peers = <String>[];
    for (final r in rows) {
      final tag = r['peer_tag'] as String? ?? '';
      final enc = r['peer_enc'] as String? ?? '';
      final legacyPeer = r['peer_id'] as String? ?? '';
      final dir = r['direction'] as int? ?? 0;
      final ts = r['timestamp'] as int? ?? 0;
      if (tag.isNotEmpty && enc.isNotEmpty) {
        try {
          final decodedPeer = _decryptWith(
            cipher,
            enc,
            aad: _peerFieldAad(tag, dir, ts),
          );
          if (decodedPeer.isNotEmpty && !peers.contains(decodedPeer)) {
            peers.add(decodedPeer);
          }
        } catch (e) {
          debugPrint('解密会话联系人名称失败: $e');
        }
      } else if (legacyPeer.isNotEmpty && !peers.contains(legacyPeer)) {
        peers.add(legacyPeer);
      }
    }
    return peers;
  }

  @override
  Future<void> deletePeerMessages(String peer) async {
    if (_closed) throw StateError(appL10n.errDbLocked);
    final tag = _tagFor(peer);
    await _db.delete(
      'messages',
      where: "peer_tag = ? OR (peer_tag = '' AND peer_id = ?)",
      whereArgs: [tag, peer],
    );
  }

  @override
  Future<void> clearAllMessages() async {
    if (_closed) throw StateError(appL10n.errDbLocked);
    await _db.delete('messages');
    await _db.execute('VACUUM');
  }

  @override
  Future<void> lock() async {
    if (_closed) return;
    _closed = true;
    _cipher = null;
    _keyBytes.fillRange(0, _keyBytes.length, 0);
    _peerIndexKey.fillRange(0, _peerIndexKey.length, 0);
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

String _bytesToHex(List<int> bytes) {
  final buf = StringBuffer();
  for (final b in bytes) {
    buf.write(b.toRadixString(16).padLeft(2, '0'));
  }
  return buf.toString();
}

/// 从 `db_subkey` 域分离派生专用于联系人盲索引的 256 位 HMAC 密钥。
Uint8List _derivePeerIndexKey(Uint8List dbSubkey) {
  final prefix = utf8.encode('e2ee/local-db-peer-hmac/v2\x00');
  final input = Uint8List(prefix.length + dbSubkey.length)
    ..setRange(0, prefix.length, prefix)
    ..setRange(prefix.length, prefix.length + dbSubkey.length, dbSubkey);
  final digest = const crypto_dart.DartSha256().hashSync(input).bytes;
  input.fillRange(0, input.length, 0);
  return Uint8List.fromList(digest);
}

/// 纯同步 RFC 2104 HMAC-SHA256，生成确定性联系人盲索引 `pt2_<64hex>`。
String _hmacPeerTag(Uint8List key32, String peer) {
  const blockSize = 64;
  const sha = crypto_dart.DartSha256();
  final kBlock = Uint8List(blockSize);
  kBlock.setRange(0, min(key32.length, blockSize), key32);

  final ipad = Uint8List(blockSize);
  final opad = Uint8List(blockSize);
  for (var i = 0; i < blockSize; i++) {
    ipad[i] = kBlock[i] ^ 0x36;
    opad[i] = kBlock[i] ^ 0x5c;
  }

  final msg = utf8.encode(peer);
  final innerIn = Uint8List(blockSize + msg.length)
    ..setRange(0, blockSize, ipad)
    ..setRange(blockSize, blockSize + msg.length, msg);
  final innerHash = sha.hashSync(innerIn).bytes;

  final outerIn = Uint8List(blockSize + innerHash.length)
    ..setRange(0, blockSize, opad)
    ..setRange(blockSize, blockSize + innerHash.length, innerHash);
  final mac = sha.hashSync(outerIn).bytes;

  kBlock.fillRange(0, blockSize, 0);
  ipad.fillRange(0, blockSize, 0);
  opad.fillRange(0, blockSize, 0);
  return 'pt2_${_bytesToHex(mac)}';
}

const String _dbCipherV2Prefix = 'v2:';
const String _dbCipherV3Prefix = 'v3:';

Uint8List _dbRowAadLegacy(String peerId, int direction, int timestamp) =>
    Uint8List.fromList(utf8.encode('e2ee/db/v2/$peerId|$direction|$timestamp'));

Uint8List _dbRowAadV3(String peerTag, int direction, int timestamp) =>
    Uint8List.fromList(
        utf8.encode('e2ee/db/v3/body/$peerTag|$direction|$timestamp'));

Uint8List _peerFieldAad(String peerTag, int direction, int timestamp) =>
    Uint8List.fromList(
        utf8.encode('e2ee/db/v3/peer/$peerTag|$direction|$timestamp'));

String _encryptWith(
  Aes256GcmSiv cipher,
  String plaintext, {
  required Uint8List aad,
  String prefix = _dbCipherV2Prefix,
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
  return '$prefix${base64Encode(out)}';
}

String _decryptWith(
  Aes256GcmSiv cipher,
  String encoded, {
  required Uint8List aad,
}) {
  String payloadB64;
  bool bindAad;
  if (encoded.startsWith(_dbCipherV3Prefix)) {
    payloadB64 = encoded.substring(_dbCipherV3Prefix.length);
    bindAad = true;
  } else if (encoded.startsWith(_dbCipherV2Prefix)) {
    payloadB64 = encoded.substring(_dbCipherV2Prefix.length);
    bindAad = true;
  } else {
    payloadB64 = encoded;
    bindAad = false;
  }
  final raw = base64Decode(payloadB64);
  if (raw.length < 28) {
    throw FormatException(appL10n.errDbCiphertextInvalid);
  }
  final nonce = Uint8List.fromList(raw.sublist(0, 12));
  final ct = Uint8List.fromList(raw.sublist(12));
  final pt = cipher.decrypt(
    ciphertext: ct,
    nonce: nonce,
    associatedData: bindAad ? aad : Uint8List(0),
  );
  return utf8.decode(pt);
}
