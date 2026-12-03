import 'package:connectum/data/db/app_database.dart';
import 'package:connectum/data/models/session_info.dart';
import 'package:connectum/data/repositories/emoji_recents_repository.dart';
import 'package:connectum/data/session_store.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get/get.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

class _Session extends Fake implements SessionStore {
  _Session(String user)
    : current = Rxn<SessionInfo>(
        SessionInfo(orgId: 'org', userId: user, expiresTs: 1 << 50),
      );

  @override
  final Rxn<SessionInfo> current;

  @override
  String? get orgId => current.value?.orgId;
  @override
  String? get userId => current.value?.userId;
}

void main() {
  sqfliteFfiInit();
  databaseFactory = databaseFactoryFfi;
  late AppDatabase db;
  late _Session session;

  setUp(() async {
    final raw = await databaseFactoryFfi.openDatabase(
      inMemoryDatabasePath,
      options: OpenDatabaseOptions(
        singleInstance: false,
        version: AppDatabase.schemaVersion,
        onCreate: (d, _) =>
            AppDatabase.migrate(d, 0, AppDatabase.schemaVersion),
      ),
    );
    db = AppDatabase.withDatabase(raw);
    session = _Session('ann');
  });

  test('the tables are scoped, so sign out clears them', () {
    expect(
      AppDatabase.scopedTables,
      containsAll(['emoji_recents', 'emoji_tones']),
    );
  });

  test('most recent first, deduplicated, with a use count', () async {
    final r = EmojiRecentsRepository(db, session);
    await r.use('😀', nowMs: 1);
    await r.use('👍', nowMs: 2);
    await r.use('😀', nowMs: 3);
    expect(r.recents.map((u) => u.emoji), ['😀', '👍']);
    expect(r.countOf('😀'), 2);
    expect(r.countOf('👍'), 1);
    expect(r.countOf('🚀'), 0);
  });

  test('capped at 32: the oldest go', () async {
    final r = EmojiRecentsRepository(db, session);
    final list = [
      for (var i = 0; i < 40; i++) String.fromCharCode(0x1F600 + i),
    ];
    for (var i = 0; i < list.length; i++) {
      await r.use(list[i], nowMs: i + 1);
    }
    expect(r.recents.length, EmojiRecentsRepository.capacity);
    expect(r.recents.first.emoji, list.last);
    expect(r.recents.map((u) => u.emoji), isNot(contains(list.first)));
    final again = EmojiRecentsRepository(db, session);
    await again.load();
    expect(again.recents.length, 32);
    expect(again.recents.first.emoji, list.last);
  });

  test('kept on the device: a new repository reads the same list', () async {
    final a = EmojiRecentsRepository(db, session);
    await a.use('🎉', nowMs: 5);
    await a.use('🎉', nowMs: 6);
    await a.setTone('👋', 3);
    final b = EmojiRecentsRepository(db, session);
    await b.load();
    expect(b.recents.single.emoji, '🎉');
    expect(b.countOf('🎉'), 2);
    expect(b.tones['👋'], 3);
    await b.setTone('👋', 0);
    final c = EmojiRecentsRepository(db, session);
    await c.load();
    expect(c.tones, isEmpty);
  });

  test('each person has their own', () async {
    await EmojiRecentsRepository(db, session).use('🔥', nowMs: 1);
    final other = EmojiRecentsRepository(db, _Session('bob'));
    await other.load();
    expect(other.recents, isEmpty);
  });

  test('wiping the database clears it', () async {
    final r = EmojiRecentsRepository(db, session);
    await r.use('🔥', nowMs: 1);
    await db.wipeAll();
    final again = EmojiRecentsRepository(db, session);
    await again.load();
    expect(again.recents, isEmpty);
  });

  test('without a database it keeps the list in memory', () async {
    final r = EmojiRecentsRepository.memory();
    await r.use('🔥');
    await r.use('😀');
    expect(r.recents.map((u) => u.emoji), ['😀', '🔥']);
  });
}
