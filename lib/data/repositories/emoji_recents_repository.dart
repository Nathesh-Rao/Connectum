import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/db/db.dart';
import '../session_store.dart';

/// One emoji I used: how often and when last.
class EmojiUse {
  const EmojiUse(this.emoji, this.count, this.lastTs);

  final String emoji;
  final int count;
  final int lastTs;
}

/// The emoji panel's memory, per organisation and person (cleared on sign
/// out with the other scoped tables): the last [capacity] emoji used, most
/// recent first, each with a use count, and the skin tone chosen per base
/// emoji. It stores emoji only, never anything typed. Without a database (the
/// screenshot studio, tests) it keeps everything in memory.
class EmojiRecentsRepository {
  EmojiRecentsRepository(this._db, this._session);

  EmojiRecentsRepository.memory() : _db = null, _session = null;

  static const capacity = 32;

  final AppDatabase? _db;
  final SessionStore? _session;

  /// Most recent first, at most [capacity].
  final recents = <EmojiUse>[].obs;

  /// Base emoji -> tone 1..5 (light to dark); a base without an entry is the
  /// default yellow.
  final tones = <String, int>{}.obs;

  (String, String)? _scope;

  (String, String)? get _key {
    final s = _session;
    if (s == null) return null;
    final org = s.orgId;
    final me = s.userId;
    return org == null || me == null ? null : (org, me);
  }

  /// Reads what was kept for the signed-in person. Safe to call again.
  Future<void> load() async {
    final key = _key;
    final db = _db;
    if (db == null) return;
    if (key != _scope) {
      recents.clear();
      tones.clear();
      _scope = key;
    }
    if (key == null) return;
    try {
      final rows = await db.query(
        'SELECT emoji, use_count, used_ts FROM emoji_recents '
        'WHERE org_id = ? AND user_id = ? ORDER BY used_ts DESC LIMIT $capacity',
        [key.$1, key.$2],
      );
      recents.assignAll([
        for (final r in rows)
          if (r['emoji'] case final String e when e.isNotEmpty)
            EmojiUse(
              e,
              (r['use_count'] is int ? r['use_count'] as int : 1),
              (r['used_ts'] is int ? r['used_ts'] as int : 0),
            ),
      ]);
      final toneRows = await db.query(
        'SELECT base, tone FROM emoji_tones WHERE org_id = ? AND user_id = ?',
        [key.$1, key.$2],
      );
      tones.assignAll({
        for (final r in toneRows)
          if (r['base'] case final String b)
            if (r['tone'] case final int t when t >= 1 && t <= 5) b: t,
      });
    } catch (e, st) {
      AppLog.e('emoji_recents', e, st, 'load');
    }
  }

  /// An emoji was inserted: it moves to the front and its count goes up.
  Future<void> use(String emoji, {int? nowMs}) async {
    if (emoji.isEmpty) return;
    final now = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final old = recents.firstWhereOrNull((u) => u.emoji == emoji);
    final next = [
      EmojiUse(emoji, (old?.count ?? 0) + 1, now),
      for (final u in recents)
        if (u.emoji != emoji) u,
    ];
    recents.assignAll(next.take(capacity));
    final db = _db;
    final key = _key;
    if (db == null || key == null) return;
    try {
      await db.insert(
        'INSERT OR REPLACE INTO emoji_recents(org_id, user_id, emoji, use_count, used_ts) '
        'VALUES(?,?,?,?,?)',
        [key.$1, key.$2, emoji, (old?.count ?? 0) + 1, now],
      );
      await db.update(
        'DELETE FROM emoji_recents WHERE org_id = ? AND user_id = ? AND emoji NOT IN ('
        'SELECT emoji FROM emoji_recents WHERE org_id = ? AND user_id = ? '
        'ORDER BY used_ts DESC LIMIT $capacity)',
        [key.$1, key.$2, key.$1, key.$2],
      );
    } catch (e, st) {
      AppLog.e('emoji_recents', e, st, 'use');
    }
  }

  /// Remembers the tone chosen for [base]; 0 goes back to the default.
  Future<void> setTone(String base, int tone) async {
    if (tone <= 0) {
      tones.remove(base);
    } else {
      tones[base] = tone.clamp(1, 5);
    }
    final db = _db;
    final key = _key;
    if (db == null || key == null) return;
    try {
      if (tone <= 0) {
        await db.update(
          'DELETE FROM emoji_tones WHERE org_id = ? AND user_id = ? AND base = ?',
          [key.$1, key.$2, base],
        );
      } else {
        await db.insert(
          'INSERT OR REPLACE INTO emoji_tones(org_id, user_id, base, tone) VALUES(?,?,?,?)',
          [key.$1, key.$2, base, tone.clamp(1, 5)],
        );
      }
    } catch (e, st) {
      AppLog.e('emoji_recents', e, st, 'set tone');
    }
  }

  /// How often [emoji] was used (0 when never).
  int countOf(String emoji) =>
      recents.firstWhereOrNull((u) => u.emoji == emoji)?.count ?? 0;
}
