import 'dart:async';
import 'dart:convert';

import 'package:get/get.dart';

import '../../core/debug/seed_sample_forms.dart';
import '../../core/debug/seed_ui.dart';
import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/network/ws_actions.dart';
import 'package:connectum/data/db/db.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/socket/socket.dart';
import '../session_store.dart';

/// One list `form.options` gave, as kept for a form, a field and the values of
/// the fields it depends on.
class KeptChoices {
  const KeptChoices({
    required this.reply,
    required this.etag,
    required this.cacheSec,
    required this.fetchedTs,
    required this.rev,
  });

  final Map<String, dynamic> reply;
  final String etag;
  final int cacheSec;
  final int fetchedTs;
  final String rev;

  FieldRows rows({String valueColumn = '', String labelColumn = ''}) =>
      FieldRows.fromReply(
        reply,
        valueColumn: valueColumn,
        labelColumn: labelColumn,
      );
}

/// What the forms button offers: `options.list` and `options.categories`,
/// cached per organisation and user for offline, plus the last forms used and
/// the choices of list fields that take them from the organisation.
class FormOptionsRepository extends GetxService {
  FormOptionsRepository(this._db, this._session, this._socket);

  static const recentCount = 3;

  /// How long a kept list is still shown when the server can't be asked.
  static const staleLimit = Duration(days: 2);

  final AppDatabase _db;
  final SessionStore _session;
  final SocketService _socket;

  final options = <FormOption>[].obs;
  final categories = <String, FormCategory>{}.obs;
  final recents = <FormRecent>[].obs;
  final isLoaded = false.obs;
  final hasError = false.obs;

  final _choices = <String, List<FormChoice>>{};
  final _dropListeners = <void Function(String? form, String? field)>[];
  final _onlineListeners = <void Function()>[];
  bool _isFetching = false;
  (String, String)? _lastScope;

  String? get _org => _session.orgId;
  String? get _me => _session.userId;

  /// Told when kept lists are thrown away: of one field, one form or all.
  void onDropped(void Function(String? form, String? field) listener) =>
      _dropListeners.add(listener);

  /// Told each time the server is reachable again.
  void onBackOnline(void Function() listener) => _onlineListeners.add(listener);

  void _tellDropped([String? form, String? field]) {
    for (final listener in _dropListeners) {
      listener(form, field);
    }
  }

  @override
  void onInit() {
    super.onInit();
    ever(_session.current, (info) {
      _choices.clear();
      options.clear();
      categories.clear();
      recents.clear();
      isLoaded.value = false;
      hasError.value = false;
      final scope = info == null ? null : (info.orgId, info.userId);
      final last = _lastScope;
      // A different organisation or person: what was kept for the last one goes.
      if (scope != null && last != null && scope != last) {
        fireAndLog(
          'form_options_repository',
          () => clearScope(last.$1, last.$2),
        );
      }
      if (scope != null) _lastScope = scope;
      fireAndLog('form_options_repository', () => load());
    });
    _lastScope = _session.current.value == null
        ? null
        : (_session.current.value!.orgId, _session.current.value!.userId);
    _socket.events.listen((e) {
      if (e['type'] == 'sd_event' && e['event'] == 'options_changed') {
        fireAndLog('form_options_repository', () => clearOrg());
      }
    }, onError: streamOnError('form_options_repository'));
    _socket.listenOnline('form options', () {
      for (final listener in _onlineListeners) {
        listener();
      }
      return refresh();
    });
    fireAndLog('form_options_repository', () => load());
  }

  /// Runs a link option: `option.run` says which link it is, `link.open`
  /// gives its address (the server puts the person's details and a one-time
  /// ticket in it). A link that asks for details first isn't opened here.
  Future<LinkTarget> resolveLink(String optionId) async {
    try {
      final run = await _socket.sdCall(WsActions.optionRun, {
        'id': optionId,
      }, timeout: const Duration(seconds: 40));
      final link = run['link'];
      if (link is! Map) {
        throw const LinkOpenError(
          'That option has nothing to open here.',
          isRetryable: false,
        );
      }
      final id = idText(link['id']);
      if (id.isEmpty) {
        throw const LinkOpenError(
          'That option has nothing to open here.',
          isRetryable: false,
        );
      }
      if (idText(link['structure']).isNotEmpty) {
        throw const LinkOpenError(
          'This link asks for a few details first, which the app can\'t do yet.',
          isRetryable: false,
        );
      }
      final opened = await _socket.sdCall(WsActions.linkOpen, {
        'id': id,
      }, timeout: const Duration(seconds: 20));
      final url = idText(opened['url']);
      if (url.isEmpty) {
        throw const LinkOpenError('That link has no address.');
      }
      final name = idText(opened['name']);
      return LinkTarget(
        url: url,
        name: name.isEmpty ? idText(link['name']) : name,
      );
    } on SocketCallError catch (e) {
      throw LinkOpenError(switch (e.code) {
        'no_access' => "You don't have access to that link.",
        'not_found' => 'That link no longer exists.',
        'not_configured' => 'That option has nothing to open yet.',
        'rate_limited' => 'Too many tries. Wait a minute and try again.',
        _ when e.isConnectionGap => "Couldn't reach the server. Try again.",
        _ => e.message.isEmpty ? "That link couldn't be opened." : e.message,
      }, isRetryable: e.code != 'no_access' && e.code != 'not_found');
    }
  }

  /// Reads the cache, then refreshes it when online.
  Future<void> load() async {
    if (SeedUi.isActive) {
      options.assignAll(SeedUi.formOptions());
      categories.assignAll(SeedUi.formCategories());
      recents.assignAll(SeedUi.recents);
      isLoaded.value = true;
      return;
    }
    final org = _org;
    final user = _me;
    if (org == null || user == null) {
      options.clear();
      recents.clear();
      isLoaded.value = false;
      return;
    }
    final rows = await _db.query(
      'SELECT options_json, categories_json FROM form_options WHERE org_id = ? AND user_id = ?',
      [org, user],
    );
    if (rows.isNotEmpty) _apply(rows.first);
    await _loadRecents();
    isLoaded.value = rows.isNotEmpty;
    if (_socket.isOnline) await refresh();
  }

  void _apply(Map<String, Object?> row) {
    try {
      final list = jsonDecode(idText(row['options_json'])) as List;
      options.assignAll([for (final o in list) FormOption.fromMap(o as Map)]);
      final cats = jsonDecode(idText(row['categories_json'])) as List;
      categories.assignAll({
        for (final c in cats) idText((c as Map)['id']): FormCategory.fromMap(c),
      });
    } on Object {
      options.clear();
    }
  }

  /// Fetches both lists and keeps them. A failure leaves the cache as it was
  /// and sets [hasError] only when there is nothing cached to show.
  Future<void> refresh() async {
    if (SeedUi.isActive || _isFetching || !_socket.isOnline) return;
    final org = _org;
    final user = _me;
    if (org == null || user == null) return;
    _isFetching = true;
    try {
      final listed = await _socket.sdCall(WsActions.optionsList, {});
      final cats = await _socket.sdCall(WsActions.optionsCategories, {
        'includeEmpty': true,
      });
      final list = [
        for (final o in (listed['options'] as List? ?? const []))
          if (o is Map) FormOption.fromMap(o),
      ]..sort((a, b) => a.order.compareTo(b.order));
      final categoryList = (cats['categories'] as List? ?? const [])
          .whereType<Map>()
          .toList();
      await _db.insert(
        'INSERT OR REPLACE INTO form_options(org_id, user_id, options_json, categories_json, fetched_ts) VALUES(?,?,?,?,?)',
        [
          org,
          user,
          jsonEncode([for (final o in list) o.toMap()]),
          jsonEncode([
            for (final c in categoryList) FormCategory.fromMap(c).toMap(),
          ]),
          DateTime.now().millisecondsSinceEpoch,
        ],
      );
      options.assignAll(list);
      categories.assignAll({
        for (final c in categoryList) idText(c['id']): FormCategory.fromMap(c),
      });
      hasError.value = false;
      isLoaded.value = true;
    } on SocketCallError catch (e) {
      AppLog.w('form_options_repository', 'socket ${e.code}');
      hasError.value = options.isEmpty;
    } finally {
      _isFetching = false;
    }
  }

  Future<void> _loadRecents() async {
    final rows = await _db.query(
      'SELECT name, scope, caption FROM form_recents WHERE org_id = ? AND user_id = ? '
      'ORDER BY used_ts DESC LIMIT $recentCount',
      [_org, _me],
    );
    recents.assignAll([
      for (final r in rows)
        FormRecent(
          name: idText(r['name']),
          scope: idText(r['scope']),
          caption: idText(r['caption']),
        ),
    ]);
  }

  /// A form was opened: it moves to the front of Recent.
  Future<void> markUsed(String name, String scope, String caption) async {
    if (SeedUi.isActive) {
      SeedUi.recents
        ..removeWhere((r) => r.name == name)
        ..insert(0, FormRecent(name: name, scope: scope, caption: caption));
      if (SeedUi.recents.length > recentCount) {
        SeedUi.recents.removeRange(recentCount, SeedUi.recents.length);
      }
      recents.assignAll(SeedUi.recents);
      return;
    }
    if (_org == null || _me == null) return;
    await _db.insert(
      'INSERT OR REPLACE INTO form_recents(org_id, user_id, name, scope, caption, used_ts) VALUES(?,?,?,?,?,?)',
      [_org, _me, name, scope, caption, DateTime.now().millisecondsSinceEpoch],
    );
    await _db.update(
      'DELETE FROM form_recents WHERE org_id = ? AND user_id = ? AND name NOT IN ('
      'SELECT name FROM form_recents WHERE org_id = ? AND user_id = ? ORDER BY used_ts DESC LIMIT $recentCount)',
      [_org, _me, _org, _me],
    );
    await _loadRecents();
  }

  // ---- choices of list fields -----------------------------------------------

  /// The choices a list field takes from the organisation (`branches`,
  /// `users`, `isource:<name>`...), or null when they can't be had now (no
  /// connection and none fetched yet).
  Future<List<FormChoice>?> choicesFor(String source) async {
    if (SeedUi.isActive) return SeedUi.choices(source);
    final cached = _choices[source];
    if (cached != null) return cached;
    if (!_socket.isOnline) return null;
    try {
      final list = await _fetchChoices(source);
      if (list != null) _choices[source] = list;
      return list;
    } on SocketCallError catch (e) {
      AppLog.w('form_options_repository', 'socket ${e.code}');
      return null;
    } catch (e, st) {
      AppLog.e('form_options_repository', e, st);
      return null;
    }
  }

  Future<List<FormChoice>?> _fetchChoices(String source) async {
    if (source.startsWith('isource:')) {
      final data = await _socket.sdCall(WsActions.isourceValues, {
        'key': source.substring('isource:'.length),
      });
      return _toChoices(data['values'] ?? data['items'] ?? data['list']);
    }
    if (source == 'users' || source == 'people') {
      final data = await _socket.sdCall(WsActions.usersSearch, {'q': ''});
      final users = data['users'] ?? data['hits'] ?? data['list'];
      if (users is! List) return null;
      return [
        for (final u in users)
          if (u is Map && idText(u['username']).isNotEmpty)
            FormChoice(
              idText(u['username']),
              idText(u['name']).isEmpty
                  ? idText(u['username'])
                  : idText(u['name']),
            ),
      ];
    }
    final data = await _socket.sdCall(WsActions.cfgLookups, {});
    final raw = data[source];
    if (raw == null) return null;
    return _toChoices(raw);
  }

  static List<FormChoice>? _toChoices(Object? raw) {
    if (raw is! List) return null;
    final out = <FormChoice>[];
    for (final v in raw) {
      if (v is Map) {
        final value = idText(v['value'] ?? v['name'] ?? v['id']);
        if (value.isEmpty) continue;
        final label = idText(v['label'] ?? v['caption'] ?? v['name']);
        out.add(FormChoice(value, label.isEmpty ? value : label));
      } else if (idText(v).isNotEmpty) {
        out.add(FormChoice(idText(v), idText(v)));
      }
    }
    return out;
  }

  // ---- choices of selection, fill and fetch fields ---------------------------

  /// The key of a kept list: the values of the fields it depends on, in a
  /// fixed order (a cascading list is another list for each parent value).
  static String cacheKey(Map<String, dynamic> values) {
    final names = values.keys.toList()..sort();
    return jsonEncode({for (final n in names) n: values[n]});
  }

  /// A kept list is reused for the server's `cacheSec`. 0 means live: it is
  /// never reused, the server is asked every time.
  static bool isFresh(int fetchedTs, int cacheSec, int nowTs) {
    if (cacheSec <= 0) return false;
    return nowTs - fetchedTs < Duration(seconds: cacheSec).inMilliseconds;
  }

  /// With no connection, a kept list is still shown for [staleLimit].
  static bool isUsableOffline(int fetchedTs, int nowTs) =>
      nowTs - fetchedTs <= staleLimit.inMilliseconds;

  /// What a field that reads a source offers now (`form.options`), given the
  /// values of the fields its parameters come from. A kept list is used while
  /// it is fresh, checked again with its etag when it is not, and shown
  /// marked as old with no connection. Throws [SocketCallError] when it can't
  /// be had: a failure is never an empty list. A searched or later page is
  /// always asked and never kept.
  Future<FieldRows> fieldRows({
    required String form,
    required String scope,
    required String field,
    required Map<String, dynamic> values,
    int limit = 500,
    int offset = 0,
    String search = '',
    String rev = '',
    String valueColumn = '',
    String labelColumn = '',
  }) async {
    if (SeedUi.isActive) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      return SeedSampleForms.fieldRows(form, field, values) ??
          (throw const SocketCallError('not_connected'));
    }
    final org = _org;
    final user = _me;
    final key = cacheKey(values);
    final isWhole = search.isEmpty && offset == 0;
    final kept = !isWhole || org == null || user == null
        ? null
        : await _readKept(org, user, form, field, key, rev);
    final now = DateTime.now().millisecondsSinceEpoch;
    FieldRows rowsOf(KeptChoices k) =>
        k.rows(valueColumn: valueColumn, labelColumn: labelColumn);
    FieldRows? offline() => kept != null && isUsableOffline(kept.fetchedTs, now)
        ? rowsOf(kept).asStale()
        : null;
    if (!_socket.isOnline) {
      return offline() ?? (throw const SocketCallError('not_connected'));
    }
    if (kept != null && isFresh(kept.fetchedTs, kept.cacheSec, now)) {
      return rowsOf(kept);
    }
    final Map<String, dynamic> data;
    try {
      data = await _socket.sdCall(WsActions.formOptions, {
        'tstruct': form,
        'scope': scope == 'user' ? 'user' : 'admin',
        'field': field,
        'values': values,
        'limit': limit,
        if (offset > 0) 'offset': offset,
        if (search.isNotEmpty) 'search': search,
        if (kept != null && kept.etag.isNotEmpty) 'ifNoneMatch': kept.etag,
      }, timeout: const Duration(seconds: 30));
    } on SocketCallError catch (e) {
      if (e.code == 'not_connected' || e.code == 'disconnected') {
        final old = offline();
        if (old != null) return old;
      }
      rethrow;
    }
    if (data['notModified'] == true) {
      if (kept == null || org == null || user == null) {
        throw const SocketCallError('bad_reply');
      }
      await _quietly(
        () => _db.update(
          'UPDATE form_choice_cache SET fetched_ts = ?, cache_sec = ? '
          'WHERE org_id = ? AND user_id = ? AND form = ? AND field = ? AND cache_key = ?',
          [
            DateTime.now().millisecondsSinceEpoch,
            data['cacheSec'] == null ? kept.cacheSec : intOf(data['cacheSec']),
            org,
            user,
            form,
            field,
            key,
          ],
        ),
      );
      return rowsOf(kept);
    }
    if (data['waiting'] != true &&
        data['options'] is! List &&
        data['rows'] is! List) {
      throw const SocketCallError('bad_reply');
    }
    final rows = FieldRows.fromReply(
      data,
      valueColumn: valueColumn,
      labelColumn: labelColumn,
    );
    if (isWhole && !rows.isWaiting && org != null && user != null) {
      await _quietly(
        () => keepChoices(
          org,
          user,
          form,
          field,
          key,
          {
            'options': data['options'],
            'rows': data['rows'],
            'columns': data['columns'],
            'truncated': data['truncated'],
          },
          etag: idText(data['etag']),
          cacheSec: intOf(data['cacheSec']),
          rev: rev,
        ),
      );
    }
    return rows;
  }

  Future<KeptChoices?> _readKept(
    String org,
    String user,
    String form,
    String field,
    String key,
    String rev,
  ) => _quietly(() => keptFor(org, user, form, field, key, rev));

  /// A kept list is only a copy: a storage failure never fails the ask. Only
  /// the error's type is logged, its words can carry the values.
  Future<T?> _quietly<T>(Future<T?> Function() run) async {
    try {
      return await run();
    } on Object catch (e, st) {
      AppLog.e('form_options_repository', e.runtimeType, st, 'kept list');
      return null;
    }
  }

  /// The list kept on the device for these values, marked as old; null when
  /// there is none young enough.
  Future<FieldRows?> keptRows({
    required String form,
    required String field,
    required Map<String, dynamic> values,
    String rev = '',
    String valueColumn = '',
    String labelColumn = '',
  }) async {
    final org = _org;
    final user = _me;
    if (org == null || user == null) return null;
    final kept = await _readKept(org, user, form, field, cacheKey(values), rev);
    final now = DateTime.now().millisecondsSinceEpoch;
    return kept != null && isUsableOffline(kept.fetchedTs, now)
        ? kept
              .rows(valueColumn: valueColumn, labelColumn: labelColumn)
              .asStale()
        : null;
  }

  Future<void> keepChoices(
    String org,
    String user,
    String form,
    String field,
    String key,
    Map<String, dynamic> reply, {
    String etag = '',
    int cacheSec = 0,
    String rev = '',
    int? fetchedTs,
  }) => _db.insert(
    'INSERT OR REPLACE INTO form_choice_cache(org_id, user_id, form, field, cache_key, reply_json, etag, cache_sec, fetched_ts, rev) '
    'VALUES(?,?,?,?,?,?,?,?,?,?)',
    [
      org,
      user,
      form,
      field,
      key,
      jsonEncode(reply),
      etag,
      cacheSec,
      fetchedTs ?? DateTime.now().millisecondsSinceEpoch,
      rev,
    ],
  );

  Future<KeptChoices?> keptFor(
    String org,
    String user,
    String form,
    String field,
    String key,
    String rev,
  ) async {
    final rows = await _db.query(
      'SELECT reply_json, etag, cache_sec, fetched_ts, rev FROM form_choice_cache '
      'WHERE org_id = ? AND user_id = ? AND form = ? AND field = ? AND cache_key = ?',
      [org, user, form, field, key],
    );
    if (rows.isEmpty) return null;
    final r = rows.first;
    // Kept for another version of the form: gone.
    if (idText(r['rev']) != rev) {
      await _db.update(
        'DELETE FROM form_choice_cache WHERE org_id = ? AND user_id = ? AND form = ? AND field = ? AND cache_key = ?',
        [org, user, form, field, key],
      );
      return null;
    }
    try {
      final reply = (jsonDecode(idText(r['reply_json'])) as Map)
          .cast<String, dynamic>();
      return KeptChoices(
        reply: reply,
        etag: idText(r['etag']),
        cacheSec: intOf(r['cache_sec']),
        fetchedTs: intOf(r['fetched_ts']),
        rev: rev,
      );
    } on Object {
      return null;
    }
  }

  /// The server refused a choice of this field: every list kept for it goes.
  Future<void> dropField(
    String form,
    String field, {
    String? org,
    String? user,
  }) async {
    final o = org ?? _org;
    final u = user ?? _me;
    if (o == null || u == null) return;
    _tellDropped(form, field);
    await _db.update(
      'DELETE FROM form_choice_cache WHERE org_id = ? AND user_id = ? AND form = ? AND field = ?',
      [o, u, form, field],
    );
  }

  /// Everything kept for one form (its rev changed).
  Future<void> dropForm(String form, {String? org, String? user}) async {
    final o = org ?? _org;
    final u = user ?? _me;
    if (o == null || u == null) return;
    _tellDropped(form);
    await _db.update(
      'DELETE FROM form_choice_cache WHERE org_id = ? AND user_id = ? AND form = ?',
      [o, u, form],
    );
  }

  /// A record was saved or submitted from this device: lists read from
  /// another form's records may have changed, so every kept list of this
  /// person goes.
  Future<void> dropAfterSave() async {
    final o = _org;
    final u = _me;
    if (o == null || u == null) return;
    _tellDropped();
    await clearScope(o, u);
  }

  /// `options_changed`: every kept list of the organisation.
  Future<void> clearOrg({String? org}) async {
    final o = org ?? _org;
    _choices.clear();
    _tellDropped();
    if (o == null) return;
    await _db.update('DELETE FROM form_choice_cache WHERE org_id = ?', [o]);
  }

  Future<void> clearScope(String org, String user) => _db.update(
    'DELETE FROM form_choice_cache WHERE org_id = ? AND user_id = ?',
    [org, user],
  );

  /// What the fields that start from a chosen record are now
  /// (`form.inherit`): `{values, locked}`, or null when it can't be had now.
  Future<Map<String, dynamic>?> inherit(
    String form,
    String scope,
    Map<String, dynamic> values,
  ) async {
    if (SeedUi.isActive || !_socket.isOnline) return null;
    try {
      return await _socket.sdCall(WsActions.formInherit, {
        'tstruct': form,
        'scope': scope == 'user' ? 'user' : 'admin',
        'values': values,
      }, timeout: const Duration(seconds: 30));
    } on SocketCallError catch (e) {
      AppLog.w('form_options_repository', 'socket ${e.code}');
      return null;
    } catch (e, st) {
      AppLog.e('form_options_repository', e, st);
      return null;
    }
  }

  /// The days and times a person can be booked (`avail.slots`), or null when
  /// they can't be had now.
  Future<List<SlotDay>?> slots(String user) async {
    if (SeedUi.isActive) {
      await Future<void>.delayed(const Duration(milliseconds: 400));
      return SeedSampleForms.slotDays();
    }
    if (!_socket.isOnline) return null;
    try {
      final data = await _socket.sdCall(WsActions.availSlots, {
        'user': user,
        'days': 14,
      }, timeout: const Duration(seconds: 30));
      final days = data['days'];
      if (days is! List) return const [];
      return [
        for (final d in days)
          if (d is Map && idText(d['date']).isNotEmpty)
            SlotDay(idText(d['date']), [
              for (final t in (d['slots'] as List? ?? const []))
                if (t is Map && idText(t['time']).isNotEmpty)
                  SlotTime(idText(t['time']), t['free'] == true),
            ]),
      ];
    } on SocketCallError catch (e) {
      AppLog.w('form_options_repository', 'socket ${e.code}');
      return null;
    } catch (e, st) {
      AppLog.e('form_options_repository', e, st);
      return null;
    }
  }
}
