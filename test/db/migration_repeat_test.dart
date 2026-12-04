import 'dart:io';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/db/app_database.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The last released build (1.5.0+10) has schema version 20.
const _released = 20;

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  sqfliteFfiInit();

  final latest = AppDatabase.schemaVersion;
  late Directory folder;

  setUp(() => folder = Directory.systemTemp.createTempSync('migration'));
  tearDown(() => folder.deleteSync(recursive: true));

  /// A real file opened the way the app opens it, so sqflite's own version
  /// handling and transaction are what is tested.
  Future<Database> open(int version, {String name = 'a.db'}) =>
      databaseFactoryFfi.openDatabase(
        p.join(folder.path, name),
        options: OpenDatabaseOptions(
          singleInstance: false,
          version: version,
          onCreate: (db, _) => AppDatabase.migrate(db, 0, version),
          onUpgrade: AppDatabase.migrate,
        ),
      );

  /// Rows that a repeated step could damage.
  Future<void> fill(Database db) async {
    await db.execute(
      'INSERT INTO conversations(org_id, user_id, conv_id, kind, read_id) '
      "VALUES('o','u','dm:bob','dm','41')",
    );
    await db.execute(
      'INSERT INTO messages(org_id, user_id, msg_id, conv_id, status, text, '
      'plaintext, decrypt_state, is_encrypted_unsupported, cid) '
      "VALUES('o','u','7','dm:bob','sent','e2e1:x','readable','ok',1,'m-kept')",
    );
    await db.execute(
      'INSERT INTO outbox(org_id, user_id, kind, payload_json, ref_id, status, cid) '
      "VALUES('o','u','message','{}','temp-1','sending','m-queued')",
    );
    await db.execute(
      'INSERT INTO message_marks(org_id, user_id, conv_id, msg_id, is_saved) '
      "VALUES('o','u','self','7',1)",
    );
  }

  Future<void> expectKept(Database db) async {
    final chat = (await db.query('conversations')).single;
    expect(chat['read_id'], '41');
    final message = (await db.query('messages')).single;
    expect(message['plaintext'], 'readable');
    expect(message['decrypt_state'], 'ok');
    expect(message['cid'], 'm-kept');
    final queued = (await db.query('outbox')).single;
    expect(queued['cid'], 'm-queued');
    expect(queued['status'], 'sending');
    expect((await db.query('message_marks')).single['is_saved'], 1);
  }

  /// Every table with its columns, and every index.
  Future<Map<String, Object>> schema(Database db) async {
    final objects = await db.rawQuery(
      "SELECT type, name FROM sqlite_master WHERE name NOT LIKE 'sqlite_%' "
      'ORDER BY type, name',
    );
    final out = <String, Object>{};
    for (final o in objects) {
      final name = '${o['name']}';
      final pragma = o['type'] == 'table' ? 'table_info' : 'index_info';
      final rows = await db.rawQuery('PRAGMA $pragma($name)');
      out['${o['type']} $name'] = [
        for (final r in rows)
          '${r['name']} ${r['type']} ${r['notnull']} ${r['dflt_value']} ${r['pk']}',
      ]..sort();
    }
    return out;
  }

  test(
    'the released schema migrates to the current one with its rows',
    () async {
      final old = await open(_released);
      await fill(old);
      await old.close();
      final db = await open(latest);
      expect(await db.getVersion(), latest);
      await expectKept(db);
      await db.close();
    },
  );

  test('a newer database opened by an older build repairs on the next open: '
      'the "duplicate column name: sender" failure', () async {
    final newer = await open(latest);
    await fill(newer);
    await newer.close();
    // sqflite lowers the version and changes nothing else.
    final older = await open(21);
    expect(await older.getVersion(), 21);
    final columns = await older.rawQuery('PRAGMA table_info(message_marks)');
    expect(columns.map((r) => r['name']), contains('sender'));
    await older.close();
    final db = await open(latest);
    expect(await db.getVersion(), latest);
    await expectKept(db);
    await db.close();
  });

  test('from every older stored version with the current schema', () async {
    for (var version = 1; version < latest; version++) {
      final name = 'v$version.db';
      final newer = await open(latest, name: name);
      await fill(newer);
      await newer.setVersion(version);
      await newer.close();
      final db = await open(latest, name: name);
      expect(await db.getVersion(), latest, reason: 'from $version');
      await expectKept(db);
      await db.close();
    }
  });

  test('running the whole migration twice is safe', () async {
    final db = await open(latest);
    await fill(db);
    final before = await schema(db);
    await AppDatabase.migrate(db, 0, latest);
    await AppDatabase.migrate(db, 0, latest);
    expect(await schema(db), before);
    await expectKept(db);
    await db.close();
  });

  test('a new install has the schema every older version reaches', () async {
    final fresh = await open(latest, name: 'fresh.db');
    final want = await schema(fresh);
    await fresh.close();
    expect(want.keys, contains('table message_marks'));
    for (var version = 1; version < latest; version++) {
      final name = 'from$version.db';
      await (await open(version, name: name)).close();
      final db = await open(latest, name: name);
      expect(await schema(db), want, reason: 'from $version');
      await db.close();
    }
  });

  test('the first run of the fix-ups still happens', () async {
    final db = await open(3);
    await db.execute(
      'INSERT INTO conversations(org_id, user_id, conv_id, kind, read_id) '
      "VALUES('o','u','dm:bob','dm','9')",
    );
    await db.close();
    final up = await open(latest);
    expect((await up.query('conversations')).single['read_id'], isNull);
    await up.close();
  });

  test('any other failure is still raised and rolls back', () async {
    final old = await open(16);
    await old.execute('DROP TABLE messages');
    await old.close();
    await expectLater(open(latest), throwsA(isA<DatabaseException>()));
    final same = await open(16);
    expect(await same.getVersion(), 16);
    expect(
      await same.rawQuery(
        "SELECT name FROM sqlite_master WHERE name = 'voice_played'",
      ),
      isEmpty,
    );
    for (final bad in [
      'ALTER TABLE nowhere ADD COLUMN x TEXT',
      'CREATE TABLE broken(',
      'CREATE INDEX i ON nowhere(x)',
    ]) {
      await expectLater(
        AppDatabase.runStep(same, bad),
        throwsA(isA<DatabaseException>()),
        reason: bad,
      );
    }
    await same.close();
  });

  group('opening', () {
    test('many callers share one open and one failure, then it is tried '
        'again', () async {
      var opens = 0;
      var isBroken = true;
      var clock = DateTime(2026, 12, 4);
      final good = await open(latest);
      final db = AppDatabase(
        now: () => clock,
        opener: () async {
          opens++;
          await Future<void>.delayed(const Duration(milliseconds: 20));
          if (isBroken) throw StateError('broken');
          return good;
        },
      );
      Future<Object?> ask() async {
        try {
          await db.query('SELECT 1');
          return null;
        } on StateError catch (e) {
          return e;
        }
      }

      final errors = await Future.wait([for (var i = 0; i < 200; i++) ask()]);
      expect(opens, 1);
      expect(errors.toSet(), hasLength(1));
      expect(AppLog.isReported(errors.first!), isTrue);
      expect(await ask(), same(errors.first));
      expect(opens, 1);

      clock = clock.add(AppDatabase.retryAfter);
      isBroken = false;
      expect(await ask(), isNull);
      expect(await ask(), isNull);
      expect(opens, 2);
      await good.close();
    });
  });
}
