import 'dart:async';
import 'dart:convert';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/utils/utils.dart';

import '../../data/session_store.dart';
import 'deep_link_service.dart';

/// The one startup decision for the invite the iOS App Clip saved before the
/// full app was installed. Order of precedence:
///
/// 1. a link the person opened this start (explicit) wins;
/// 2. a pending invite that is still unexpired and already being handled wins;
/// 3. only then a valid Clip invite is imported.
///
/// The decision is rechecked after every await, so a late native answer never
/// overwrites a newer explicit link. The import is: persist the invite
/// (awaited) -> persist a receipt with the handoff id -> acknowledge native.
/// A crash between any two steps is recovered by the receipt on the next
/// launch: the same id is acknowledged, never shown twice. The import grants
/// nothing: the accepted target only enters the existing pending-invite
/// continuation.
class AppClipInviteImporter {
  AppClipInviteImporter(
    this._source,
    this._store,
    this._links, {
    DateTime Function()? now,
    this.nativeTimeout = const Duration(seconds: 3),
    this.storageTimeout = const Duration(seconds: 3),
  }) : _now = now ?? DateTime.now;

  static const _tag = 'app_clip';
  static const receiptKey = 'connect.import';
  static const supportedVersion = 1;
  static const maxIdLength = 128;

  /// A capture time this far ahead of the clock is not believed.
  static const futureSkew = Duration(minutes: 5);

  final AppClipInviteSource _source;
  final SessionStore _store;
  final DeepLinkService _links;
  final DateTime Function() _now;
  final Duration nativeTimeout;
  final Duration storageTimeout;

  Future<void>? _run;

  /// Runs once per process; never throws and never waits longer than the
  /// native and storage timeouts add up to.
  Future<void> run() => _run ??= _guarded();

  Future<void> _guarded() async {
    try {
      await _import();
    } catch (e, st) {
      AppLog.e(_tag, e, st);
    }
  }

  Future<void> _import() async {
    final stamp = _links.explicitStamp;
    final receipt = await _readReceipt();
    final read = await _read();
    switch (read.kind) {
      case AppClipReadKind.failure:
        AppLog.w(_tag, 'read failed: ${read.failure}');
        return;
      case AppClipReadKind.none:
        await _tidy(receipt);
        return;
      case AppClipReadKind.record:
        break;
    }
    final record = read.record!;
    final id = record.id;
    if (id == null || id.isEmpty || id.length > maxIdLength) {
      AppLog.w(_tag, 'record without a usable id');
      return;
    }
    if (receipt != null && receipt.id == id) {
      AppLog.i(_tag, 'already imported, acknowledging');
      await _acknowledge(id, receipt);
      return;
    }
    final invite = _validate(record);
    if (invite == null) {
      await _ackSource(id);
      return;
    }
    if (stamp != _links.explicitStamp) {
      AppLog.i(_tag, 'explicit link arrived, discarding the older record');
      await _ackSource(id);
      return;
    }
    if (_links.isPendingLive) {
      if (_isSameImport(invite)) {
        AppLog.i(_tag, 'persisted before a restart, finishing');
        final saved = await _writeReceipt(_Receipt(id, invite.at, false));
        if (saved) await _acknowledge(id, _Receipt(id, invite.at, false));
      } else {
        AppLog.i(_tag, 'a pending invite wins over the record');
      }
      return;
    }
    final isKept = await _keep(invite, stamp);
    if (!isKept) {
      if (stamp != _links.explicitStamp) await _ackSource(id);
      return;
    }
    fireAndLog(_tag, () => _links.resume());
    final receiptNow = _Receipt(id, invite.at, false);
    if (!await _writeReceipt(receiptNow)) return;
    AppLog.i(_tag, 'imported');
    await _acknowledge(id, receiptNow);
  }

  Future<AppClipRead> _read() async {
    try {
      return await _source.read().timeout(nativeTimeout);
    } on TimeoutException {
      return const AppClipRead.failure('timeout');
    } catch (e, st) {
      AppLog.e(_tag, e, st);
      return const AppClipRead.failure('error');
    }
  }

  /// A record that can never be used is acknowledged by its id and dropped.
  /// A bad record is not an error: the reason is logged, never the URL.
  _Invite? _validate(AppClipRecord record) {
    final ms = record.receivedAtMs;
    final url = record.url;
    if (record.version != supportedVersion) {
      AppLog.w(_tag, 'rejected: version');
      return null;
    }
    if (url == null || ms == null || ms <= 0) {
      AppLog.w(_tag, 'rejected: fields');
      return null;
    }
    final at = DateTime.fromMillisecondsSinceEpoch(ms);
    final now = _now();
    if (at.isAfter(now.add(futureSkew))) {
      AppLog.w(_tag, 'rejected: time ahead');
      return null;
    }
    if (DeepLinkService.isExpired(at, now)) {
      AppLog.w(_tag, 'rejected: expired');
      return null;
    }
    final uri = Uri.tryParse(url.trim());
    if (uri == null || uri.scheme.toLowerCase() != 'https') {
      AppLog.w(_tag, 'rejected: scheme');
      return null;
    }
    final parsed = ConnectLinkParser.parse(url);
    final target = parsed.value;
    if (target == null) {
      AppLog.w(_tag, 'rejected: ${parsed.rejection?.name}');
      return null;
    }
    return _Invite(target, at);
  }

  bool _isSameImport(_Invite invite) {
    final current = _links.pending.value;
    return current != null &&
        current.linkText == invite.target.linkText &&
        _links.pendingSavedAt == invite.at;
  }

  Future<bool> _keep(_Invite invite, int stamp) async {
    try {
      return await _links
          .keepImported(invite.target, invite.at, stamp: stamp)
          .timeout(storageTimeout);
    } on TimeoutException {
      AppLog.w(_tag, 'persist timed out, the record stays for a retry');
      return false;
    } catch (e, st) {
      AppLog.e(_tag, e, st);
      return false;
    }
  }

  /// Tells native the id is done. A refusal or a timeout is only logged: the
  /// persisted invite stays usable and the receipt makes the next launch ask
  /// again.
  Future<void> _acknowledge(String id, _Receipt receipt) async {
    if (!await _ackSource(id)) return;
    await _writeReceipt(_Receipt(id, receipt.at, true));
  }

  Future<bool> _ackSource(String id) async {
    try {
      final isOk = await _source.ack(id).timeout(nativeTimeout);
      if (!isOk) AppLog.w(_tag, 'acknowledge refused');
      return isOk;
    } on TimeoutException {
      AppLog.w(_tag, 'acknowledge timed out');
      return false;
    } catch (e, st) {
      AppLog.e(_tag, e, st);
      return false;
    }
  }

  /// With nothing native to import, a receipt is only kept while it guards
  /// the invite it came from (acknowledged, and that invite still pending).
  Future<void> _tidy(_Receipt? receipt) async {
    if (receipt == null) return;
    final isGuarding =
        receipt.isAcked &&
        _links.isPendingLive &&
        _links.pendingSavedAt == receipt.at;
    if (isGuarding) return;
    await _deleteReceipt();
  }

  Future<_Receipt?> _readReceipt() async {
    try {
      final raw = await _store.readValue(receiptKey).timeout(storageTimeout);
      if (raw == null) return null;
      final json = jsonDecode(raw);
      if (json is! Map) return null;
      final id = json['id'];
      final at = json['at'];
      if (id is! String || id.isEmpty || at is! int) return null;
      return _Receipt(
        id,
        DateTime.fromMillisecondsSinceEpoch(at),
        json['acked'] == true,
      );
    } on TimeoutException {
      return null;
    } catch (e, st) {
      AppLog.e(_tag, e, st);
      return null;
    }
  }

  Future<bool> _writeReceipt(_Receipt receipt) async {
    try {
      await _store
          .writeValue(
            receiptKey,
            jsonEncode({
              'id': receipt.id,
              'at': receipt.at.millisecondsSinceEpoch,
              'acked': receipt.isAcked,
            }),
          )
          .timeout(storageTimeout);
      return true;
    } on TimeoutException {
      AppLog.w(_tag, 'receipt write timed out');
      return false;
    } catch (e, st) {
      AppLog.e(_tag, e, st);
      return false;
    }
  }

  Future<void> _deleteReceipt() async {
    try {
      await _store.deleteValue(receiptKey).timeout(storageTimeout);
    } on TimeoutException {
      AppLog.w(_tag, 'receipt delete timed out');
    } catch (e, st) {
      AppLog.e(_tag, e, st);
    }
  }
}

class _Invite {
  const _Invite(this.target, this.at);

  final ConnectCode target;
  final DateTime at;
}

/// What the app remembers about a handoff it took in: its id and capture
/// time, and whether native was told.
class _Receipt {
  const _Receipt(this.id, this.at, this.isAcked);

  final String id;
  final DateTime at;
  final bool isAcked;
}
