import 'dart:async';

import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/utils/utils.dart';
import 'package:connectum/data/db/db.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/socket/socket.dart';
import '../marks/mark_commands.dart';
import '../session_store.dart';

enum _Field { saved, pinned }

enum _Out { done, dropped, stopped }

/// Saved and pinned messages (`msg.*`) of every chat: direct chats, groups,
/// the general room (save only) and My Work Space (`self`). Message ids are
/// the server's, so one row stands for one message whatever its chat; the
/// pins are listed per conversation ([pinsOf]).
///
/// SQLite is the source: a change is written at once as a wish
/// (`want_saved` / `want_pinned`) that shows on screen, then sent one command
/// at a time (paced by the socket like any chat command). The server's answer
/// makes it the confirmed state; a refusal puts the old state back with a
/// short notice; a connection gap keeps the wish and sends it again when the
/// phone is online. Repeating a save or a pin is safe on the server.
/// `msg.pins` and `msg.saved` (reads) go through the shared [ReadGate]; the
/// event `pins_changed` re-reads the pins once for a burst.
class MarksRepository extends GetxService {
  MarksRepository(
    this._db,
    this._session,
    this._socket,
    this._gate, {
    this.opener,
    this.readDelay = const Duration(milliseconds: 600),
    this.retryDelay = const Duration(seconds: 15),
    this.timer = Timer.new,
  });

  static const _tag = 'marks';
  static const _self = SelfConversation.id;

  /// The server's limit of pins per conversation until `msg.pins` says.
  static const defaultPinMax = 10;

  static const couldNot = "That didn't work. Try again";
  static const noteGone = 'That note is gone';
  static const messageGone = AppTexts.messageGone;

  final AppDatabase _db;
  final SessionStore _session;
  final SocketService _socket;
  final ReadGate _gate;

  /// How long a read waits so a burst of events becomes one read.
  final Duration readDelay;

  /// How long a wish waits before it is sent again after a gap.
  final Duration retryDelay;

  /// Opens the envelope of a pinned or saved message that came from the
  /// server; null (or a null answer) leaves it unread.
  final Future<String?> Function(String envelope, String conv)? opener;

  /// Replaceable so a test can fire the timers by hand.
  final Timer Function(Duration, void Function()) timer;

  /// The marks by message id (a message with none has no entry).
  final marks = <String, MessageMark>{}.obs;

  /// The pinned notes of My Work Space, newest pin first.
  RxList<MessageMark> get pinned => pinsOf(_self);

  final _pins = <String, RxList<MessageMark>>{};

  /// The pins of [conv], newest first (also the ones still waiting).
  RxList<MessageMark> pinsOf(String conv) =>
      _pins.putIfAbsent(conv, () => <MessageMark>[].obs);

  final pinMax = defaultPinMax.obs;

  /// Bumped after every read of the stored marks (the saved list follows it).
  final revision = 0.obs;

  final _notices = StreamController<String>.broadcast();

  /// Short plain-words lines about a change that was refused.
  Stream<String> get notices => _notices.stream;

  /// Reads sent (tests).
  int pinReads = 0;
  int savedReads = 0;

  bool _isFlushing = false;
  bool _wantsFlush = false;
  Timer? _retry;
  Timer? _pinsTimer;
  Timer? _savedTimer;
  final _pinConvs = <String>{};
  final _watched = <String>{};
  bool _isReadingPins = false;
  bool _isReadingSaved = false;
  bool _savedAgain = false;

  String? get _org => _session.orgId;
  String? get _me => _session.userId;
  bool get _canWork => _session.hasSession && _org != null && _me != null;

  @override
  void onInit() {
    super.onInit();
    _socket.events.listen(
      (e) => fireAndLog(_tag, () => onEvent(e)),
      onError: streamOnError(_tag),
    );
    _socket.listenOnline(_tag, _onOnline);
    ever(_session.current, (_) {
      _clear();
      fireAndLog(_tag, open);
    });
  }

  @override
  void onClose() {
    _retry?.cancel();
    _pinsTimer?.cancel();
    _savedTimer?.cancel();
    _notices.close();
    super.onClose();
  }

  void _clear() {
    marks.clear();
    for (final list in _pins.values) {
      list.clear();
    }
    revision.value++;
  }

  Future<void> _onOnline() async {
    if (!_canWork) return;
    await flush();
    requestPins(_self);
    for (final conv in {..._watched, ..._pins.keys}) {
      requestPins(conv);
    }
    requestSaved();
  }

  /// Reads the stored marks (no network needed), sends what waits and asks
  /// the server for the lists when online.
  Future<void> open() async {
    await load();
    if (!_canWork || !_socket.isOnline) return;
    fireAndLog(_tag, flush);
    requestPins(_self);
    requestSaved();
  }

  /// A chat is on screen: its stored pins show at once and are read again now,
  /// and again after every reconnect.
  Future<void> watch(String conv) async {
    _watched.add(conv);
    await load();
    if (_canWork && _socket.isOnline) requestPins(conv);
  }

  void unwatch(String conv) => _watched.remove(conv);

  bool isSaved(String msgId) => marks[msgId]?.isSaved ?? false;
  bool isPinned(String msgId) => marks[msgId]?.isPinned ?? false;

  /// Reads the marks of the messages that are not deleted into [marks] and
  /// the pin lists.
  Future<void> load() async {
    final org = _org;
    final me = _me;
    if (org == null || me == null) {
      _clear();
      return;
    }
    final rows = await _db.query(
      'SELECT k.* FROM message_marks k WHERE k.org_id = ? AND k.user_id = ? '
      'AND NOT EXISTS (SELECT 1 FROM messages m WHERE m.org_id = k.org_id '
      'AND m.user_id = k.user_id AND m.msg_id = k.msg_id AND m.is_deleted = 1)',
      [org, me],
    );
    if (org != _org || me != _me) return;
    final all = [for (final r in rows) MessageMark.fromRow(r)];
    marks.assignAll({for (final m in all) m.msgId: m});
    final pins = <String, List<MessageMark>>{};
    for (final m in all.where((m) => m.isPinned)) {
      pins.putIfAbsent(m.convId, () => []).add(m);
    }
    for (final conv in {..._pins.keys, ...pins.keys}) {
      final list = pins[conv] ?? <MessageMark>[];
      list.sort((a, b) {
        final byTime = b.pinnedTs.compareTo(a.pinnedTs);
        return byTime != 0
            ? byTime
            : (numericId(b.msgId) ?? 0).compareTo(numericId(a.msgId) ?? 0);
      });
      pinsOf(conv).assignAll(list);
    }
    revision.value++;
  }

  /// My saved messages that are on the phone or were read from the server,
  /// newest saved first. Local only.
  Future<List<SavedEntry>> savedList() async {
    final org = _org;
    final me = _me;
    if (org == null || me == null) return const [];
    final rows = await _db.query(
      'SELECT k.* FROM message_marks k WHERE k.org_id = ? AND k.user_id = ? '
      'AND COALESCE(k.want_saved, k.is_saved) = 1 ORDER BY k.saved_ts DESC, LENGTH(k.msg_id) DESC, k.msg_id DESC',
      [org, me],
    );
    final out = <SavedEntry>[];
    for (final r in rows) {
      final mark = MessageMark.fromRow(r);
      final found = await _db.query(
        'SELECT * FROM messages WHERE org_id = ? AND user_id = ? AND msg_id = ? LIMIT 1',
        [org, me, mark.msgId],
      );
      final message = found.isEmpty ? null : Message.fromRow(found.first);
      if (message?.isDeleted ?? false) continue;
      out.add(SavedEntry(mark: mark, message: message));
    }
    return out;
  }

  // ---- changes -------------------------------------------------------------

  Future<void> toggleSave(String msgId, {String conv = _self}) =>
      _change(conv, msgId, _Field.saved, null);

  Future<void> togglePin(String msgId, {String conv = _self}) =>
      _change(conv, msgId, _Field.pinned, null);

  Future<void> unpin(String msgId, {String conv = _self}) =>
      _change(conv, msgId, _Field.pinned, false);

  Future<void> unsave(String msgId) =>
      _change(marks[msgId]?.convId ?? '', msgId, _Field.saved, false);

  /// The row of a message, made when missing. A row made without knowing the
  /// chat takes it as soon as one is known.
  Future<void> _ensureRow(
    Sql sql,
    String org,
    String me,
    String msgId,
    String conv,
  ) async {
    final rows = await sql.query(
      'SELECT conv_id FROM message_marks WHERE org_id = ? AND user_id = ? AND msg_id = ?',
      [org, me, msgId],
    );
    if (rows.isEmpty) {
      var chat = conv;
      if (chat.isEmpty) {
        final own = await sql.query(
          'SELECT conv_id FROM messages WHERE org_id = ? AND user_id = ? AND msg_id = ? LIMIT 1',
          [org, me, msgId],
        );
        if (own.isNotEmpty) chat = idText(own.first['conv_id']);
      }
      await sql.insert(
        'INSERT INTO message_marks(org_id, user_id, conv_id, msg_id) VALUES(?,?,?,?)',
        [org, me, chat, msgId],
      );
    } else if (conv.isNotEmpty && idText(rows.first['conv_id']).isEmpty) {
      await sql.update(
        'UPDATE message_marks SET conv_id = ? WHERE org_id = ? AND user_id = ? AND msg_id = ?',
        [conv, org, me, msgId],
      );
    }
  }

  /// Writes the wish ([to]: null toggles what shows now) and sends it. A
  /// message with no server id cannot be marked (it is not in the server's
  /// store yet).
  Future<void> _change(
    String conv,
    String msgId,
    _Field field,
    bool? to,
  ) async {
    final org = _org;
    final me = _me;
    if (org == null || me == null) return;
    if (numericId(msgId) == null) {
      AppLog.w(_tag, 'ignored change of a message with no server id');
      return;
    }
    if (field == _Field.pinned &&
        conv.isNotEmpty &&
        !MarkCmd.isPinnable(conv)) {
      AppLog.w(_tag, 'ignored pin in a chat without pins');
      return;
    }
    final args = [org, me, msgId];
    String? did;
    await _db.transaction((sql) async {
      await _ensureRow(sql, org, me, msgId, conv);
      final rows = await sql.query(
        'SELECT * FROM message_marks WHERE org_id = ? AND user_id = ? AND msg_id = ?',
        args,
      );
      final now = MessageMark.fromRow(rows.first);
      final shows = field == _Field.saved ? now.isSaved : now.isPinned;
      final target = to ?? !shows;
      final confirmed = field == _Field.saved
          ? now.isConfirmedSaved
          : now.isConfirmedPinned;
      final want = target == confirmed ? null : (target ? 1 : 0);
      if (field == _Field.saved) {
        await sql.update(
          'UPDATE message_marks SET want_saved = ?, saved_ts = ? WHERE org_id = ? AND user_id = ? AND msg_id = ?',
          [want, DateTime.now().millisecondsSinceEpoch, ...args],
        );
        did = target ? 'save' : 'unsave';
      } else {
        await sql.update(
          'UPDATE message_marks SET want_pinned = ?, pinned_ts = CASE WHEN ? = 1 THEN ? ELSE pinned_ts END, '
          'pinned_by = CASE WHEN ? = 1 THEN ? ELSE pinned_by END '
          'WHERE org_id = ? AND user_id = ? AND msg_id = ?',
          [
            want,
            target && !confirmed ? 1 : 0,
            DateTime.now().millisecondsSinceEpoch,
            target && !confirmed ? 1 : 0,
            me,
            ...args,
          ],
        );
        did = target ? 'pin' : 'unpin';
      }
      await _dropEmpty(sql, org, me);
    });
    AppLog.i(_tag, 'queued $did id=$msgId');
    await load();
    fireAndLog(_tag, flush);
  }

  Future<void> _dropEmpty(Sql sql, String org, String me) => sql.update(
    'DELETE FROM message_marks WHERE org_id = ? AND user_id = ? AND is_saved = 0 AND is_pinned = 0 '
    'AND want_saved IS NULL AND want_pinned IS NULL',
    [org, me],
  );

  // ---- sending -------------------------------------------------------------

  /// Sends the wishes one at a time, oldest first. Stops at a gap or a rate
  /// limit and tries again later; a refusal ends that one wish.
  Future<void> flush() async {
    if (_isFlushing) {
      _wantsFlush = true;
      return;
    }
    _isFlushing = true;
    try {
      do {
        _wantsFlush = false;
        await _pass();
      } while (_wantsFlush);
    } finally {
      _isFlushing = false;
    }
  }

  Future<void> _pass() async {
    final pinnedIn = <String>{};
    while (_socket.isOnline && _canWork) {
      final row = await _nextWanted();
      if (row == null) break;
      final field = row.wantSaved != null ? _Field.saved : _Field.pinned;
      final out = await _sendOne(row, field);
      if (out == _Out.done && field == _Field.pinned) pinnedIn.add(row.convId);
      if (out == _Out.stopped) {
        _scheduleRetry();
        break;
      }
    }
    // The pin list is read again after my own change, as the web does.
    pinnedIn.forEach(requestPins);
  }

  Future<MessageMark?> _nextWanted() async {
    final rows = await _db.query(
      'SELECT k.* FROM message_marks k WHERE k.org_id = ? AND k.user_id = ? '
      '  AND (k.want_saved IS NOT NULL OR k.want_pinned IS NOT NULL) '
      'AND NOT EXISTS (SELECT 1 FROM messages m WHERE m.org_id = k.org_id '
      'AND m.user_id = k.user_id AND m.msg_id = k.msg_id AND m.is_deleted = 1) '
      'ORDER BY k.rowid LIMIT 1',
      [_org, _me],
    );
    return rows.isEmpty ? null : MessageMark.fromRow(rows.first);
  }

  void _scheduleRetry([Duration? after]) {
    _retry?.cancel();
    _retry = timer(after ?? retryDelay, () => fireAndLog(_tag, flush));
  }

  Future<_Out> _sendOne(MessageMark row, _Field field) async {
    final id = numericId(row.msgId);
    final org = _org;
    final me = _me;
    if (id == null || org == null || me == null) return _Out.dropped;
    final want = field == _Field.saved ? row.wantSaved! : row.wantPinned!;
    final action = field == _Field.saved
        ? (want ? MarkCmd.save : MarkCmd.unsave)
        : (want ? MarkCmd.pin : MarkCmd.unpin);
    final args = switch (action) {
      MarkCmd.save => MarkCmd.saveArgs(row.convId, id),
      MarkCmd.unsave => MarkCmd.unsaveArgs(id),
      MarkCmd.pin || _ => MarkCmd.pinArgs(row.convId, id),
    };
    try {
      await _socket.sdCall(action, args);
    } on SocketCallError catch (e) {
      return _refused(row, field, action, e);
    }
    if (org != _org || me != _me) return _Out.stopped;
    final scope = [org, me, row.msgId];
    await _db.transaction((sql) async {
      if (field == _Field.saved) {
        await sql.update(
          'UPDATE message_marks SET is_saved = ?, want_saved = NULL WHERE org_id = ? AND user_id = ? '
          'AND msg_id = ? AND want_saved = ?',
          [want ? 1 : 0, ...scope, want ? 1 : 0],
        );
      } else {
        await sql.update(
          'UPDATE message_marks SET is_pinned = ?, want_pinned = NULL, '
          'pinned_by = CASE WHEN ? = 1 THEN ? ELSE NULL END WHERE org_id = ? AND user_id = ? '
          'AND msg_id = ? AND want_pinned = ?',
          [want ? 1 : 0, want ? 1 : 0, me, ...scope, want ? 1 : 0],
        );
      }
      await _dropEmpty(sql, org, me);
    });
    AppLog.i(_tag, '$action ok id=${row.msgId}');
    await load();
    return _Out.done;
  }

  Future<_Out> _refused(
    MessageMark row,
    _Field field,
    String action,
    SocketCallError e,
  ) async {
    AppLog.w(_tag, '$action failed code=${e.code} id=${row.msgId}');
    if (e.isConnectionGap) return _Out.stopped;
    if (e.code == 'rate_limited' || e.code == 'busy') return _Out.stopped;
    final org = _org;
    final me = _me;
    if (org == null || me == null) return _Out.dropped;
    final scope = [org, me, row.msgId];
    if (e.code == 'not_found') {
      await _db.update(
        'DELETE FROM message_marks WHERE org_id = ? AND user_id = ? AND msg_id = ?',
        scope,
      );
      _notify(row.convId == _self ? noteGone : messageGone);
    } else {
      await _db.transaction((sql) async {
        await sql.update(
          field == _Field.saved
              ? 'UPDATE message_marks SET want_saved = NULL WHERE org_id = ? AND user_id = ? AND msg_id = ?'
              : 'UPDATE message_marks SET want_pinned = NULL WHERE org_id = ? AND user_id = ? AND msg_id = ?',
          scope,
        );
        await _dropEmpty(sql, org, me);
      });
      _notify(_noticeFor(field, e, row.convId));
    }
    await load();
    return _Out.dropped;
  }

  /// A full list says so in the server's words (my notes keep their own).
  String _noticeFor(_Field field, SocketCallError e, String conv) {
    if (e.code != 'limit') return couldNot;
    if (field == _Field.saved) {
      return e.message.isNotEmpty
          ? e.message
          : 'Your saved list is full. Remove some first';
    }
    if (conv == _self) {
      return 'You can pin at most ${pinMax.value} notes. Unpin one first';
    }
    return e.message.isNotEmpty
        ? e.message
        : AppTexts.pinLimit(pinMax.value);
  }

  void _notify(String text) {
    if (!_notices.isClosed) _notices.add(text);
  }

  // ---- reading -------------------------------------------------------------

  /// Asks for the pin list of [conv] once for a burst of asks.
  void requestPins([String conv = _self]) {
    if (!MarkCmd.isPinnable(conv)) return;
    _pinConvs.add(conv);
    if (_isReadingPins || _pinsTimer != null) return;
    _pinsTimer = timer(readDelay, () {
      _pinsTimer = null;
      fireAndLog(_tag, _readPins);
    });
  }

  Future<void> _readPins() async {
    _isReadingPins = true;
    final convs = _pinConvs.toList();
    _pinConvs.clear();
    try {
      for (final conv in convs) {
        await refreshPins(conv);
      }
    } finally {
      _isReadingPins = false;
      if (_pinConvs.isNotEmpty) requestPins(_pinConvs.first);
    }
  }

  void requestSaved() {
    if (_isReadingSaved) {
      _savedAgain = true;
      return;
    }
    if (_savedTimer != null) return;
    _savedTimer = timer(readDelay, () {
      _savedTimer = null;
      fireAndLog(_tag, _readSaved);
    });
  }

  Future<void> _readSaved() async {
    _isReadingSaved = true;
    try {
      await refreshSaved();
    } finally {
      _isReadingSaved = false;
      if (_savedAgain) {
        _savedAgain = false;
        requestSaved();
      }
    }
  }

  Future<Map<String, dynamic>?> _read(
    String action,
    Map<String, dynamic> args,
  ) async {
    try {
      return await _gate.run(() => _socket.sdCall(action, args));
    } on SocketCallError catch (e) {
      AppLog.w(_tag, '$action failed code=${e.code}');
      return null;
    }
  }

  /// One `msg.pins` read now (through the gate); the server's list replaces
  /// what was confirmed, wishes that wait stay.
  Future<void> refreshPins([String conv = _self]) async {
    if (!_canWork || !_socket.isOnline || !MarkCmd.isPinnable(conv)) return;
    final org = _org;
    final me = _me;
    pinReads++;
    final data = await _read(MarkCmd.pins, MarkCmd.pinsArgs(conv));
    if (data == null || org != _org || me != _me) return;
    await _applyPins(org!, me!, conv, data);
  }

  Future<void> refreshSaved() async {
    if (!_canWork || !_socket.isOnline) return;
    final org = _org;
    final me = _me;
    savedReads++;
    final data = await _read(MarkCmd.saved, MarkCmd.savedIdsArgs);
    if (data == null || org != _org || me != _me) return;
    await _applySaved(org!, me!, data);
  }

  /// One page of `msg.saved` from [offset], stored for the saved list. Null
  /// when it could not be read.
  Future<({int total, int count})?> refreshSavedPage(int offset) async {
    if (!_canWork || !_socket.isOnline) return null;
    final org = _org;
    final me = _me;
    final data = await _read(MarkCmd.saved, MarkCmd.savedPageArgs(offset));
    final list = data?['items'];
    if (list is! List || org != _org || me != _me) return null;
    final items = <_Item>[];
    for (final raw in list) {
      if (raw is! Map) continue;
      final item = await _itemOf(raw, idText(raw['conv']));
      if (item != null) {
        items.add(item.copyWith(markTs: intOf(raw['savedTs'])));
      }
    }
    await _db.transaction((sql) async {
      final deleted = await _deletedAmong(sql, org!, me!);
      for (final i in items) {
        if (deleted.contains(i.msgId)) continue;
        await _ensureRow(sql, org, me, i.msgId, i.conv);
        await sql.update(
          'UPDATE message_marks SET is_saved = 1, saved_ts = ?, sender = ?, msg_ts = ?, msg_kind = ?, '
          'body = ?, preview = ? WHERE org_id = ? AND user_id = ? AND msg_id = ?',
          [i.markTs, i.sender, i.ts, i.kind, i.body, i.words, org, me, i.msgId],
        );
      }
    });
    await load();
    return (total: intOf(data!['total']), count: list.length);
  }

  /// A message as `msg.pins` and `msg.saved` give it; its envelope is opened
  /// here, before anything is stored.
  Future<_Item?> _itemOf(Map message, String conv, {Object? id}) async {
    final msgId = numericId(id ?? message['id']);
    if (msgId == null) return null;
    final body = idText(message['text']);
    var words = body;
    if (body.startsWith('e2e1:')) {
      words = '';
      final open = opener;
      if (open != null) {
        try {
          words = await open(body, conv) ?? '';
        } catch (e, st) {
          AppLog.e(_tag, e, st, 'open marked message $msgId');
        }
      }
    }
    return _Item(
      msgId: '$msgId',
      conv: conv,
      sender: idText(message['from']),
      ts: intOf(message['ts']),
      kind: idText(message['kind']),
      body: body,
      words: words,
    );
  }

  Future<Set<String>> _deletedAmong(Sql sql, String org, String me) async {
    final rows = await sql.query(
      'SELECT msg_id FROM messages WHERE org_id = ? AND user_id = ? AND is_deleted = 1',
      [org, me],
    );
    return {for (final r in rows) idText(r['msg_id'])};
  }

  Future<void> _applyPins(
    String org,
    String me,
    String conv,
    Map<String, dynamic> data,
  ) async {
    final list = data['pins'];
    if (list is! List) return;
    final max = numericId(data['max']);
    if (max != null && max > 0) pinMax.value = max;
    final items = <_Item>[];
    for (final raw in list) {
      if (raw is! Map) continue;
      final message = raw['message'];
      final item = await _itemOf(
        message is Map ? message : const {},
        conv,
        id: raw['id'],
      );
      if (item != null) {
        items.add(
          item.copyWith(markTs: intOf(raw['ts']), by: idText(raw['by'])),
        );
      }
    }
    if (org != _org || me != _me) return;
    await _db.transaction((sql) async {
      final deleted = await _deletedAmong(sql, org, me);
      await sql.update(
        'UPDATE message_marks SET is_pinned = 0, pinned_by = NULL WHERE org_id = ? AND user_id = ? AND conv_id = ? AND is_pinned = 1',
        [org, me, conv],
      );
      for (final i in items) {
        if (deleted.contains(i.msgId)) continue;
        await _ensureRow(sql, org, me, i.msgId, conv);
        await sql.update(
          'UPDATE message_marks SET is_pinned = 1, pinned_by = ?, pinned_ts = ?, sender = ?, msg_ts = ?, '
          'msg_kind = ?, body = ?, preview = ? WHERE org_id = ? AND user_id = ? AND msg_id = ?',
          [
            i.by,
            i.markTs,
            i.sender,
            i.ts,
            i.kind,
            i.body,
            i.words,
            org,
            me,
            i.msgId,
          ],
        );
      }
      await _dropEmpty(sql, org, me);
    });
    await load();
  }

  Future<void> _applySaved(
    String org,
    String me,
    Map<String, dynamic> data,
  ) async {
    final list = data['ids'];
    if (list is! List) return;
    await _db.transaction((sql) async {
      final deleted = await _deletedAmong(sql, org, me);
      await sql.update(
        'UPDATE message_marks SET is_saved = 0 WHERE org_id = ? AND user_id = ? AND is_saved = 1',
        [org, me],
      );
      for (final raw in list) {
        final id = numericId(raw);
        if (id == null || deleted.contains('$id')) continue;
        await _setConfirmedSaved(sql, org, me, '$id', true);
      }
      await _dropEmpty(sql, org, me);
    });
    await load();
  }

  Future<void> _setConfirmedSaved(
    Sql sql,
    String org,
    String me,
    String msgId,
    bool isSaved,
  ) async {
    if (isSaved) await _ensureRow(sql, org, me, msgId, '');
    await sql.update(
      'UPDATE message_marks SET is_saved = ? WHERE org_id = ? AND user_id = ? AND msg_id = ?',
      [isSaved ? 1 : 0, org, me, msgId],
    );
  }

  // ---- events --------------------------------------------------------------

  /// `pins_changed` re-reads that chat's pins once for a burst; with
  /// `deleted: true` the message was deleted for everyone: its marks go at
  /// once, no read. `saved_changed` sets one message; a "deleted" event drops
  /// the message's marks.
  Future<void> onEvent(Map<String, dynamic> e) async {
    if (!_socket.isCurrent(e) || !_canWork) return;
    final isSd = e['type'] == 'sd_event';
    final name = isSd ? e['event'] : e['type'];
    final data = isSd
        ? ((e['data'] as Map?)?.cast<String, dynamic>() ?? const {})
        : e;
    if (name == MarkEvents.pinsChanged) {
      final conv = idText(data['conv']);
      if (!MarkCmd.isPinnable(conv)) return;
      if (data['deleted'] == true && idText(data['id']).isNotEmpty) {
        await forget(idText(data['id']));
      } else {
        requestPins(conv);
      }
    } else if (name == MarkEvents.savedChanged) {
      await _onSavedChanged(data);
    } else if (MarkEvents.deleted.contains(name)) {
      await forget(idText(data['messageId']));
    }
  }

  Future<void> _onSavedChanged(Map<String, dynamic> data) async {
    final id = numericId(data['id']);
    final org = _org;
    final me = _me;
    if (id == null || org == null || me == null) return;
    final isSaved = data['saved'] == true;
    await _db.transaction((sql) async {
      final deleted = await _deletedAmong(sql, org, me);
      if (isSaved && deleted.contains('$id')) return;
      await _setConfirmedSaved(sql, org, me, '$id', isSaved);
      await _dropEmpty(sql, org, me);
    });
    await load();
  }

  /// A deleted message drops its marks and any wish that waits for it.
  Future<void> forget(String msgId) async {
    final org = _org;
    final me = _me;
    if (msgId.isEmpty || org == null || me == null) return;
    final dropped = await _db.update(
      'DELETE FROM message_marks WHERE org_id = ? AND user_id = ? AND msg_id = ?',
      [org, me, msgId],
    );
    if (dropped > 0) await load();
  }
}

class _Item {
  const _Item({
    required this.msgId,
    required this.conv,
    required this.sender,
    required this.ts,
    required this.kind,
    required this.body,
    required this.words,
    this.markTs = 0,
    this.by = '',
  });

  final String msgId;
  final String conv;
  final String sender;
  final int ts;
  final String kind;
  final String body;
  final String words;

  /// When it was pinned or saved.
  final int markTs;
  final String by;

  _Item copyWith({int? markTs, String? by}) => _Item(
    msgId: msgId,
    conv: conv,
    sender: sender,
    ts: ts,
    kind: kind,
    body: body,
    words: words,
    markTs: markTs ?? this.markTs,
    by: by ?? this.by,
  );
}
