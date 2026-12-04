import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/db/db.dart';
import '../session_store.dart';

/// Which received voice messages have played on this phone, per organisation
/// and person. Local only: the web has no played state and the server is told
/// nothing. Without a database (the screenshot studio, tests) it keeps them in
/// memory.
class VoicePlayedRepository {
  VoicePlayedRepository(this._db, this._session);

  VoicePlayedRepository.memory() : _db = null, _session = null;

  final AppDatabase? _db;
  final SessionStore? _session;

  final _played = <String>{}.obs;
  (String, String)? _scope;

  (String, String)? get _key {
    final org = _session?.orgId;
    final me = _session?.userId;
    return org == null || me == null ? null : (org, me);
  }

  /// Reads what was kept for the signed-in person. Safe to call again.
  Future<void> load() async {
    final db = _db;
    if (db == null) return;
    final key = _key;
    if (key != _scope) {
      _played.clear();
      _scope = key;
    }
    if (key == null) return;
    try {
      final rows = await db.query(
        'SELECT url FROM voice_played WHERE org_id = ? AND user_id = ?',
        [key.$1, key.$2],
      );
      _played.addAll([
        for (final r in rows)
          if (r['url'] case final String url) url,
      ]);
    } catch (e, st) {
      AppLog.e('voice_played', e, st, 'load');
    }
  }

  /// Reads an Rx value: call it inside an `Obx`.
  bool isPlayed(String url) => _played.contains(url);

  Future<void> mark(String url) async {
    if (!_played.add(url)) return;
    final db = _db;
    final key = _key;
    if (db == null || key == null) return;
    try {
      await db.insert(
        'INSERT OR IGNORE INTO voice_played(org_id, user_id, url) VALUES(?,?,?)',
        [key.$1, key.$2, url],
      );
    } catch (e, st) {
      AppLog.e('voice_played', e, st, 'mark');
    }
  }
}
