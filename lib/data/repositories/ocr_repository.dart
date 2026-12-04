import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart' show CancelToken;
import 'package:get/get.dart';

import '../../core/log/log.dart';
import '../../core/network/api_endpoints.dart';
import '../api/api_client.dart';
import '../models/ocr_template.dart';
import '../session_store.dart';
import '../socket/socket_service.dart';

enum OcrProblem { noFile, tooLarge, noText, refused, cancelled }

/// Why a document could not be read. [code] and [message] are the server's.
class OcrException implements Exception {
  const OcrException(this.problem, {this.code = '', this.message = ''});

  final OcrProblem problem;
  final String code;
  final String message;

  @override
  String toString() => 'OcrException(${problem.name} $code)';
}

/// Document reading on the server and the mappings the organisation remembers
/// per form. Nothing of a document is kept, logged or reported here.
class OcrRepository {
  OcrRepository(
    this._api,
    this._session, [
    this._socket,
    DateTime Function()? now,
  ]) : _now = now ?? DateTime.now;

  static const maxBytes = 10 * 1024 * 1024;
  static const keepFor = Duration(seconds: 30);
  static const readTimeout = Duration(seconds: 120);

  /// The ranges the server holds a saved mapping to.
  static const maxHash = 9007199254740991;
  static const maxPlace = 100000;
  static const maxFingerprint = 60;
  static const maxFields = 200;

  final ApiClient _api;
  final SessionStore _session;
  final SocketService? _socket;
  final DateTime Function() _now;

  /// Is document reading on for this person right now?
  final isAvailable = false.obs;

  DateTime? _askedAt;
  Future<bool>? _asking;
  int _run = 0;
  String? _scope;

  String? get _scopeNow {
    final info = _session.current.value;
    return info == null ? null : '${info.orgId}/${info.userId}';
  }

  /// Whose mappings these are; taken at a scan, so that nothing read for one
  /// organisation is saved into another.
  String get scope => _scopeNow ?? '';

  /// Watches the session and the socket. Called once, by the app's binding.
  void listen() {
    _scope = _scopeNow;
    ever(_session.current, (_) {
      if (_scopeNow == _scope) return;
      _scope = _scopeNow;
      _forget();
    });
    final socket = _socket;
    if (socket == null) return;
    socket.events.listen((e) {
      if (e['type'] == 'sd_event' && e['event'] == 'plugins_changed') {
        fireAndLog('ocr', () => refresh(isForced: true));
      }
    }, onError: streamOnError('ocr'));
    socket.listenOnline('ocr', () => refresh(isForced: true));
  }

  void _forget() {
    _run++;
    _askedAt = null;
    _asking = null;
    isAvailable.value = false;
  }

  /// Asks whether reading is on, keeping an answer for [keepFor]. Any failure
  /// means no.
  Future<bool> refresh({bool isForced = false}) {
    if (isForced) {
      _run++;
      _askedAt = null;
      _asking = null;
    }
    final at = _askedAt;
    if (at != null && _now().difference(at) < keepFor) {
      return Future.value(isAvailable.value);
    }
    return _asking ??= _ask(_run);
  }

  Future<bool> _ask(int run) async {
    var isOn = false;
    var isAnswer = false;
    try {
      if (_session.token != null) {
        final data = await _api.unreported('GET', ApiEndpoints.ocrStatus);
        isOn = data['enabled'] == true;
        isAnswer = true;
      }
    } on ApiException catch (e) {
      // The server's own no is kept; a network failure is asked again.
      isAnswer = e.status != null;
    } catch (e) {
      AppLog.w('ocr', 'availability failed: ${e.runtimeType}');
    }
    if (run != _run) return isAvailable.value;
    _asking = null;
    _askedAt = isAnswer ? _now() : null;
    isAvailable.value = isOn;
    return isOn;
  }

  /// The text of the document. Throws [OcrException].
  Future<String> read(
    Uint8List bytes,
    String mime, {
    CancelToken? cancel,
  }) async {
    if (bytes.isEmpty) throw const OcrException(OcrProblem.noFile);
    if (bytes.length > maxBytes) throw const OcrException(OcrProblem.tooLarge);
    final Map<String, dynamic> data;
    try {
      data = await _api.unreported(
        'POST',
        ApiEndpoints.ocrRead,
        body: Stream.value(bytes),
        contentType: mime.isEmpty ? 'application/octet-stream' : mime,
        contentLength: bytes.length,
        timeout: readTimeout,
        cancel: cancel,
      );
    } on ApiException catch (e) {
      if (e.code == 'cancelled') throw const OcrException(OcrProblem.cancelled);
      // Only the server's own words are shown, never the HTTP client's.
      final isOurs = e.code == 'network' || e.code == 'bad_response';
      throw OcrException(
        OcrProblem.refused,
        code: e.status == 413 && isOurs ? 'too_large' : e.code,
        message: isOurs ? '' : e.message,
      );
    } catch (e) {
      AppLog.w('ocr', 'read failed: ${e.runtimeType}');
      throw const OcrException(OcrProblem.refused);
    }
    final text = data['text'];
    final trimmed = text is String ? text.replaceAll(_edges, '') : '';
    if (trimmed.isEmpty) throw const OcrException(OcrProblem.noText);
    return trimmed;
  }

  /// What the web's `trim` takes off: the regex `\s`, unlike Dart's `trim`,
  /// leaves U+0085, which would move every row number.
  static final _edges = RegExp(r'^\s+|\s+$');

  /// A form's name as the server takes it: 1 to 120 printable ASCII
  /// characters, no space.
  static bool isFormId(String tstruct) =>
      tstruct.isNotEmpty &&
      tstruct.length <= 120 &&
      tstruct.codeUnits.every((c) => c >= 33 && c <= 126);

  /// The mappings remembered for the form; any failure means none.
  Future<List<DocTemplate>> templates(String tstruct) async {
    if (!isFormId(tstruct)) return const [];
    try {
      final data = await _api.unreported(
        'POST',
        ApiEndpoints.ocrMapsList,
        body: {'tstruct': tstruct},
      );
      final list = data['templates'];
      return [
        if (list is List)
          for (final t in list)
            if (DocTemplate.fromJson(t) case final DocTemplate found) found,
      ];
    } catch (e) {
      AppLog.w('ocr', 'mappings not loaded: ${e.runtimeType}');
      return const [];
    }
  }

  static final _digits = RegExp(r'^[0-9]{1,24}$');

  static bool _isHash(int n) => n >= 0 && n <= maxHash;

  /// Would the server take this mapping?
  static bool isValid(DocTemplate t) =>
      _digits.hasMatch(t.id) &&
      t.fp.length <= maxFingerprint &&
      t.fp.every(_isHash) &&
      t.map.isNotEmpty &&
      t.map.length <= maxFields &&
      t.map.entries.every((e) {
        final bytes = utf8.encode(e.key).length;
        final at = e.value;
        return bytes >= 1 &&
            bytes <= 100 &&
            DocLocator.kinds.contains(at.k) &&
            _isHash(at.l) &&
            at.r >= 0 &&
            at.r <= maxPlace &&
            at.c >= 0 &&
            at.c <= maxPlace;
      });

  /// Saves a mapping, silently: false when it was not sent or not taken. One
  /// the server would refuse, an empty map included, is never sent.
  Future<bool> save(String tstruct, DocTemplate template) async {
    if (!isFormId(tstruct) || !isValid(template)) return false;
    try {
      await _api.unreported(
        'POST',
        ApiEndpoints.ocrMapsSave,
        body: {'tstruct': tstruct, 'template': template.toJson()},
      );
      return true;
    } catch (e) {
      AppLog.w('ocr', 'mapping not saved: ${e.runtimeType}');
      return false;
    }
  }
}
