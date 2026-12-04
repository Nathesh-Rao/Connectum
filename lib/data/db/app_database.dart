import 'dart:io';

import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/models/models.dart';

typedef Row = Map<String, Object?>;

class Sql {
  const Sql(this._executor);

  final DatabaseExecutor _executor;

  Future<List<Row>> query(String sql, [List<Object?> args = const []]) =>
      _executor.rawQuery(sql, args);

  Future<int> insert(String sql, [List<Object?> args = const []]) =>
      _executor.rawInsert(sql, args);

  Future<int> update(String sql, [List<Object?> args = const []]) =>
      _executor.rawUpdate(sql, args);
}

class AppDatabase {
  static const _version = 22;
  static const couldNotConfirm = "couldn't confirm delivery";

  static const _migrations = <int, List<String>>{
    1: [
      '''CREATE TABLE organisations(
        org_id TEXT NOT NULL, user_id TEXT NOT NULL, name TEXT, last_active_ts INTEGER,
        PRIMARY KEY(org_id, user_id))''',
      '''CREATE TABLE conversations(
        org_id TEXT NOT NULL, user_id TEXT NOT NULL, conv_id TEXT NOT NULL,
        kind TEXT NOT NULL, title TEXT, last_text TEXT, last_ts INTEGER DEFAULT 0,
        last_from TEXT, unread INTEGER DEFAULT 0, is_archived INTEGER DEFAULT 0,
        is_encrypted INTEGER DEFAULT 0, members_json TEXT,
        PRIMARY KEY(org_id, user_id, conv_id))''',
      '''CREATE TABLE messages(
        org_id TEXT NOT NULL, user_id TEXT NOT NULL, msg_id TEXT NOT NULL,
        conv_id TEXT NOT NULL, sender TEXT, is_mine INTEGER DEFAULT 0,
        kind TEXT DEFAULT 'chat', text TEXT, ts INTEGER DEFAULT 0, reply_to TEXT,
        status TEXT NOT NULL, is_encrypted_unsupported INTEGER DEFAULT 0,
        edited_ts INTEGER, is_deleted INTEGER DEFAULT 0, reactions_json TEXT,
        form_json TEXT, preview_json TEXT, fail_reason TEXT, local_seq INTEGER DEFAULT 0,
        PRIMARY KEY(org_id, user_id, msg_id))''',
      'CREATE INDEX idx_messages_conv ON messages(org_id, user_id, conv_id, ts)',
      '''CREATE TABLE form_submissions(
        org_id TEXT NOT NULL, user_id TEXT NOT NULL, submission_id TEXT NOT NULL,
        tstruct TEXT, by_user TEXT, ts INTEGER DEFAULT 0, values_json TEXT,
        labels_json TEXT, status TEXT, approval_json TEXT, edited_ts INTEGER,
        sync_state TEXT NOT NULL DEFAULT 'synced',
        PRIMARY KEY(org_id, user_id, submission_id))''',
      '''CREATE TABLE form_definitions(
        org_id TEXT NOT NULL, user_id TEXT NOT NULL, name TEXT NOT NULL,
        scope TEXT, caption TEXT, definition_json TEXT, fetched_ts INTEGER,
        PRIMARY KEY(org_id, user_id, name))''',
      '''CREATE TABLE outbox(
        id INTEGER PRIMARY KEY AUTOINCREMENT, org_id TEXT NOT NULL, user_id TEXT NOT NULL,
        conv_id TEXT, kind TEXT NOT NULL, payload_json TEXT NOT NULL, ref_id TEXT,
        status TEXT NOT NULL, retry_count INTEGER DEFAULT 0, next_attempt_ts INTEGER DEFAULT 0,
        last_error TEXT, cursor_at_send TEXT, attempt_ts INTEGER, created_ts INTEGER)''',
      'CREATE INDEX idx_outbox_scope ON outbox(org_id, user_id, status, id)',
      '''CREATE TABLE sync_cursor(
        org_id TEXT NOT NULL, user_id TEXT NOT NULL, conv_id TEXT NOT NULL,
        last_server_id TEXT, last_history_now INTEGER, synced_ts INTEGER,
        PRIMARY KEY(org_id, user_id, conv_id))''',
    ],
    2: [
      'ALTER TABLE messages ADD COLUMN cid TEXT',
      'ALTER TABLE outbox ADD COLUMN cid TEXT',
      'ALTER TABLE outbox ADD COLUMN first_attempt_ts INTEGER',
      'ALTER TABLE sync_cursor ADD COLUMN has_more INTEGER',
      'ALTER TABLE sync_cursor ADD COLUMN next_id TEXT',
      'ALTER TABLE sync_cursor ADD COLUMN gap_to TEXT',
      'CREATE INDEX idx_outbox_cid ON outbox(org_id, user_id, cid)',
    ],
    3: [
      'ALTER TABLE conversations ADD COLUMN read_ts INTEGER',
      'ALTER TABLE conversations ADD COLUMN read_id TEXT',
    ],
    4: [
      'ALTER TABLE conversations ADD COLUMN last_id TEXT',
      'ALTER TABLE conversations ADD COLUMN unread_more INTEGER DEFAULT 0',
      'ALTER TABLE conversations ADD COLUMN is_pinned INTEGER DEFAULT 0',
      'ALTER TABLE conversations ADD COLUMN pinned_ts INTEGER',
      'ALTER TABLE conversations ADD COLUMN is_muted INTEGER DEFAULT 0',
      'ALTER TABLE conversations ADD COLUMN delivered_id TEXT',
      'ALTER TABLE conversations ADD COLUMN peer_read_id TEXT',
      'ALTER TABLE conversations ADD COLUMN peer_delivered_id TEXT',
      'ALTER TABLE conversations ADD COLUMN avatar TEXT',
      'ALTER TABLE conversations ADD COLUMN pending_read_id TEXT',
      'ALTER TABLE conversations ADD COLUMN pending_delivered_id TEXT',
      // The version 3 columns held a local "last opened" marker; the server's
      // read position replaces it, so the old values must not be read as one.
      'UPDATE conversations SET read_id = NULL, read_ts = NULL',
    ],
    5: [
      '''CREATE TABLE form_options(
        org_id TEXT NOT NULL, user_id TEXT NOT NULL, options_json TEXT,
        categories_json TEXT, fetched_ts INTEGER,
        PRIMARY KEY(org_id, user_id))''',
      '''CREATE TABLE form_recents(
        org_id TEXT NOT NULL, user_id TEXT NOT NULL, name TEXT NOT NULL,
        scope TEXT, caption TEXT, used_ts INTEGER,
        PRIMARY KEY(org_id, user_id, name))''',
      'ALTER TABLE form_submissions ADD COLUMN rejection_json TEXT',
    ],
    6: [
      'ALTER TABLE messages ADD COLUMN plaintext TEXT',
      'ALTER TABLE messages ADD COLUMN decrypt_state TEXT',
      "UPDATE messages SET decrypt_state = 'pending' WHERE is_encrypted_unsupported = 1",
    ],
    // Pins hold public keys only and are kept on sign-out (not in
    // _scopedTables) so a key that changed while signed out is still noticed.
    7: [
      '''CREATE TABLE e2e_pins(
        org_id TEXT NOT NULL, user_id TEXT NOT NULL, device_user TEXT NOT NULL,
        device_id TEXT NOT NULL, ecdh TEXT NOT NULL, sign TEXT NOT NULL,
        first_ts INTEGER, trusted_ts INTEGER,
        PRIMARY KEY(org_id, user_id, device_user, device_id))''',
    ],
    // The form's rev is kept with its definition; the choice cache holds the
    // lists `form.options` gave, one per form, field and parent values.
    8: [
      'ALTER TABLE form_definitions ADD COLUMN rev TEXT',
      '''CREATE TABLE form_choice_cache(
        org_id TEXT NOT NULL, user_id TEXT NOT NULL, form TEXT NOT NULL,
        field TEXT NOT NULL, cache_key TEXT NOT NULL, reply_json TEXT NOT NULL,
        etag TEXT, cache_sec INTEGER DEFAULT 0, fetched_ts INTEGER NOT NULL,
        rev TEXT,
        PRIMARY KEY(org_id, user_id, form, field, cache_key))''',
    ],
    // A group's owner is the only person who may add members.
    9: ['ALTER TABLE conversations ADD COLUMN owner TEXT'],
    // A record conversation's title and whether its form keeps it out of the
    // main list, both from `record.names`.
    10: [
      'ALTER TABLE conversations ADD COLUMN thread_title TEXT',
      'ALTER TABLE conversations ADD COLUMN is_list_hidden INTEGER DEFAULT 0',
    ],
    // Whether I may rename a record conversation (`record.names` `canRename`).
    11: ['ALTER TABLE conversations ADD COLUMN can_rename INTEGER DEFAULT 0'],
    // An earlier build created `ai_consent` here and was never released; this
    // version creates nothing. Phones that ran it are cleaned up by 13.
    12: [],
    // The AI consent table is gone: AI stays blocked in encrypted chats.
    13: ['DROP TABLE IF EXISTS ai_consent'],
    // People's pictures from `profile` events and people lists: the own one
    // and everyone who is not in a direct chat row.
    14: [
      '''CREATE TABLE people_avatars(
        org_id TEXT NOT NULL, user_id TEXT NOT NULL, username TEXT NOT NULL,
        avatar TEXT NOT NULL,
        PRIMARY KEY(org_id, user_id, username))''',
    ],
    // The Smart View Overview's cache table (once added here) is gone; it
    // is never created now.
    15: [],
    16: ['DROP TABLE IF EXISTS sv_overview_cache'],
    // Saved and pinned messages (`msg.*`): what the server last said
    // (`is_saved`, `is_pinned`) and what the person asked for that is still
    // waiting to reach it (`want_saved`, `want_pinned`; null: nothing waits).
    // One row per message; today only the person's own notes (`conv_id` self).
    17: [
      '''CREATE TABLE message_marks(
        org_id TEXT NOT NULL, user_id TEXT NOT NULL, conv_id TEXT NOT NULL,
        msg_id TEXT NOT NULL, is_saved INTEGER DEFAULT 0, is_pinned INTEGER DEFAULT 0,
        want_saved INTEGER, want_pinned INTEGER, pinned_by TEXT,
        pinned_ts INTEGER DEFAULT 0, saved_ts INTEGER DEFAULT 0, preview TEXT,
        PRIMARY KEY(org_id, user_id, conv_id, msg_id))''',
    ],
    // The emoji panel: the emoji I used last (with how often) and the skin
    // tone I chose per base emoji. Emoji only, never what I typed.
    18: [
      '''CREATE TABLE emoji_recents(
        org_id TEXT NOT NULL, user_id TEXT NOT NULL, emoji TEXT NOT NULL,
        use_count INTEGER DEFAULT 1, used_ts INTEGER DEFAULT 0,
        PRIMARY KEY(org_id, user_id, emoji))''',
      '''CREATE TABLE emoji_tones(
        org_id TEXT NOT NULL, user_id TEXT NOT NULL, base TEXT NOT NULL,
        tone INTEGER NOT NULL,
        PRIMARY KEY(org_id, user_id, base))''',
    ],
    // `canEdit` of a `submissions.list` row (`withDetails`); null until the
    // server has said.
    19: ['ALTER TABLE form_submissions ADD COLUMN can_edit INTEGER'],
    // Form saves are no longer queued. What is left of the old queue is never
    // sent: each entry waits (`legacy`) to be reviewed or discarded, its chat
    // card stops waiting, and a record with an unsent edit follows the server
    // again.
    20: [
      "UPDATE form_submissions SET sync_state = 'synced' WHERE sync_state = 'pending_edit'",
      "UPDATE outbox SET status = 'legacy' WHERE kind IN ('form_submit','form_edit','form_resubmit')",
      "UPDATE messages SET status = 'failed', fail_reason = NULL WHERE kind = 'form' "
          "AND msg_id LIKE 'temp-%' AND status IN ('pending','sending')",
    ],
    // Received voice messages that have played on this phone (local only).
    21: [
      '''CREATE TABLE voice_played(
        org_id TEXT NOT NULL, user_id TEXT NOT NULL, url TEXT NOT NULL,
        PRIMARY KEY(org_id, user_id, url))''',
    ],
    // Saved and pinned marks of every chat: what the server told about a
    // marked message the phone may not hold, and a "marked as unread" mark.
    22: [
      'ALTER TABLE message_marks ADD COLUMN sender TEXT',
      'ALTER TABLE message_marks ADD COLUMN msg_ts INTEGER DEFAULT 0',
      'ALTER TABLE message_marks ADD COLUMN msg_kind TEXT',
      'ALTER TABLE message_marks ADD COLUMN body TEXT',
      'ALTER TABLE conversations ADD COLUMN unread_from TEXT',
    ],
  };

  static const _scopedTables = [
    'organisations',
    'conversations',
    'messages',
    'form_submissions',
    'form_definitions',
    'form_options',
    'form_choice_cache',
    'form_recents',
    'outbox',
    'sync_cursor',
    'people_avatars',
    'message_marks',
    'emoji_recents',
    'emoji_tones',
    'voice_played',
  ];

  @visibleForTesting
  static List<String> get scopedTables => _scopedTables;

  AppDatabase({
    @visibleForTesting Future<Database> Function()? opener,
    @visibleForTesting DateTime Function()? now,
  }) : _opener = opener,
       _now = now ?? DateTime.now;

  @visibleForTesting
  static int get schemaVersion => _version;

  /// A database that is already open (tests use an in-memory one).
  @visibleForTesting
  AppDatabase.withDatabase(Database db)
    : _db = db,
      _opener = null,
      _now = DateTime.now;

  /// How long a failed open is answered from memory before it is tried again.
  static const retryAfter = Duration(seconds: 5);

  final Future<Database> Function()? _opener;
  final DateTime Function() _now;

  Database? _db;

  Future<Database>? _opening;
  ({Object error, StackTrace stack, DateTime at})? _failure;

  /// The one database. It is opened (and migrated) by one caller at a time:
  /// everyone who asks meanwhile waits for the same open. A failed open is
  /// logged once and given to every caller for [retryAfter], then tried
  /// again; nothing is ever deleted or reset.
  Future<Database> get _database {
    final db = _db;
    if (db != null) return Future.value(db);
    final failed = _failure;
    if (failed != null && _now().difference(failed.at) < retryAfter) {
      return Future.error(failed.error, failed.stack);
    }
    return _opening ??= _openOnce();
  }

  Future<Database> _openOnce() async {
    try {
      final db = await (_opener ?? _open)();
      _failure = null;
      return _db = db;
    } catch (e, st) {
      AppLog.e('app_database', e, st, 'open or migrate');
      // The callers who get this same error add no log line of their own.
      AppLog.markReported(e);
      _failure = (error: e, stack: st, at: _now());
      rethrow;
    } finally {
      _opening = null;
    }
  }

  /// The database holds decrypted text, so on iOS its folder is kept out of
  /// iCloud and device backups (Android is covered by the manifest rules).
  Future<Database> _open() async {
    final folder = await getDatabasesPath();
    if (Platform.isIOS) {
      try {
        await const MethodChannel(
          'connectum/device',
        ).invokeMethod<bool>('excludeFromBackup', folder);
      } catch (e, st) {
        AppLog.e('app_database', e, st, 'exclude from backup');
      }
    }
    final db = await openDatabase(
      p.join(folder, 'connectum.db'),
      version: _version,
      onCreate: (db, _) => migrate(db, 0, _version),
      onUpgrade: migrate,
    );
    AppLog.i('app_database', 'opened, schema version $_version');
    return db;
  }

  /// Versions whose data fix-up belongs to the columns they add: it runs only
  /// when those columns were really new. On a database that already has them
  /// the fix-up has run before, and running it again would overwrite data
  /// written since (read positions in 4, decrypted messages in 6).
  static const _fixUpWithNewColumns = {4, 6};

  static final _addColumn = RegExp(
    r'^\s*ALTER\s+TABLE\s+(\w+)\s+ADD\s+COLUMN\s+(\w+)\s+([\s\S]+?)\s*$',
    caseSensitive: false,
  );
  static final _create = RegExp(
    r'^\s*CREATE\s+(TABLE|INDEX|UNIQUE\s+INDEX)\s+(?!IF\s)',
    caseSensitive: false,
  );

  /// Adds [column] to [table] unless the table has it. True when it was
  /// added. Anything else that is wrong (no such table, a bad definition)
  /// still throws.
  static Future<bool> addColumnIfMissing(
    DatabaseExecutor db,
    String table,
    String column,
    String definition,
  ) async {
    final have = await db.rawQuery('PRAGMA table_info($table)');
    final name = column.toLowerCase();
    if (have.any((r) => '${r['name']}'.toLowerCase() == name)) return false;
    await db.execute('ALTER TABLE $table ADD COLUMN $column $definition');
    return true;
  }

  /// Runs one migration statement so that running it again is harmless: a
  /// column or an object that is already there is left alone. A database can
  /// be asked to repeat a step, because sqflite lowers the stored version
  /// without a word when an older build opens a newer database. False only
  /// for a column that was already there.
  @visibleForTesting
  static Future<bool> runStep(DatabaseExecutor db, String statement) async {
    final column = _addColumn.firstMatch(statement);
    if (column != null) {
      return addColumnIfMissing(db, column[1]!, column[2]!, column[3]!);
    }
    await db.execute(
      statement.replaceFirstMapped(
        _create,
        (m) => 'CREATE ${m[1]} IF NOT EXISTS ',
      ),
    );
    return true;
  }

  @visibleForTesting
  static Future<void> migrate(Database db, int from, int to) async {
    var v = from;
    try {
      for (v = from + 1; v <= to; v++) {
        var isRepeat = false;
        for (final statement in _migrations[v]!) {
          if (isRepeat &&
              _fixUpWithNewColumns.contains(v) &&
              statement.startsWith('UPDATE ')) {
            continue;
          }
          if (!await runStep(db, statement)) isRepeat = true;
        }
        if (v == 2) await _backfillCids(db);
        if (isRepeat) {
          AppLog.w('app_database', 'migration to v$v: columns already there');
        }
      }
    } catch (e, st) {
      AppLog.e('app_database', e, st, 'migration to v$v');
      rethrow;
    }
  }

  /// Rows from before client ids. A send that was never confirmed (`sending`)
  /// may already be on the server, so it is failed for tap-to-retry instead
  /// of being re-sent. Unsent rows get a cid and stay pending. Other own
  /// messages get one for consistency only.
  static Future<void> _backfillCids(Database db) async {
    final batch = db.batch();
    final sends = await db.rawQuery(
      // Only entries without an id: a new one for an entry that has one
      // would send the message twice.
      "SELECT id, org_id, user_id, ref_id, status, attempt_ts FROM outbox WHERE kind IN ('message','reply') AND cid IS NULL",
    );
    for (final r in sends) {
      final cid = newCid();
      final key = [r['org_id'], r['user_id'], r['ref_id']];
      if (r['status'] == 'sending') {
        batch.rawUpdate(
          "UPDATE outbox SET cid = ?, status = 'failed', last_error = ?, first_attempt_ts = attempt_ts WHERE id = ?",
          [cid, couldNotConfirm, r['id']],
        );
        batch.rawUpdate(
          "UPDATE messages SET cid = ?, status = 'failed', fail_reason = ? WHERE org_id = ? AND user_id = ? AND msg_id = ?",
          [cid, couldNotConfirm, ...key],
        );
      } else {
        batch.rawUpdate('UPDATE outbox SET cid = ? WHERE id = ?', [
          cid,
          r['id'],
        ]);
        batch.rawUpdate(
          'UPDATE messages SET cid = ? WHERE org_id = ? AND user_id = ? AND msg_id = ?',
          [cid, ...key],
        );
      }
    }
    final own = await db.rawQuery(
      'SELECT rowid AS r FROM messages WHERE is_mine = 1 AND cid IS NULL',
    );
    for (final r in own) {
      batch.rawUpdate('UPDATE messages SET cid = ? WHERE rowid = ?', [
        newCid(),
        r['r'],
      ]);
    }
    await batch.commit(noResult: true);
  }

  Future<List<Row>> query(String sql, [List<Object?> args = const []]) async =>
      Sql(await _database).query(sql, args);

  Future<int> insert(String sql, [List<Object?> args = const []]) async =>
      Sql(await _database).insert(sql, args);

  Future<int> update(String sql, [List<Object?> args = const []]) async =>
      Sql(await _database).update(sql, args);

  Future<T> transaction<T>(Future<T> Function(Sql sql) action) async {
    final db = await _database;
    return db.transaction((txn) => action(Sql(txn)));
  }

  /// Messages still waiting to go out, over every organisation.
  Future<int> unsentCount() async {
    final rows = await query(
      "SELECT COUNT(*) AS n FROM outbox WHERE status IN ('pending','sending','failed','draft','legacy')",
    );
    return (rows.first['n'] as int?) ?? 0;
  }

  /// Every cached row of every organisation (a full log out). The encryption
  /// keys and `e2e_pins` stay.
  Future<void> wipeAll() => transaction((sql) async {
    for (final table in _scopedTables) {
      await sql.update('DELETE FROM $table');
    }
  });

  /// The cached rows and outbox of one organisation and person; the
  /// organisation entry, the encryption keys and the pins stay.
  Future<void> clearScopeRows(String orgId, String userId) =>
      transaction((sql) async {
        for (final table in _scopedTables) {
          if (table == 'organisations') continue;
          await sql.update(
            'DELETE FROM $table WHERE org_id = ? AND user_id = ?',
            [orgId, userId],
          );
        }
      });

  Future<void> wipeScope(String orgId, String userId) =>
      transaction((sql) async {
        for (final table in _scopedTables) {
          await sql.update(
            'DELETE FROM $table WHERE org_id = ? AND user_id = ?',
            [orgId, userId],
          );
        }
      });
}
