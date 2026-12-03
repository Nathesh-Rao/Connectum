import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math';

import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/socket/socket.dart';
import '../session_store.dart';
import 'form_options_repository.dart';

/// Where one dropdown stands. Only [ready] with something in it can be opened.
enum OptionsPhase { waitingForParent, loading, ready, error }

/// One ask for a field's list: the form, the field and the values of the
/// fields it reads. The row a cell sits in is not part of it.
class OptionsRequest {
  const OptionsRequest({
    required this.form,
    required this.scope,
    required this.field,
    required this.values,
    this.rev = '',
    this.isQuery = false,
    this.valueColumn = '',
    this.labelColumn = '',
    this.limit = 500,
    this.search = '',
    this.offset = 0,
  });

  final String form;
  final String scope;
  final String field;
  final Map<String, dynamic> values;
  final String rev;

  /// Reads Connectum's own forms: searched, paged and let through wider.
  final bool isQuery;
  final String valueColumn;
  final String labelColumn;
  final int limit;
  final String search;
  final int offset;

  String get key => jsonEncode([
    form,
    scope,
    field,
    rev,
    FormOptionsRepository.cacheKey(values),
    limit,
    search,
    offset,
  ]);

  OptionsRequest page(String text, int from, int size) => OptionsRequest(
    form: form,
    scope: scope,
    field: field,
    values: values,
    rev: rev,
    isQuery: isQuery,
    valueColumn: valueColumn,
    labelColumn: labelColumn,
    limit: size,
    search: text,
    offset: from,
  );
}

/// Nobody wants the answer any more: nothing to show and nothing wrong.
class OptionsDropped implements Exception {
  const OptionsDropped();
}

/// The one way a dropdown gets its list from the server (`form.options`).
/// The same ask is made once however many cells want it, its answer is reused
/// until the person, the organisation or the form changes, only a few run at a
/// time, and a busy server is asked again before anything is called failed.
class OptionsLoader extends GetxService {
  OptionsLoader(
    this._repo,
    this._session, {
    ReadGate? gate,
    Future<void> Function(Duration)? delay,
    Random? random,
    DateTime Function()? now,
  }) : _gate = gate,
       _delay = delay ?? Future<void>.delayed,
       _random = random ?? Random(),
       _now = now ?? DateTime.now {
    _scope = _scopeNow();
    _worker = ever(_session.current, (_) => _onSession());
    _repo.onDropped(drop);
    _repo.onBackOnline(() => reconnects.value++);
  }

  /// Data sources and APIs: the server takes 4 slow requests per connection.
  static const slowAtOnce = 3;
  static const queryAtOnce = 8;

  static const backoff = [
    Duration(milliseconds: 400),
    Duration(seconds: 1),
    Duration(milliseconds: 2500),
  ];
  static const retryable = {'busy', 'rate_limited', 'timeout'};

  static const searchDelay = Duration(milliseconds: 300);
  static const pageSize = 100;

  /// How long an answer is reused, and how many are kept.
  static const keepFor = Duration(minutes: 10);
  static const keepMost = 200;

  final FormOptionsRepository _repo;
  final SessionStore _session;
  final ReadGate? _gate;
  final Future<void> Function(Duration) _delay;
  final Random _random;
  final DateTime Function() _now;

  /// Moves on every reconnect: a list that failed is asked again.
  final reconnects = 0.obs;

  final _kept = <String, _Kept>{};
  final _flying = <String, _Job>{};
  final _slow = _Lane(slowAtOnce);
  final _query = _Lane(queryAtOnce);
  (String, String)? _scope;
  Worker? _worker;

  /// Another person's lists; and lists dropped while they were on the way.
  int _person = 0;
  int _drops = 0;

  (String, String)? _scopeNow() {
    final info = _session.current.value;
    return info == null ? null : (info.orgId, info.userId);
  }

  void _onSession() {
    final next = _scopeNow();
    if (next == _scope) return;
    _scope = next;
    _person++;
    _kept.clear();
    _flying.clear();
  }

  /// Forgets what was kept: of one field, of one form, or of everything.
  void drop([String? form, String? field]) {
    _drops++;
    _kept.removeWhere(
      (_, k) =>
          (form == null || k.form == form) &&
          (field == null || k.field == field),
    );
  }

  /// The list already held for exactly this ask, or null.
  FieldRows? peek(OptionsRequest request) {
    final kept = _kept[request.key];
    if (kept == null) return null;
    if (_now().difference(kept.at) > keepFor) {
      _kept.remove(request.key);
      return null;
    }
    return kept.rows;
  }

  /// The list for [request]. Throws [SocketCallError] when it can't be had and
  /// [OptionsDropped] when [isWanted] says no before it was sent.
  Future<FieldRows> load(
    OptionsRequest request, {
    bool Function()? isWanted,
    bool isReusable = true,
  }) {
    if (isReusable) {
      final kept = peek(request);
      if (kept != null) return Future.value(kept);
    }
    final wanted = isWanted ?? () => true;
    final key = request.key;
    final flying = _flying[key];
    if (flying != null) {
      flying.waiters.add(wanted);
      return flying.done;
    }
    final job = _Job()..waiters.add(wanted);
    _flying[key] = job;
    return job.done = _run(request, job, isReusable).whenComplete(() {
      if (identical(_flying[key], job)) _flying.remove(key);
    });
  }

  Future<FieldRows> _run(
    OptionsRequest request,
    _Job job,
    bool isReusable,
  ) async {
    final person = _person;
    final lane = request.isQuery ? _query : _slow;
    for (var attempt = 0; ; attempt++) {
      await lane.acquire();
      try {
        if (person != _person || !job.isWanted) {
          _flying.removeWhere((_, j) => identical(j, job));
          throw const OptionsDropped();
        }
        await _takeSlot();
        final drops = _drops;
        final rows = await _repo.fieldRows(
          form: request.form,
          scope: request.scope,
          field: request.field,
          values: request.values,
          rev: request.rev,
          valueColumn: request.valueColumn,
          labelColumn: request.labelColumn,
          limit: request.limit,
          search: request.search,
          offset: request.offset,
        );
        if (person != _person) throw const OptionsDropped();
        if (isReusable && drops == _drops && !rows.isWaiting && !rows.isStale) {
          _keep(request, rows);
        }
        return rows;
      } on SocketCallError catch (e) {
        AppLog.w('options', 'form.options ${e.code} attempt ${attempt + 1}');
        if (!retryable.contains(e.code)) rethrow;
        if (attempt >= backoff.length) {
          if (e.code == 'timeout') {
            final old = await _repo.keptRows(
              form: request.form,
              field: request.field,
              values: request.values,
              rev: request.rev,
              valueColumn: request.valueColumn,
              labelColumn: request.labelColumn,
            );
            if (old != null && request.search.isEmpty) return old;
          }
          rethrow;
        }
        if (e.code == 'rate_limited') _gate?.blockFor(backoff[attempt]);
      } finally {
        lane.release();
      }
      await _delay(_jittered(backoff[attempt]));
    }
  }

  /// A place in the connection's shared read budget (no spacing: the lanes
  /// already bound how many run).
  Future<void> _takeSlot() async {
    final gate = _gate;
    if (gate == null) return;
    while (true) {
      final wait = gate.waitFor(isSpaced: false);
      if (wait == Duration.zero) break;
      await _delay(wait);
    }
    gate.markStart();
  }

  /// Between 80% and 120% of [base].
  Duration _jittered(Duration base) => Duration(
    milliseconds: (base.inMilliseconds * (0.8 + _random.nextDouble() * 0.4))
        .round(),
  );

  void _keep(OptionsRequest request, FieldRows rows) {
    // Another version of the form: what was kept for the old one goes.
    _kept.removeWhere((_, k) => k.form == request.form && k.rev != request.rev);
    _kept.remove(request.key);
    while (_kept.length >= keepMost) {
      _kept.remove(_kept.keys.first);
    }
    _kept[request.key] = _Kept(
      rows,
      _now(),
      request.form,
      request.field,
      request.rev,
    );
  }

  /// A refusal in words for the field.
  static String messageOf(SocketCallError e) => switch (e.code) {
    'not_connected' ||
    'disconnected' => 'Needs a connection to load the choices',
    'busy' || 'rate_limited' => 'The server is busy. Try again.',
    'timeout' => 'The choices took too long to load.',
    'forbidden' ||
    'not_found' ||
    'invalid' when e.message.isNotEmpty => e.message,
    _ => "Couldn't load the choices.",
  };

  @override
  void onClose() {
    _worker?.dispose();
    super.onClose();
  }
}

class _Kept {
  _Kept(this.rows, this.at, this.form, this.field, this.rev);

  final FieldRows rows;
  final DateTime at;
  final String form;
  final String field;
  final String rev;
}

class _Job {
  final waiters = <bool Function()>[];
  late final Future<FieldRows> done;

  bool get isWanted => waiters.any((w) => w());
}

/// At most [limit] at a time, the rest in the order they came.
class _Lane {
  _Lane(this.limit);

  final int limit;
  int _busy = 0;
  final _queue = Queue<Completer<void>>();

  Future<void> acquire() {
    if (_busy < limit) {
      _busy++;
      return Future.value();
    }
    final next = Completer<void>();
    _queue.add(next);
    return next.future;
  }

  void release() {
    if (_queue.isEmpty) {
      _busy--;
    } else {
      _queue.removeFirst().complete();
    }
  }
}
