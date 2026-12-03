import 'dart:async';
import 'dart:convert';

import 'package:get/get.dart';

import '../../core/debug/records_log.dart';
import '../../core/debug/seed_messages.dart';
import '../../core/debug/seed_tickets.dart';
import '../../core/debug/seed_ui.dart';
import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/network/ws_actions.dart';
import 'package:connectum/data/db/db.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/socket/socket.dart';
import '../records/paged_read.dart';
import '../records/record_commands.dart';
import '../records/record_size.dart';
import '../session_store.dart';
import 'form_options_repository.dart';
import 'form_submitter.dart';
import 'message_repository.dart';

/// A submission the server accepted: [isPending] when it waits for approval.
class SavedRecord {
  const SavedRecord({
    required this.id,
    required this.tstruct,
    this.isPending = false,
    this.isDuplicate = false,
    this.isNotPosted = false,
  });

  final int id;
  final String tstruct;
  final bool isPending;

  /// The answer to a repeated `cid`: nothing was saved twice.
  final bool isDuplicate;

  /// A chat was given and the record was saved, but the server could not
  /// post the card (`message: null`).
  final bool isNotPosted;
}

class SubmissionRepository extends GetxService {
  SubmissionRepository(
    this._db,
    this._session,
    this._socket,
    this._messages,
    this._options,
  );

  static const notPostedReason =
      "Couldn't post to this chat. Nothing was saved.";

  /// The queue entries older versions left behind.
  static const _legacyKinds = "('form_submit','form_edit','form_resubmit')";
  static const _keptKind = 'form_kept';

  final AppDatabase _db;
  final SessionStore _session;
  final SocketService _socket;
  final MessageRepository _messages;
  final FormOptionsRepository _options;

  final submissions = <FormSubmission>[].obs;

  final _saved = StreamController<SavedRecord>.broadcast();

  /// A new submission the server accepted (`tstruct.submit` answered, or
  /// answered again for the same `cid` with `duplicate: true`): saved, or
  /// waiting for approval. Auto-send rules have already run by now.
  Stream<SavedRecord> get saved => _saved.stream;

  /// The forms the cached submissions belong to, by form name: full ones where
  /// a definition was fetched, captions only otherwise.
  final definitions = <String, FormDefinition>{}.obs;
  final isLoaded = false.obs;

  /// Saves an older version queued and never settled, oldest first. They are
  /// only reviewed or discarded, never sent from here.
  final legacy = <LegacyForm>[].obs;

  /// Sends a save and waits for the answer.
  late final submitter = FormSubmitter(_socket);

  bool get isOnline => SeedUi.isActive || _socket.isOnline;

  String? get _org => _session.orgId;
  String? get _me => _session.userId;

  StreamSubscription<Map<String, dynamic>>? _events;

  @override
  void onClose() {
    _events?.cancel();
    super.onClose();
  }

  /// `submission_rejected` (a decline or a return): the local row takes the
  /// event's status at once (`rejected`, or `returned` with a resend allowed),
  /// then the list is read again so the server has the last word. Public for
  /// tests.
  Future<void> onEvent(Map<String, dynamic> e) async {
    if (e['type'] != 'sd_event' || e['event'] != RecordEvents.rejected) return;
    final verdict = SubmissionVerdict.tryParse(e['data']);
    final org = _org;
    final me = _me;
    if (verdict == null || org == null || me == null) return;
    await _db.update(
      'UPDATE form_submissions SET status = ?, rejection_json = ? '
      'WHERE org_id = ? AND user_id = ? AND submission_id = ?',
      [
        verdict.status,
        jsonEncode({
          'returned': verdict.isReturned,
          'allowResubmit': verdict.isReturned,
        }),
        org,
        me,
        '${verdict.id}',
      ],
    );
    await reload();
    fireAndLog('submission_repository', () => syncFromServer());
  }

  @override
  void onInit() {
    super.onInit();
    _socket.listenOnline('submissions', _onOnline);
    _events = _socket.events.listen(
      (e) => fireAndLog('submission_repository', () => onEvent(e)),
      onError: streamOnError('submission_repository'),
    );
    ever(_session.current, (_) {
      // The other organisation's forms go before the new one's first read.
      submissions.clear();
      definitions.clear();
      legacy.clear();
      isLoaded.value = false;
      reload();
    });
    reload();
  }

  Future<void> reload() async {
    if (SeedUi.isActive) {
      definitions.assignAll(SeedUi.definitions());
      submissions.assignAll(SeedUi.submissions());
      legacy.assignAll(SeedUi.legacyForms);
      isLoaded.value = true;
      return;
    }
    if (_org == null || _me == null) {
      submissions.clear();
      definitions.clear();
      legacy.clear();
      return;
    }
    final defs = await _db.query(
      'SELECT name, scope, definition_json, rev, fetched_ts FROM form_definitions WHERE org_id = ? AND user_id = ?',
      [_org, _me],
    );
    final rows = await _db.query(
      'SELECT * FROM form_submissions WHERE org_id = ? AND user_id = ? ORDER BY ts DESC',
      [_org, _me],
    );
    definitions.assignAll({
      for (final d in defs)
        idText(d['name']): FormDefinition.parse(
          idText(d['name']),
          idText(d['scope']),
          idText(d['definition_json']),
          rev: idText(d['rev']),
          fetchedTs: intOf(d['fetched_ts']),
        ),
    });
    final all = rows.map(FormSubmission.fromRow).toList();
    submissions.assignAll([
      for (final s in all)
        if (!s.submissionId.startsWith('temp-')) s,
    ]);
    final queued = await _db.query(
      'SELECT * FROM outbox WHERE org_id = ? AND user_id = ? AND kind IN $_legacyKinds ORDER BY id',
      [_org, _me],
    );
    legacy.assignAll([
      for (final r in queued) _legacyOf(OutboxEntry.fromRow(r), all),
    ]);
    isLoaded.value = true;
  }

  LegacyForm _legacyOf(OutboxEntry e, List<FormSubmission> rows) {
    final name = idText(e.payload['name']).isNotEmpty
        ? idText(e.payload['name'])
        : rows.where((s) => s.submissionId == e.refId).firstOrNull?.tstruct ??
              '';
    return LegacyForm.fromEntry(
      e,
      name: name,
      scope: definitions[name]?.scope ?? '',
      caption: definitions[name]?.caption ?? '',
    );
  }

  /// The leftover item behind a card with the local message id [refId].
  LegacyForm? legacyFor(String refId) =>
      legacy.where((l) => l.isNew && l.refId == refId).firstOrNull;

  FormSubmission? submissionById(String id) {
    for (final s in submissions) {
      if (s.submissionId == id) return s;
    }
    return null;
  }

  /// One submission for a card or the detail page. A submission of mine comes
  /// from the cache (it has the grid sections); anyone else's comes from the
  /// form message it was shared in, when that is given.
  Future<FormCardData?> cardFor(
    String id, {
    String? convId,
    String? msgId,
  }) async {
    final mine = submissionById(id);
    if (mine != null) {
      return FormCardData.fromSubmission(
        mine,
        definition: definitions[mine.tstruct],
      );
    }
    if (convId == null || msgId == null) return null;
    Message? message;
    if (SeedUi.isActive) {
      for (final m in SeedMessages.of(convId)) {
        if (m.msgId == msgId) message = m;
      }
    } else if (_org != null && _me != null) {
      final rows = await _db.query(
        'SELECT * FROM messages WHERE org_id = ? AND user_id = ? AND conv_id = ? AND msg_id = ?',
        [_org, _me, convId, msgId],
      );
      if (rows.isNotEmpty) message = Message.fromRow(rows.first);
    }
    if (message == null) return null;
    final card = FormCardData.fromMessage(message);
    if (card == null) return null;
    return FormCardData.fromMessage(
      message,
      definition: definitions[card.structure],
    );
  }

  // ---- saving -----------------------------------------------------------------

  /// Sends [save] and waits. Nothing is written before the server says yes,
  /// and nothing is kept for later when it does not.
  Future<SubmitOutcome> send(FormSave save) async {
    if (SeedUi.isActive) return _seedSend(save);
    final org = _org;
    final user = _me;
    if (org == null || user == null) {
      return const SubmitOutcome(
        SubmitStatus.refused,
        message: SubmitOutcome.failedText,
      );
    }
    final action = _actionOf(save);
    AppLog.i(
      'submission',
      'form send $action name=${save.name} cid=${save.cid}',
    );
    final outcome = await submitter.send(action, _argsOf(save));
    AppLog.i(
      'submission',
      'form answer ${outcome.status.name} ${outcome.code} cid=${save.cid}',
    );
    if (outcome.status == SubmitStatus.invalid) {
      await _dropRefusedLists(save.name, outcome.details);
    }
    // The account changed while waiting: its rows are not this person's.
    if (!outcome.isSaved || _org != org || _me != user) return outcome;
    try {
      await _adopt(save, outcome.data);
    } catch (e, st) {
      // The server has it; the next list read brings it.
      AppLog.e('submission_repository', e, st, 'store saved record');
    }
    await _dropKeptLists();
    fireAndLog('submission_repository', () => syncFromServer());
    if (save.isCreate) _announce(save, outcome.data);
    return outcome;
  }

  /// A new record that goes into a chat the server refused before saving.
  static bool isChatRefused(FormSave save, SubmitOutcome outcome) =>
      save.isCreate &&
      save.chat != null &&
      outcome.status == SubmitStatus.refused &&
      (outcome.code == 'not_found' || outcome.code == 'invalid');

  static String _actionOf(FormSave save) => switch (save.kind) {
    FormSaveKind.create => submitCommand(save.scope),
    FormSaveKind.edit => RecordCmd.update,
    FormSaveKind.resubmit => RecordCmd.resubmit,
  };

  static Map<String, dynamic> _argsOf(FormSave save) => save.isCreate
      ? submitArgs({
          'name': save.name,
          'values': save.values,
          'chat': save.chat,
        }, save.cid)
      : {
          'id': int.tryParse(save.submissionId ?? '') ?? save.submissionId,
          'values': save.values,
          'cid': save.cid,
        };

  void _announce(FormSave save, Map<String, dynamic> data) {
    final submission = data['submission'];
    final id = submission is Map ? idNumber(submission['id']) : null;
    if (id == null || _saved.isClosed) return;
    _saved.add(
      SavedRecord(
        id: id,
        tstruct: save.name,
        isPending: data['recordStatus'] == 'pending',
        isDuplicate: data['duplicate'] == true,
        isNotPosted:
            save.chat != null &&
            data.containsKey('message') &&
            data['message'] == null &&
            data['recordStatus'] != 'pending',
      ),
    );
  }

  /// The server's record in the cache, and for a new one posted into a chat
  /// its one card there.
  Future<void> _adopt(FormSave save, Map<String, dynamic> data) async {
    final raw = data['submission'];
    if (raw is! Map) return;
    final submission = <String, dynamic>{
      'tstruct': save.name,
      'by': _me,
      'ts': DateTime.now().millisecondsSinceEpoch,
      'values': save.values,
      ...raw.cast<String, dynamic>(),
    };
    final chat = save.isCreate ? save.chat : null;
    await _db.transaction((sql) async {
      await _upsertServer(sql, submission, recordStatus: data['recordStatus']);
      if (chat != null) await _putCard(sql, chat, save, submission, data);
    });
    await reload();
    if (chat != null) await _messages.reloadAfterLocalChange();
  }

  /// One card per record. With the server's message id it is the same row the
  /// live `form_message` writes, whichever comes first. Waiting for approval
  /// nothing is posted yet: a local card stands in until the real one comes.
  Future<void> _putCard(
    Sql sql,
    String chat,
    FormSave save,
    Map<String, dynamic> submission,
    Map<String, dynamic> data,
  ) async {
    final id = idText(submission['id']);
    final message = data['message'] is Map ? data['message'] as Map : null;
    final serverId = idText(message?['id']);
    final isPending = data['recordStatus'] == 'pending';
    if (id.isEmpty || serverId.isEmpty && !isPending) return;
    final values = submission['values'];
    final labels = submission['labels'];
    final json = pendingFormJson(
      id,
      save.name,
      save.caption,
      values is Map ? values.cast<String, dynamic>() : save.values,
      definitions[save.name],
      _me ?? '',
      labels: labels is Map ? labels.cast<String, dynamic>() : const {},
    );
    if (serverId.isNotEmpty) {
      final exists = await sql.query(
        'SELECT 1 FROM messages WHERE org_id = ? AND user_id = ? AND msg_id = ?',
        [_org, _me, serverId],
      );
      if (exists.isNotEmpty) {
        // The live event came first: it keeps its row and takes the cid.
        await sql.update(
          'UPDATE messages SET cid = COALESCE(cid, ?) WHERE org_id = ? AND user_id = ? AND msg_id = ?',
          [save.cid, _org, _me, serverId],
        );
        return;
      }
    } else {
      final posted = await sql.query(
        "SELECT form_json FROM messages WHERE org_id = ? AND user_id = ? AND conv_id = ? AND kind = 'form'",
        [_org, _me, chat],
      );
      if (posted.any((r) => _submissionIdOf(r['form_json']) == id)) return;
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    final ts = message?['ts'] == null ? now : intOf(message!['ts']);
    await sql.insert(
      'INSERT OR REPLACE INTO messages(org_id, user_id, msg_id, conv_id, sender, is_mine, kind, text, ts, status, form_json, cid, local_seq) '
      "VALUES(?,?,?,?,?,1,'form',?,?,'sent',?,?,?)",
      [
        _org,
        _me,
        serverId.isNotEmpty ? serverId : 'temp-$now',
        chat,
        _me,
        '${save.caption.isEmpty ? save.name : save.caption} submitted',
        ts,
        json,
        save.cid,
        serverId.isNotEmpty ? 0 : now,
      ],
    );
  }

  static String _submissionIdOf(Object? formJson) {
    try {
      final f = jsonDecode(idText(formJson));
      return f is Map ? idText(f['submissionId']) : '';
    } on FormatException {
      return '';
    }
  }

  /// The form document a card is built from, as a form message carries it:
  /// the fields in the form's order with their shown values. Grid sections
  /// are left out, as the server leaves them out of a form message.
  static String pendingFormJson(
    String id,
    String name,
    String caption,
    Map<String, dynamic> values,
    FormDefinition? def,
    String by, {
    Map<String, dynamic> labels = const {},
  }) {
    final fields = <Map<String, dynamic>>[];
    final hidden = def?.recordHidden ?? const <String>{};
    final order = [
      if (def != null)
        for (final f in def.fields)
          if (!def.isGridSection(f.section) && values.containsKey(f.name))
            f.name,
      for (final k in values.keys)
        if (!(def?.fieldOf(k) != null) && values[k] is! List) k,
    ];
    for (final k in order.toSet()) {
      final v = values[k];
      if (hidden.contains(k)) continue;
      if (v is List && v.isNotEmpty && v.first is Map) continue;
      fields.add({
        'name': k,
        'caption': def?.captionOf(k) ?? FormEntry.humanize(k),
        'value': v,
        if (labels[k] != null) 'label': labels[k],
      });
    }
    return jsonEncode({
      'structure': name,
      'scope': def?.scope ?? '',
      'caption': caption.isNotEmpty
          ? caption
          : (def?.caption.isNotEmpty ?? false)
          ? def!.caption
          : name,
      'submissionId': id,
      'by': by,
      'fields': fields,
    });
  }

  /// The `sd` action of a new submission, by the form's scope.
  static String submitCommand(String scope) =>
      scope == 'user' ? RecordCmd.userSubmit : RecordCmd.submit;

  /// The request of a new submission: the name, the values and the one `cid`
  /// of the save; `chat` only when the form is posted into a chat. Never a
  /// `ref` or `meta`.
  static Map<String, dynamic> submitArgs(
    Map<String, dynamic> payload,
    String cid,
  ) => {
    'name': idText(payload['name']),
    'values': payload['values'],
    if (payload['chat'] != null) 'chat': payload['chat'],
    'cid': cid,
  };

  /// Why a save of [values] cannot be sent: it is over the 256 KB a request
  /// may be, with the largest fields named. Null when it fits. A fresh save
  /// measures the same request the flusher builds.
  String? sizeProblem(
    String name,
    Map<String, dynamic> values, {
    required String cid,
    String scope = '',
    String? chat,
  }) {
    final args = submitArgs({
      'name': name,
      'values': values,
      'chat': chat,
    }, cid);
    return _sizeReason(
      submitCommand(scope.isNotEmpty ? scope : definitions[name]?.scope ?? ''),
      args,
      values,
      name,
    );
  }

  /// [sizeProblem] for an edit or a resubmit of submission [id].
  String? editSizeProblem(
    String name,
    String id,
    Map<String, dynamic> values, {
    required String cid,
    bool isResubmit = false,
  }) => _sizeReason(
    isResubmit ? RecordCmd.resubmit : RecordCmd.update,
    {'id': id, 'values': values, 'cid': cid},
    values,
    name,
  );

  String? _sizeReason(
    String action,
    Map<String, dynamic> args,
    Map<String, dynamic> values,
    String name,
  ) {
    final bytes = RecordSize.requestBytes(action, args);
    if (bytes <= RecordSize.limit) return null;
    final def = definitions[name];
    return RecordSize.message(
      bytes,
      values,
      (key) => def?.fieldOf(key)?.caption ?? key,
    );
  }

  /// Deletes a submission of mine (`submissions.delete {id}`). Needs a
  /// connection and is never queued. Null when it is gone; otherwise the
  /// words to show (never the raw server code). The list, and with it My
  /// Work Space, is read again afterwards; the history rows of the record
  /// stay on the server.
  Future<String?> deleteSubmission(String id) async {
    final number = int.tryParse(id);
    if (number == null) return "That submission isn't sent yet.";
    if (SeedUi.isActive) {
      submissions.removeWhere((s) => s.submissionId == id);
      return null;
    }
    final org = _org;
    final user = _me;
    if (org == null || user == null) return deleteFailed;
    if (!_socket.isOnline) return 'Needs a connection';
    try {
      await _socket.sdCall(RecordCmd.delete, {'id': number});
    } on SocketCallError catch (e) {
      if (e.code == 'not_found') {
        await _forget(id);
        return 'That submission no longer exists.';
      }
      fireAndLog('submission_repository', () => syncFromServer());
      // The server's own words where it sent them.
      final said = e.message.trim();
      if (!e.isConnectionGap && said.isNotEmpty) return said;
      return switch (e.code) {
        'submission_locked' =>
          "It can't be deleted while it waits for approval or after it was approved.",
        'forbidden' =>
          definitions[submissionById(id)?.tstruct ?? '']?.creatorCanDelete ==
                  false
              ? cannotDeleteOwn
              : 'Only the person who submitted it can delete it.',
        'rate_limited' => 'Too many requests. Try again in a moment.',
        _ => e.isConnectionGap ? 'Needs a connection' : deleteFailed,
      };
    }
    await _forget(id);
    fireAndLog('submission_repository', () => syncFromServer());
    return null;
  }

  static const cannotDeleteOwn =
      "Records of this form can't be deleted by the person who created them.";

  static const deleteFailed = "Couldn't delete it. Try again.";

  Future<void> _forget(String id) async {
    await _db.update(
      'DELETE FROM form_submissions WHERE org_id = ? AND user_id = ? AND submission_id = ?',
      [_org, _me, id],
    );
    await reload();
  }

  // ---- leftovers of the old queue ------------------------------------------

  /// [item] with the form it belongs to, asked from the server when an unsent
  /// edit names no cached record. Null when it cannot be had.
  Future<LegacyForm?> resolveLegacy(LegacyForm item) async {
    if (item.name.isNotEmpty) return item;
    try {
      final data = await _socket.sdCall(RecordCmd.get, {
        'id': int.tryParse(item.refId) ?? item.refId,
      });
      final s = data['submission'];
      final name = s is Map ? idText(s['tstruct']) : '';
      if (name.isEmpty) return null;
      final scope = s is Map ? idText(s['scope']) : '';
      return item.withForm(name, scope == 'user' ? 'user' : '', name);
    } on SocketCallError catch (e) {
      AppLog.w('submission_repository', 'legacy record ${e.code}');
      return null;
    }
  }

  /// A card with a local id goes: the leftover behind it, or a card that
  /// stands in for a record waiting for approval.
  Future<void> discardCard(String msgId) async {
    final item = legacyFor(msgId);
    if (item != null) return discardLegacy(item);
    if (SeedUi.isActive) return;
    await _db.update(
      'DELETE FROM messages WHERE org_id = ? AND user_id = ? AND msg_id = ?',
      [_org, _me, msgId],
    );
    await _messages.reloadAfterLocalChange();
  }

  /// The item, its local row and its card go.
  Future<void> discardLegacy(LegacyForm item) async {
    if (SeedUi.isActive) {
      SeedUi.legacyForms.removeWhere((l) => l.rowId == item.rowId);
      legacy.removeWhere((l) => l.rowId == item.rowId);
      return;
    }
    await _db.transaction((sql) async {
      await sql.update(
        'DELETE FROM outbox WHERE org_id = ? AND user_id = ? AND id = ?',
        [_org, _me, item.rowId],
      );
      if (!item.refId.startsWith('temp-')) return;
      for (final (table, column) in const [
        ('form_submissions', 'submission_id'),
        ('messages', 'msg_id'),
      ]) {
        await sql.update(
          'DELETE FROM $table WHERE org_id = ? AND user_id = ? AND $column = ?',
          [_org, _me, item.refId],
        );
      }
    });
    await reload();
    await _messages.reloadAfterLocalChange();
    fireAndLog('submission_repository', () => syncFromServer());
  }

  // ---- answers the person chose to keep ------------------------------------

  /// Where the kept answers of a new record of [name] are held.
  static String newKey(String name) => 'new:$name';

  final _seedKept = <String, KeptAnswers>{};

  Future<KeptAnswers?> kept(String key) async {
    if (SeedUi.isActive) return _seedKept[key];
    final rows = await _db.query(
      "SELECT * FROM outbox WHERE org_id = ? AND user_id = ? AND ref_id = ? AND kind = '$_keptKind' ORDER BY id DESC LIMIT 1",
      [_org, _me, key],
    );
    if (rows.isEmpty) return null;
    final entry = OutboxEntry.fromRow(rows.first);
    final values = entry.payload['values'];
    if (values is! Map) return null;
    final isRemembered =
        DateTime.now().millisecondsSinceEpoch - entry.createdTs <
        LegacyForm.cidMemory.inMilliseconds;
    return KeptAnswers(
      values.cast<String, dynamic>(),
      cid: isRemembered ? entry.cid : null,
    );
  }

  /// Keeps what was typed, only because the person asked (or the session ended
  /// under the form). It is never sent from here. [cid] goes with it when a
  /// save may already have run.
  Future<void> keepAnswers(
    String key,
    Map<String, dynamic> values, {
    required String org,
    required String user,
    String? cid,
  }) async {
    if (SeedUi.isActive) {
      _seedKept[key] = KeptAnswers(values, cid: cid);
      return;
    }
    await _db.transaction((sql) async {
      await sql.update(_dropKeptRows, [org, user, key]);
      await sql.insert(
        'INSERT INTO outbox(org_id, user_id, conv_id, kind, payload_json, ref_id, status, created_ts, cid) '
        "VALUES(?,?,'','$_keptKind',?,?,'kept',?,?)",
        [
          org,
          user,
          jsonEncode({'values': values}),
          key,
          DateTime.now().millisecondsSinceEpoch,
          cid,
        ],
      );
    });
  }

  Future<void> dropKept(String key) async {
    if (SeedUi.isActive) {
      _seedKept.remove(key);
      return;
    }
    await _db.update(_dropKeptRows, [_org, _me, key]);
  }

  static const _dropKeptRows =
      'DELETE FROM outbox WHERE org_id = ? AND user_id = ? AND ref_id = ? '
      "AND kind = '$_keptKind'";

  Future<void> _dropKeptLists() async {
    try {
      await _options.dropAfterSave();
    } on Object catch (e, st) {
      AppLog.e('submission_repository', e, st, 'drop kept lists');
    }
  }

  /// A choice the server refused: the lists kept for that field are dropped,
  /// so the next time the form opens it asks again.
  Future<void> _dropRefusedLists(String name, Object? details) async {
    final fields = details is Map ? details['fields'] : null;
    if (fields is! Map) return;
    final def = definitions[name];
    if (def == null || _org == null || _me == null) return;
    for (final key in fields.keys) {
      final field = def.fieldOf(idText(key).split('.').last);
      if (field == null ||
          field.type != 'selection' && field.raw['peopleQuery'] == null) {
        continue;
      }
      try {
        await _options.dropField(name, field.name);
      } on Object catch (e, st) {
        AppLog.e('submission_repository', e, st, 'drop refused list');
      }
    }
  }

  Future<void> _upsertServer(
    Sql sql,
    Map<String, dynamic> s, {
    Object? recordStatus,
  }) async {
    final id = idText(s['id']);
    if (id.isEmpty) return;
    final existing = await sql.query(
      'SELECT can_edit FROM form_submissions WHERE org_id = ? AND user_id = ? AND submission_id = ?',
      [_org, _me, id],
    );
    final status =
        s['status'] ?? (recordStatus == 'pending' ? 'pending' : null);
    await sql.insert(
      'INSERT OR REPLACE INTO form_submissions(org_id, user_id, submission_id, tstruct, by_user, ts, values_json, labels_json, '
      "status, approval_json, rejection_json, edited_ts, can_edit, sync_state) VALUES(?,?,?,?,?,?,?,?,?,?,?,?,?,'synced')",
      [
        _org,
        _me,
        id,
        idText(s['tstruct']),
        idText(s['by']),
        intOf(s['ts']),
        jsonEncode(s['values'] ?? {}),
        s['labels'] == null ? null : jsonEncode(s['labels']),
        status == null ? null : idText(status),
        s['approval'] == null ? null : jsonEncode(s['approval']),
        s['rejection'] == null ? null : jsonEncode(s['rejection']),
        s['editedTs'] == null ? null : intOf(s['editedTs']),
        // Only a list with details says it; a save's answer keeps what was
        // said before.
        s['canEdit'] is bool
            ? (s['canEdit'] == true ? 1 : 0)
            : existing.firstOrNull?['can_edit'],
      ],
    );
  }

  // ---- sync -------------------------------------------------------------------

  Future<void> _onOnline() => syncFromServer();

  // ---- sample data (SEED_UI) -----------------------------------------------------

  /// With the sample data on, a save is answered after a moment, in memory.
  /// A text answer of "fail" is refused, to see that state.
  Future<SubmitOutcome> _seedSend(FormSave save) async {
    await Future<void>.delayed(seedDelay);
    final refused = save.values.entries
        .where((e) => e.value == 'fail')
        .map((e) => e.key)
        .toList();
    if (refused.isNotEmpty) {
      return SubmitOutcome(
        SubmitStatus.invalid,
        code: 'invalid_values',
        details: {
          'fields': {for (final k in refused) k: 'That is not allowed.'},
        },
      );
    }
    final now = DateTime.now().millisecondsSinceEpoch;
    if (!save.isCreate) {
      _seedEdit(save.submissionId ?? '', save.values);
      return const SubmitOutcome(SubmitStatus.saved);
    }
    final isRecord = SeedTickets.isActive && SeedTickets.handles(save.name);
    final id = isRecord
        ? '${SeedTickets.addFromForm(save.name, save.values)}'
        : '${1100 + submissions.length}';
    submissions.insert(
      0,
      FormSubmission(
        submissionId: id,
        tstruct: save.name,
        byUser: SeedMessages.me,
        ts: now,
        valuesJson: jsonEncode(save.values),
        syncState: 'synced',
        canEdit: true,
      ),
    );
    final chat = save.chat;
    if (chat != null) {
      SeedMessages.sendForm(
        chat,
        id,
        pendingFormJson(
          id,
          save.name,
          save.caption,
          save.values,
          definitions[save.name],
          SeedMessages.me,
        ),
        save.caption.isEmpty ? save.name : save.caption,
      );
    }
    final number = int.tryParse(id);
    if (isRecord && number != null && !_saved.isClosed) {
      _saved.add(SavedRecord(id: number, tstruct: save.name));
    }
    return SubmitOutcome(
      SubmitStatus.saved,
      data: {
        'submission': {'id': id},
        'recordStatus': 'saved',
      },
    );
  }

  Duration seedDelay = const Duration(milliseconds: 900);

  void _seedEdit(String id, Map<String, dynamic> values) {
    final i = submissions.indexWhere((s) => s.submissionId == id);
    if (i < 0) return;
    final old = submissions[i];
    submissions[i] = FormSubmission(
      submissionId: old.submissionId,
      tstruct: old.tstruct,
      byUser: old.byUser,
      ts: old.ts,
      valuesJson: jsonEncode(values),
      syncState: 'synced',
      editedTs: DateTime.now().millisecondsSinceEpoch,
      canEdit: true,
    );
    SeedMessages.updateForm(
      id,
      pendingFormJson(
        id,
        old.tstruct,
        definitions[old.tstruct]?.caption ?? '',
        values,
        definitions[old.tstruct],
        SeedMessages.me,
      ),
    );
  }

  /// `submissions.list` pages read per sync (100 rows each; the web reads 10
  /// too). Older records are not cached; reaching the limit is logged.
  static const ownPages = 10;

  /// The pause between two pages (30 commands per 10 s are allowed).
  Duration pageGap = const Duration(milliseconds: 350);

  Future<bool>? _syncing;

  /// True when the list was fetched; false when the server could not be
  /// reached or refused (the cached rows stay either way, and the failure is
  /// logged). One read at a time: a call during a read gets its result.
  Future<bool> syncFromServer() {
    if (SeedUi.isActive) return Future.value(true);
    return _syncing ??= _sync().whenComplete(() => _syncing = null);
  }

  Future<bool> _sync() async {
    final org = _org;
    final me = _me;
    if (org == null || me == null) return false;
    final result = await PagedRead.run(
      label: 'submissions.list org=$org',
      maxPages: ownPages,
      gap: pageGap,
      isStale: () => _org != org || _me != me,
      page: (offset) async {
        // With details: `canEdit`, labels and file names.
        final args = <String, dynamic>{'offset': offset, 'withDetails': true};
        final Map<String, dynamic> data;
        try {
          data = await _socket.sdCall(RecordCmd.list, args);
          RecordsLog.call(
            RecordCmd.list,
            args,
            org: org,
            user: me,
            reply: data,
          );
        } on SocketCallError catch (e) {
          RecordsLog.call(
            RecordCmd.list,
            args,
            org: org,
            user: me,
            error: e.code,
          );
          rethrow;
        }
        final list = ((data['submissions'] as List?) ?? []).cast<Map>();
        final scopes = <String, String>{
          for (final s in list) idText(s['tstruct']): idText(s['scope']),
        };
        final structures = data['structures'];
        await _db.transaction((sql) async {
          for (final s in list) {
            await _upsertServer(sql, s.cast<String, dynamic>());
          }
          if (structures is Map) {
            for (final e in structures.entries) {
              if (e.value is Map) {
                await _storeCaptions(
                  sql,
                  idText(e.key),
                  scopes[idText(e.key)] ?? '',
                  e.value as Map,
                );
              }
            }
          }
        });
        return (received: list.length, hasMore: data['hasMore'] == true);
      },
    );
    if (result.error != 'stale') await reload();
    return result.isOk;
  }

  /// The captions a list answer carries. A full definition that was fetched
  /// is never replaced by them.
  Future<void> _storeCaptions(
    Sql sql,
    String name,
    String scope,
    Map structure,
  ) async {
    final json = FormDefinition.captionsJson(structure);
    final args = [
      idText(structure['caption']),
      json,
      scope,
      DateTime.now().millisecondsSinceEpoch,
      _org,
      _me,
      name,
    ];
    final updated = await sql.update(
      'UPDATE form_definitions SET caption = ?, definition_json = ?, scope = ?, fetched_ts = ? '
      "WHERE org_id = ? AND user_id = ? AND name = ? AND definition_json LIKE '%\"${FormDefinition.captionsOnlyMarker}\":true%'",
      args,
    );
    if (updated == 0) {
      await sql.insert(
        'INSERT OR IGNORE INTO form_definitions(caption, definition_json, scope, fetched_ts, org_id, user_id, name) VALUES(?,?,?,?,?,?,?)',
        args,
      );
    }
  }

  bool hasFullDefinition(String name) => definitions[name]?.isFull ?? false;

  /// The full definition of a form, fetched when online and kept for offline.
  /// A form a person made (`user`) is read with `tstruct.user.get`, an
  /// admin's with `tstruct.get`; with no scope given both are tried, user
  /// first. Null when it can't be had.
  Future<FormDefinition?> definition(
    String name, {
    String scope = '',
    Duration? maxAge,
  }) async {
    if (SeedUi.isActive) return definitions[name];
    final kept = definitions[name];
    if (maxAge != null &&
        kept != null &&
        kept.isFull &&
        (scope.isEmpty || kept.scope == scope) &&
        DateTime.now().millisecondsSinceEpoch - kept.fetchedTs <
            maxAge.inMilliseconds) {
      return kept;
    }
    final org = _org;
    final user = _me;
    if (org == null || user == null || name.isEmpty) return null;
    final known = scope.isNotEmpty ? scope : definitions[name]?.scope ?? '';
    if (_socket.isOnline) {
      final scopes = known == 'user'
          ? const ['user']
          : known.isEmpty
          ? const ['user', 'admin']
          : const ['admin'];
      for (final s in scopes) {
        try {
          final data = await _socket.sdCall(
            s == 'user' ? WsActions.tstructUserGet : WsActions.tstructGet,
            {'name': name},
          );
          final tstruct = (data['tstruct'] as Map).cast<String, dynamic>();
          final parsed = await _keepDefinition(
            name,
            s,
            tstruct,
            idText(data['rev']),
          );
          return parsed;
        } on SocketCallError catch (e) {
          AppLog.w('submission_repository', 'socket ${e.code}');
          continue;
        } on TypeError catch (e, st) {
          AppLog.e('submission_repository', e, st, 'structure parse');
          continue;
        }
      }
    }
    return definitions[name];
  }

  /// Stores a form's full definition for this organisation and person.
  Future<FormDefinition> _keepDefinition(
    String name,
    String scope,
    Map<String, dynamic> tstruct,
    String rev,
  ) async {
    final org = _org!;
    final user = _me!;
    final now = DateTime.now().millisecondsSinceEpoch;
    final before = await _db.query(
      'SELECT rev FROM form_definitions WHERE org_id = ? AND user_id = ? AND name = ?',
      [org, user, name],
    );
    // Another version of the form: what was kept for the old one goes.
    if (before.isNotEmpty && idText(before.first['rev']) != rev) {
      await _options.dropForm(name);
    }
    await _db.insert(
      'INSERT OR REPLACE INTO form_definitions(org_id, user_id, name, scope, caption, definition_json, fetched_ts, rev) VALUES(?,?,?,?,?,?,?,?)',
      [
        org,
        user,
        name,
        scope,
        idText(tstruct['caption']),
        jsonEncode(tstruct),
        now,
        rev,
      ],
    );
    final parsed = FormDefinition.fromMap(
      name,
      scope,
      tstruct,
      rev: rev,
      fetchedTs: now,
    );
    definitions[name] = parsed;
    return parsed;
  }

  /// What `#tstruct-add <name>` does first, as the web does: `tstruct.user.open`
  /// with `mode: add` (the server takes the caption or the name and checks the
  /// person may fill it), once per opening. The definition it returns is kept,
  /// so the form screen does not ask again. Offline, a form already kept on
  /// the device (by name or caption) opens from the cache.
  Future<StructureOpen> openStructure(String typed) async {
    final text = typed.trim();
    if (text.isEmpty) return const StructureOpen.failed('', isUsage: true);
    if (SeedUi.isActive) {
      final lower = text.toLowerCase();
      final hit = definitions.values
          .where(
            (d) =>
                d.isFull &&
                (d.name.toLowerCase() == lower ||
                    d.caption.toLowerCase() == lower),
          )
          .firstOrNull;
      return hit == null
          ? const StructureOpen.failed(
              'No such structure, or it is not available to you.',
              code: 'not_found',
            )
          : StructureOpen(hit.name, hit.scope, hit.caption);
    }
    if (_org == null || _me == null) return const StructureOpen.failed('');
    if (!_socket.isOnline) {
      final lower = text.toLowerCase();
      final kept = definitions.values
          .where(
            (d) =>
                d.isFull &&
                (d.name.toLowerCase() == lower ||
                    d.caption.toLowerCase() == lower),
          )
          .firstOrNull;
      return kept == null
          ? const StructureOpen.failed('', isOffline: true)
          : StructureOpen(kept.name, kept.scope, kept.caption);
    }
    try {
      final data = await _socket.sdCall(RecordCmd.openStructure, {
        'name': text,
        'mode': 'add',
      });
      final tstruct = (data['tstruct'] as Map).cast<String, dynamic>();
      final name = idText(tstruct['name']);
      final scope = idText(data['scope']) == 'admin' ? 'admin' : 'user';
      if (name.isEmpty) return const StructureOpen.failed('');
      final def = await _keepDefinition(
        name,
        scope,
        tstruct,
        idText(data['rev']),
      );
      return StructureOpen(name, scope, def.caption);
    } on SocketCallError catch (e) {
      return StructureOpen.failed(
        e.message,
        isOffline: e.isConnectionGap,
        code: e.code,
      );
    } on TypeError catch (e, st) {
      AppLog.e('submission_repository', e, st, 'structure parse');
      return const StructureOpen.failed('');
    }
  }

  /// Debug: submits a real test form with a client id, then the same id again
  /// and reports whether the repeat came back as `duplicate: true` with the
  /// same submission and nothing new saved.
  Future<String> debugCidTest(String name, Map<String, dynamic> values) async {
    final cid = newCid();
    Future<Map<String, dynamic>> submit() => _socket.sdCall(RecordCmd.submit, {
      'name': name,
      'values': values,
      'cid': cid,
    });
    final first = await submit();
    final again = await submit();
    String id(Map<String, dynamic> d) => idText((d['submission'] as Map)['id']);
    return 'cid $cid: first submission ${id(first)} '
        'duplicate=${first['duplicate'] == true}; repeat submission ${id(again)} '
        'duplicate=${again['duplicate'] == true}, '
        '${id(first) == id(again) && again['duplicate'] == true ? 'nothing saved twice' : 'NOT a clean duplicate'}';
  }
}

/// What was typed into a form and kept because the person asked.
class KeptAnswers {
  const KeptAnswers(this.values, {this.cid});

  final Map<String, dynamic> values;
  final String? cid;
}

/// The answer of `SubmissionRepository.openStructure`: the form to open, or
/// why there is none.
class StructureOpen {
  const StructureOpen(this.name, this.scope, this.caption)
    : message = '',
      code = '',
      isOffline = false,
      isUsage = false;

  const StructureOpen.failed(
    this.message, {
    this.code = '',
    this.isOffline = false,
    this.isUsage = false,
  }) : name = '',
       scope = '',
       caption = '';

  final String name;
  final String scope;
  final String caption;
  final String message;
  final String code;
  final bool isOffline;
  final bool isUsage;

  bool get isOpen => name.isNotEmpty;
}
