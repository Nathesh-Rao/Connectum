import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import '../../core/debug/seed_tasks.dart';
import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/network/ws_actions.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/socket/socket.dart';
import '../session_store.dart';
import 'feed_repository.dart';

/// A `request_created` or `request_resolved` event.
class ApprovalChange {
  const ApprovalChange(this.request, {required this.isCreated});

  final Approval request;
  final bool isCreated;
}

/// The `req.*` calls and events, and the one list of requests the Inbox's
/// Approvals pane and its button read ([all], [count]). `req.respond` takes no
/// `cid`, so an answer is sent once and never replayed by the app: a failure
/// goes back to the person. Every `req.list` goes through the shared
/// [ReadGate]; a sequence number drops an answer that arrives after a newer
/// read, event or answer.
class ApprovalRepository extends GetxService with WidgetsBindingObserver {
  ApprovalRepository(this._socket, this._store, this._feed, {ReadGate? gate})
    : _gate = gate ?? ReadGate();

  final SocketService _socket;
  final SessionStore _store;
  final FeedRepository _feed;
  final ReadGate _gate;

  /// The server sends at most 200 a page, newest first.
  static const pageSize = 200;
  static const maxPages = 5;
  static const burst = Duration(milliseconds: 150);

  /// Every request read so far (any status), as the server listed them.
  final all = <Approval>[].obs;

  /// The requests the person's direct reports raised (`req.team`, read
  /// only), read only while [hasReports]. An error leaves it empty.
  final team = <Approval>[].obs;

  /// The person has direct reports (the Inbox's counts say so): `req.team`
  /// is read with every refresh. Set by the Inbox.
  final hasReports = false.obs;

  /// Requests waiting for the person: pending and `canRespond`. The ones the
  /// person sent are never counted.
  final count = 0.obs;

  /// A read has finished at least once for this session.
  final hasRead = false.obs;
  final isReading = false.obs;

  /// The last read failed; [all] is what was read before.
  final hasError = false.obs;

  /// The last read failed because the connection was down.
  final isOfflineError = false.obs;

  Stream<int> get counts => count.stream;

  /// The server sent `canReturnToPrevious` on some request the person may
  /// answer: it speaks the new Return (`to`, status `returned`). Without
  /// that, a return is sent the old way (see [returnPayload]).
  bool _knowsReturn = false;

  bool _isStarted = false;
  bool _isKept = false;
  int _seq = 0;
  int _teamSeq = 0;

  final _changes = StreamController<ApprovalChange>.broadcast();
  final _refreshes = StreamController<void>.broadcast();
  Timer? _burst;
  StreamSubscription<Map<String, dynamic>>? _events;
  StreamSubscription<void>? _online;

  Stream<ApprovalChange> get changes => _changes.stream;
  Stream<void> get refreshes => _refreshes.stream;

  String get me => (_store.userId ?? SeedTasks.me).toLowerCase();

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    _events = _socket.events.listen(
      (event) => fireAndLog('approval_repository', () async => onEvent(event)),
      onError: streamOnError('approval_repository'),
    );
    _online = _socket.onOnline.listen(
      (_) => scheduleRefresh(),
      onError: streamOnError('approval_repository'),
    );
    _bursts = _refreshes.stream.listen((_) {
      if (_isStarted) fireAndLog('approval_repository', () => refresh());
    }, onError: streamOnError('approval_repository'));
  }

  StreamSubscription<void>? _bursts;

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _burst?.cancel();
    _events?.cancel();
    _online?.cancel();
    _bursts?.cancel();
    _changes.close();
    _refreshes.close();
    super.onClose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) scheduleRefresh();
  }

  /// The Inbox was shown: from now on the list is kept up to date, and it is
  /// read once at once.
  ///
  /// [isKept]: a screen that lives as long as the person is signed in (the
  /// Chats list, for the previews) needs the list too, so a [reset] (another
  /// person or organisation) leaves it started and reads it again.
  Future<void> start({bool isKept = false}) {
    if (isKept) _isKept = true;
    if (_isStarted) return Future.value();
    _isStarted = true;
    return refresh();
  }

  /// The person changed: nothing of the last session stays.
  void reset() {
    _seq++;
    _teamSeq++;
    _isStarted = _isKept;
    _knowsReturn = false;
    all.clear();
    team.clear();
    hasReports.value = false;
    count.value = 0;
    hasRead.value = false;
    isReading.value = false;
    hasError.value = false;
    isOfflineError.value = false;
    if (_isKept) scheduleRefresh();
  }

  /// Reads every request again (any status), a page at a time through the
  /// gate, at most [maxPages]. A failed read keeps [all]. False when it did
  /// not end in a new list (failed, or a newer read, event or answer came
  /// first).
  Future<bool> refresh() async {
    final seq = ++_seq;
    isReading.value = true;
    try {
      final rows = <Approval>[];
      final seen = <int>{};
      var offset = 0;
      for (var page = 0; page < maxPages; page++) {
        final read = await list(status: 'all', offset: offset);
        if (seq != _seq) return false;
        for (final r in read.requests) {
          if (seen.add(r.id)) rows.add(r);
        }
        offset += read.requests.length;
        if (!read.hasMore || read.requests.isEmpty) break;
      }
      all.assignAll(rows);
      _noteContract(rows);
      _recount();
      hasRead.value = true;
      hasError.value = false;
      isOfflineError.value = false;
      await refreshTeam();
      return true;
    } on SocketCallError catch (e) {
      if (seq != _seq) return false;
      hasError.value = true;
      isOfflineError.value = e.isConnectionGap;
      return false;
    } finally {
      if (seq == _seq) isReading.value = false;
    }
  }

  /// Reads `req.team` (status all, 200 a page, at most [maxPages]) through
  /// the gate. A newer read drops this one when it lands. An error of any
  /// kind (an older server has no such call) is an empty team list, never a
  /// visible error. Not read at all without reports.
  Future<void> refreshTeam() async {
    final seq = ++_teamSeq;
    if (!hasReports.value) {
      team.clear();
      return;
    }
    final rows = <Approval>[];
    final seen = <int>{};
    try {
      var offset = 0;
      for (var page = 0; page < maxPages; page++) {
        final read = await listTeam(offset: offset);
        if (seq != _teamSeq) return;
        for (final r in read.requests) {
          if (seen.add(r.id)) rows.add(r.asTeam());
        }
        offset += read.requests.length;
        if (!read.hasMore || read.requests.isEmpty) break;
      }
    } on SocketCallError catch (e) {
      AppLog.w('approval_repository', 'req.team failed code=${e.code}');
      if (seq != _teamSeq) return;
      rows.clear();
    } catch (e, st) {
      AppLog.e('approval_repository', e, st, 'req.team unreadable');
      if (seq != _teamSeq) return;
      rows.clear();
    }
    team.assignAll(rows);
    _noteContract(rows);
  }

  void _noteContract(Iterable<Approval> rows) {
    if (rows.any((r) => r.isSubmission && r.canRespond && r.knowsReturnTo)) {
      _knowsReturn = true;
    }
  }

  /// The server speaks the new Return, seen on any request read so far or on
  /// [id] itself.
  bool speaksReturnTo([int? id]) {
    if (_knowsReturn) return true;
    if (id == null) return false;
    for (final r in [...all, ...team]) {
      if (r.id == id && r.knowsReturnTo) return true;
    }
    return false;
  }

  void _recount() {
    count.value = all.where((r) => r.isPending && r.canRespond).length;
  }

  /// A newer fact than any read in flight: that read is dropped.
  void _put(Approval request, {required bool isCreated}) {
    if (!hasRead.value) return;
    _seq++;
    isReading.value = false;
    final i = all.indexWhere((r) => r.id == request.id);
    if (i < 0) {
      if (isCreated) all.insert(0, request);
    } else if (!isCreated) {
      all[i] = _answered(all[i], request);
    }
    final t = team.indexWhere((r) => r.id == request.id);
    if (t >= 0 && !isCreated) team[t] = _answered(team[t], request);
    _recount();
  }

  static Approval _answered(Approval old, Approval request) => old.copyWith(
    status: request.status,
    canRespond: false,
    resolvedTs: request.resolvedTs,
    resolvedBy: request.resolvedBy,
    resolvedByName: request.resolvedByName.isEmpty
        ? null
        : request.resolvedByName,
    resolvedByDesignation: request.resolvedByDesignation,
    reason: request.reason.isEmpty ? null : request.reason,
    returned: request.returned,
    comment: request.comment.isEmpty ? null : request.comment,
    returnTo: request.returnTo.isEmpty ? null : request.returnTo,
    fellBack: request.fellBack,
  );

  void scheduleRefresh() {
    _burst?.cancel();
    _burst = Timer(burst, () {
      if (!_refreshes.isClosed) _refreshes.add(null);
    });
  }

  /// Public so the debug page and tests can feed it events. The event's data
  /// is the request itself.
  void onEvent(Map<String, dynamic> e) {
    if (e['type'] != 'sd_event') return;
    final event = e['event'];
    if (event != 'request_created' && event != 'request_resolved') return;
    final data = e['data'];
    final raw = data is Map && data['request'] is Map ? data['request'] : data;
    final request = Approval.tryParse(raw, viewer: me);
    if (request != null) {
      _put(request, isCreated: event == 'request_created');
      _changes.add(
        ApprovalChange(request, isCreated: event == 'request_created'),
      );
    }
    _feed.scheduleRefresh();
    scheduleRefresh();
  }

  // ---- calls -----------------------------------------------------------------

  /// [status]: pending | accepted | rejected | ignored | all.
  Future<ApprovalPage> list({
    String status = Approval.pending,
    int offset = 0,
  }) async {
    if (SeedTasks.isActive) {
      return SeedTasks.requestPage(status, offset, pageSize);
    }
    final data = await _gate.run(
      () => _socket.sdCall(WsActions.reqList, {
        'status': status,
        'limit': pageSize,
        if (offset > 0) 'offset': offset,
      }),
    );
    return ApprovalPage.parse(data);
  }

  /// One page of `req.team`: the requests the person's direct reports raised.
  Future<ApprovalPage> listTeam({int offset = 0}) async {
    final data = await _gate.run(
      () => _socket.sdCall(WsActions.reqTeam, {
        'status': 'all',
        'limit': pageSize,
        if (offset > 0) 'offset': offset,
      }),
    );
    return ApprovalPage.parse(data);
  }

  /// What `req.respond` carries (section 1.1 of the Return contract):
  /// `{id, action, reason?, comment?, to?}`. `to` goes only with a return.
  /// [isLegacy] is a server that does not know `return` with `to` yet: a return
  /// is then a `reject` with `allowResubmit: true` (which it reads as a return
  /// to the initiator). `allowResubmit` is never sent otherwise.
  static Map<String, dynamic> payload(
    int id,
    String action, {
    String? reason,
    String? comment,
    String? to,
    bool isLegacy = false,
  }) {
    final isReturn = action == 'return';
    final legacyReturn = isReturn && isLegacy;
    return {
      'id': id,
      'action': legacyReturn ? 'reject' : action,
      if (reason != null && reason.isNotEmpty) 'reason': reason,
      if (comment != null && comment.isNotEmpty) 'comment': comment,
      if (isReturn && !isLegacy) 'to': to ?? 'initiator',
      if (legacyReturn) 'allowResubmit': true,
    };
  }

  static const _connectionTypes = {'associate', 'membership', 'handover'};

  /// A connection request shows its answer at once. Returns how to put it
  /// back (null when nothing was changed): only while no newer fact about it
  /// arrived.
  void Function()? _showAnswered(int id, String action) {
    final i = all.indexWhere((r) => r.id == id);
    if (i < 0 || !_connectionTypes.contains(all[i].type)) return null;
    final before = all[i];
    if (!before.isPending) return null;
    final shown = before.copyWith(
      status: action == 'accept' ? Approval.accepted : Approval.rejected,
      canRespond: false,
      resolvedTs: DateTime.now().millisecondsSinceEpoch,
      resolvedBy: me,
    );
    _seq++;
    isReading.value = false;
    all[i] = shown;
    _recount();
    return () {
      final j = all.indexWhere((r) => r.id == id);
      if (j < 0 || !identical(all[j], shown)) return;
      all[j] = before;
      _recount();
    };
  }

  /// [action]: accept | reject | return. [to] (`initiator` | `previous`) is
  /// for a return only. A failure throws the [SocketCallError] (`forbidden`,
  /// `already_resolved`, `not_found`, `invalid`, `busy`...).
  Future<Approval> respond(
    int id,
    String action, {
    String? reason,
    String? comment,
    String? to,
  }) async {
    final Approval answered;
    if (SeedTasks.isActive) {
      SeedTasks.failIfAsked();
      final old = SeedTasks.requests.firstWhere((r) => r.id == id);
      answered = old.copyWith(
        status: action == 'accept' ? Approval.accepted : Approval.rejected,
        canRespond: false,
        resolvedTs: DateTime.now().millisecondsSinceEpoch,
        resolvedBy: SeedTasks.me,
        resolvedByName: 'Me',
        reason: reason,
      );
      SeedTasks.requests = [
        for (final r in SeedTasks.requests) r.id == id ? answered : r,
      ];
    } else {
      final body = payload(
        id,
        action,
        reason: reason,
        comment: comment,
        to: to,
        isLegacy: !speaksReturnTo(id),
      );
      final undo = _showAnswered(id, action);
      try {
        final data = await _socket.sdCall(WsActions.reqRespond, body);
        final request =
            Approval.tryParse(data['request'], viewer: me) ??
            (throw const SocketCallError(
              'error',
              'The server sent no request.',
            ));
        answered = data['fellBack'] == true && !request.fellBack
            ? request.copyWith(fellBack: true)
            : request;
      } catch (_) {
        undo?.call();
        rethrow;
      }
    }
    final done = action == 'return' && !answered.isReturned
        ? answered.copyWith(returned: true, returnTo: to ?? 'initiator')
        : answered;
    _put(done, isCreated: false);
    _feed.scheduleRefresh();
    return done;
  }
}
