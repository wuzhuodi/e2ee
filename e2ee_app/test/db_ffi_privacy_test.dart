import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:e2ee_app/db.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:libsignal/libsignal.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

void main() {
  setUpAll(() async {
    await LibSignal.init();
    sqfliteFfiInit();
  });

  test(
      'Windows FFI ChatDatabase hides peer usernames/group IDs from raw .db bytes and migrates v1 rows',
      () async {
    final dir = await Directory.systemTemp.createTemp('e2ee_ffi_privacy_');
    addTearDown(() async {
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    });

    final dbPath = p.join(dir.path, 'chat_test.db');
    final key = Uint8List.fromList(List.generate(32, (i) => i + 17));
    final keyHex =
        key.map((b) => b.toRadixString(16).padLeft(2, '0')).join();

    // 1. 先手工模拟一个旧版 v1 FFI 数据库（明文存了 peer_id = 'legacy_contact_bob'）
    final rawLegacyDb = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 1,
        onCreate: (db, _) async {
          await db.execute('''
            CREATE TABLE messages (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              peer_id TEXT NOT NULL,
              direction INTEGER NOT NULL,
              ciphertext TEXT NOT NULL,
              timestamp INTEGER NOT NULL
            )
          ''');
        },
      ),
    );
    final cipher = Aes256GcmSiv(key: key);
    final nonce = Uint8List.fromList(List.generate(12, (i) => i + 3));
    const ts = 1700000000000;
    final aad =
        Uint8List.fromList(utf8.encode('e2ee/db/v2/legacy_contact_bob|0|$ts'));
    final ct = cipher.encrypt(
      plaintext: Uint8List.fromList(utf8.encode('Hello from v1')),
      nonce: nonce,
      associatedData: aad,
    );
    final v2Encoded = 'v2:${base64Encode([...nonce, ...ct])}';
    await rawLegacyDb.insert('messages', {
      'peer_id': 'legacy_contact_bob',
      'direction': 0,
      'ciphertext': v2Encoded,
      'timestamp': ts,
    });
    await rawLegacyDb.close();

    // 2. 用新版 ChatDatabase.open (debugForceFfi: true) 打开，自动迁移并 VACUUM
    final chatDb = await ChatDatabase.open(
      'u_test',
      dbSubkey: key,
      dbSubkeyHex: keyHex,
      debugOverridePath: dbPath,
      debugForceFfi: true,
    );

    await chatDb.insertMessage(
      peer: 'secret_peer_charlie',
      outgoing: true,
      text: 'Top secret message content',
    );
    await chatDb.insertMessage(
      peer: 'group:ultra_secret_group_99',
      outgoing: false,
      text: 'Group message',
    );

    final peers = await chatDb.getPeers();
    expect(
      peers,
      containsAll([
        'legacy_contact_bob',
        'secret_peer_charlie',
        'group:ultra_secret_group_99',
      ]),
    );

    final migratedMsgs = await chatDb.loadMessages('legacy_contact_bob');
    expect(migratedMsgs.single.text, 'Hello from v1');

    final newMsgs = await chatDb.loadMessages('secret_peer_charlie');
    expect(newMsgs.single.text, 'Top secret message content');

    await chatDb.lock();

    // 3. 直接读取磁盘 .db 原始字节，断言任何联系人用户名、群组 ID 与消息明文均不以明文出现
    final rawDiskBytes = await File(dbPath).readAsBytes();
    final diskLatin1 = latin1.decode(rawDiskBytes);
    expect(diskLatin1, isNot(contains('legacy_contact_bob')));
    expect(diskLatin1, isNot(contains('secret_peer_charlie')));
    expect(diskLatin1, isNot(contains('ultra_secret_group_99')));
    expect(diskLatin1, isNot(contains('Top secret message content')));
  });
}
