import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'package:connectum/core/network/ws_actions.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:get/get.dart';
import 'package:web_socket_channel/io.dart';

import '../../core/config/app_config.dart';
import '../../core/crash/crash_breadcrumbs.dart';
import '../../core/crash/crash_service.dart';
import '../api/api_client.dart';
import '../redact.dart';
import '../repositories/org_session_repository.dart';
import '../session_store.dart';
import 'connectivity_service.dart';
import 'frame_capture.dart';
import '../../core/log/safe.dart';
import '../../core/log/api_log.dart';
import '../../core/log/app_log.dart';

Object? _decodeFrame(String raw) => jsonDecode(raw);

enum SocketState {
  connecting,
  online,
  offline,
  sessionReplaced,
  authFailed,
  expired,
  superseded,
}

class SocketCallError implements Exception {
  const SocketCallError(this.code, [this.message = '', this.details]);

  final String code;
  final String message;
  final Object? details;

  bool get isConnectionGap =>
      code == 'timeout' || code == 'disconnected' || code == 'not_connected';

  @override
  String toString() => 'SocketCallError($code)';
}

class SocketService extends GetxService with WidgetsBindingObserver {
  SocketService(
    this._session,
    this._connectivity,
    ApiClient api, {
    OrgSessionRepository? sessions,
  }) : sessions = sessions ?? OrgSessionRepository(api, _session);

  static const _pace = Duration(milliseconds: 400);
  static const _handshakeTimeout = Duration(seconds: 15);
  static const _stableAfter = Duration(seconds: 10);
  static const _maxBackoff = Duration(seconds: 15);

  final SessionStore _session;
  final ConnectivityService _connectivity;

  /// `GET /session`: the handshake check, and the own name kept current.
  final OrgSessionRepository sessions;

  final connection = SocketState.offline.obs;
  final eventLog = <String>[].obs;

  final _events = StreamController<Map<String, dynamic>>.broadcast();
  final _onlineSignal = StreamController<void>.broadcast();
  final _calls = <String, Completer<Map<String, dynamic>>>{};
  final _random = Random();

  IOWebSocketChannel? _channel;
  StreamSubscription<dynamic>? _subscription;
  Timer? _retryTimer;
  Timer? _handshakeTimer;
  Timer? _stableTimer;
  int _attempt = 0;
  int _callSeq = 0;
  bool _wantConnected = false;
  bool _hasWelcome = false;
  DateTime _nextSlot = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _pausedUntil = DateTime.fromMillisecondsSinceEpoch(0);

  /// Only events of the organisation and person that are active now: an event
  /// that was read from the previous organisation's connection and is still on
  /// its way when the person switches is dropped.
  Stream<Map<String, dynamic>> get events => _events.stream.where(isCurrent);

  /// `<org>/<user>` of the connection the events are read from.
  String? _connScope;

  String get _scopeKey => '${_session.orgId}/${_session.userId}';

  bool isCurrent(Map<String, dynamic> event) => event[scopeField] == _scopeKey;

  static const scopeField = '_scope';

  /// Fires after every successful handshake (`welcome`).
  Stream<void> get onOnline => _onlineSignal.stream;

  bool get isOnline => connection.value == SocketState.online;

  @override
  void onInit() {
    super.onInit();
    WidgetsBinding.instance.addObserver(this);
    ever(connection, (state) {
      AppLog.i('socket', 'state=${state.name}');
      if (kDebugMode) debugPrint('notifyflow: socket state=$state');
      if (state == SocketState.online) CrashBreadcrumbs.add(Crumb.wsConnected);
    });
    ever(_connectivity.hasNetwork, (hasNetwork) {
      if (!_wantConnected) return;
      if (hasNetwork) {
        connectNow(resetBackoff: true);
      } else {
        _drop(SocketState.offline);
      }
    });
    ever(_connectivity.simulateOffline, (isSimulated) {
      if (!_wantConnected) return;
      if (isSimulated) {
        _drop(SocketState.offline);
      } else {
        connectNow(resetBackoff: true);
      }
    });
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.inactive &&
        state != AppLifecycleState.hidden) {
      CrashBreadcrumbs.add(Crumb.lifecycle, code: state.name);
    }
    if (kDebugMode) {
      debugPrint(
        'notifyflow: socket lifecycle=$state connection=${connection.value} '
        'wantConnected=$_wantConnected (the socket is not closed or paused on '
        'lifecycle changes)',
      );
    }
    if (state == AppLifecycleState.resumed &&
        (_session.current.value?.isExpired ?? false)) {
      _drop(SocketState.expired);
      return;
    }
    // Offline, the reconnect's welcome does this instead.
    if (state == AppLifecycleState.resumed && _wantConnected && isOnline) {
      fireAndLog('socket_service', sessions.refresh);
    }
    if (state == AppLifecycleState.resumed &&
        _wantConnected &&
        !isOnline &&
        connection.value != SocketState.connecting) {
      connectNow(resetBackoff: true);
    }
  }

  void start() {
    _wantConnected = true;
    if (_isEnded(connection.value)) connection.value = SocketState.offline;
    connectNow(resetBackoff: true);
  }

  Future<void> stop() async {
    _wantConnected = false;
    _retryTimer?.cancel();
    if (isOnline) _channel?.sink.add(WsCommands.quit);
    _drop(SocketState.offline);
  }

  Future<void> connectNow({bool resetBackoff = false}) async {
    if (!_wantConnected) return;
    if (resetBackoff) _attempt = 0;
    final state = connection.value;
    if (state == SocketState.connecting || state == SocketState.online) return;
    // The server ended this session (a password change, a sign-in elsewhere):
    // the old token is never tried again, only `start` after a new sign-in.
    if (_isEnded(state)) return;
    if (_session.current.value?.isExpired ?? false) {
      _drop(SocketState.expired);
      return;
    }
    if (!AppConfig.isConfigured ||
        !_session.hasSession ||
        _connectivity.simulateOffline.value ||
        !_connectivity.hasNetwork.value) {
      connection.value = SocketState.offline;
      return;
    }
    _retryTimer?.cancel();
    connection.value = SocketState.connecting;
    _hasWelcome = false;
    _connScope = _scopeKey;
    try {
      final client = HttpClient();
      if (kDebugMode) {
        client.badCertificateCallback = (_, host, _) =>
            AppConfig.trustedHosts.contains(host);
      }
      final channel = IOWebSocketChannel.connect(
        Uri.parse(AppConfig.wsUrl),
        pingInterval: const Duration(seconds: 20),
        connectTimeout: const Duration(seconds: 15),
        customClient: client,
      );
      await channel.ready;
      _channel = channel;
      _subscription = channel.stream.listen(
        _onData,
        onDone: () => _onClosed(channel),
        onError: (Object e, StackTrace st) {
          AppLog.e('socket_service', e, st, 'stream');
          _onClosed(channel);
        },
      );
      // The server stores usernames in lower case and wants exactly that; the
      // stored user id keeps the original for display.
      channel.sink.add(
        jsonEncode({
          'username': _session.userId?.toLowerCase(),
          'token': _session.token,
        }),
      );
      _handshakeTimer = Timer(_handshakeTimeout, () {
        if (!_hasWelcome) _drop(SocketState.offline, retry: true);
      });
    } catch (e, st) {
      AppLog.e('socket_service', e, st, 'connect');
      _drop(SocketState.offline, retry: true);
    }
  }

  /// Frames over this many characters are decoded in an isolate; smaller ones
  /// on the UI isolate (a tiny decode costs less than the isolate hop).
  static const decodeThreshold = 64 * 1024;

  int _framesPending = 0;
  int _frameEpoch = 0;
  Future<void> _frameChain = Future<void>.value();

  /// Frames reach the listeners in arrival order: while a large frame is still
  /// decoding, every later frame (small ones too) waits behind it.
  void _onData(dynamic raw) {
    if (raw is! String) return;
    if (raw.length <= decodeThreshold && _framesPending == 0) {
      _dispatch(_decodeInline(raw));
      return;
    }
    final epoch = _frameEpoch;
    final Future<Object?> decoding = raw.length > decodeThreshold
        ? _decodeInIsolate(raw)
        : Future<Object?>.value(_decodeInline(raw));
    _framesPending++;
    _frameChain = _frameChain.then((_) async {
      try {
        final decoded = await decoding;
        if (epoch == _frameEpoch) _dispatch(decoded);
      } catch (e, s) {
        AppLog.e('socket_service', e, s, 'frame');
      } finally {
        _framesPending--;
      }
    });
  }

  Object? _decodeInline(String raw) {
    try {
      return jsonDecode(raw);
    } catch (e, s) {
      CrashService.nonFatal(e, s, 'ws frame parse');
      return null;
    }
  }

  Future<Object?> _decodeInIsolate(String raw) async {
    final watch = Stopwatch()..start();
    try {
      final out = await compute(_decodeFrame, raw);
      AppLog.i(
        'SMARTVIEW',
        'frame decoded in isolate size=${raw.length} ms=${watch.elapsedMilliseconds}',
      );
      return out;
    } catch (e, s) {
      CrashService.nonFatal(e, s, 'ws frame parse');
      return null;
    }
  }

  void _dispatch(Object? decoded) {
    try {
      _handleFrame(decoded);
    } catch (e, s) {
      AppLog.e('socket_service', e, s, 'dispatch');
    }
  }

  void _handleFrame(Object? decoded) {
    if (decoded is! Map) return;
    final event = decoded.cast<String, dynamic>();
    _log('<- ${Redact.event(event)}');
    if (!kReleaseMode) FrameCapture.received(event);
    final type = event['type'];
    if (type == 'welcome') {
      _hasWelcome = true;
      _handshakeTimer?.cancel();
      // The backoff restarts only once the connection has held for a while: a
      // server that closes right after the welcome must not be retried at the
      // shortest delay forever.
      _stableTimer?.cancel();
      _stableTimer = Timer(_stableAfter, () => _attempt = 0);
      connection.value = SocketState.online;
      _onlineSignal.add(null);
      fireAndLog('socket_service', sessions.refresh);
      return;
    }
    if (type == 'error' && !_hasWelcome) {
      _onHandshakeError('${event['text'] ?? ''}');
      return;
    }
    if (type == 'error' && '${event['text']}'.contains('Too many commands')) {
      _pausedUntil = DateTime.now().add(
        Duration(milliseconds: 2000 + _random.nextInt(2000)),
      );
    }
    if (type == 'sd') {
      final call = _calls.remove('${event['reqId']}');
      if (call != null) {
        if (event['ok'] == true) {
          call.complete((event['data'] as Map?)?.cast<String, dynamic>() ?? {});
        } else {
          final error = (event['error'] as Map?) ?? {};
          call.completeError(
            SocketCallError(
              '${error['code'] ?? 'error'}',
              '${error['message'] ?? ''}',
              error['details'],
            ),
          );
        }
      }
      return;
    }
    if (type == 'sd_event') {
      switch (event['event']) {
        case 'session_replaced':
          _drop(SocketState.sessionReplaced);
        case 'session_expired' || 'session_ended':
          _drop(SocketState.expired);
        case 'connection_superseded':
          _drop(SocketState.superseded);
        case 'disconnected':
          if (event['reason'] == 'account_deactivated') {
            _drop(SocketState.authFailed);
          } else {
            _drop(SocketState.offline, retry: true);
          }
      }
    }
    event[scopeField] = _connScope;
    _events.add(event);
  }

  // The docs give no error codes for handshake failures, only texts.
  // "Username taken" only appears when the connection carries no Connectum
  // session, so it is an auth failure, never a retry.
  Future<void> _onHandshakeError(String text) async {
    if (text.contains('Username taken') ||
        text.contains('Sign in to Connectum first') ||
        text.contains('different username')) {
      _drop(SocketState.authFailed);
      return;
    }
    _drop(SocketState.offline);
    try {
      await sessions.fetch();
    } on ApiException catch (e) {
      if (e.isUnauthorized) {
        connection.value = SocketState.authFailed;
        return;
      }
    }
    if (_wantConnected) _scheduleRetry();
  }

  static bool _isEnded(SocketState state) =>
      state == SocketState.sessionReplaced ||
      state == SocketState.authFailed ||
      state == SocketState.expired ||
      state == SocketState.superseded;

  void _onClosed(IOWebSocketChannel channel) {
    if (!identical(channel, _channel)) return;
    CrashBreadcrumbs.add(Crumb.wsClosed, code: '${channel.closeCode ?? ''}');
    final state = connection.value;
    final keep = _isEnded(state);
    _drop(keep ? state : SocketState.offline, retry: !keep);
  }

  void _drop(SocketState next, {bool retry = false}) {
    _handshakeTimer?.cancel();
    _stableTimer?.cancel();
    if (_isEnded(next)) _retryTimer?.cancel();
    _frameEpoch++;
    _subscription?.cancel();
    _subscription = null;
    _channel?.sink.close();
    _channel = null;
    _hasWelcome = false;
    for (final call in _calls.values) {
      call.completeError(const SocketCallError('disconnected'));
    }
    _calls.clear();
    if (connection.value != next) connection.value = next;
    if (retry && _wantConnected) _scheduleRetry();
  }

  @visibleForTesting
  void receiveForTest(String frame) => _onData(frame);

  @visibleForTesting
  Stream<Map<String, dynamic>> get unfilteredEventsForTest => _events.stream;

  @visibleForTesting
  bool get isRetryScheduled => _retryTimer?.isActive ?? false;

  @visibleForTesting
  void emitOnline() {
    connection.value = SocketState.online;
    _onlineSignal.add(null);
  }

  /// 1 s, 2 s, 4 s, 8 s, then 15 s.
  static Duration backoff(int attempt) {
    final ms = 1000 * pow(2, min(attempt, 10)).toInt();
    return Duration(milliseconds: min(ms, _maxBackoff.inMilliseconds));
  }

  // Capped exponential backoff with jitter; reset after a stable connection.
  void _scheduleRetry() {
    _retryTimer?.cancel();
    final base = backoff(_attempt).inMilliseconds;
    final delay = (base * (0.8 + _random.nextDouble() * 0.4)).round();
    _attempt = min(_attempt + 1, 10);
    CrashBreadcrumbs.add(Crumb.wsReconnect);
    AppLog.i('socket', 'reconnect in ${delay}ms (attempt $_attempt)');
    _retryTimer = Timer(Duration(milliseconds: delay), connectNow);
  }

  /// Runs [run] on every `welcome`. A drop mid-run ends it quietly (the next
  /// `welcome` runs it again); a trigger while it runs becomes one follow-up
  /// run.
  StreamSubscription<void> listenOnline(
    String name,
    FutureOr<void> Function() run,
  ) {
    var isRunning = false;
    var isAgain = false;
    return onOnline.listen((_) async {
      if (isRunning) {
        isAgain = true;
        return;
      }
      isRunning = true;
      try {
        do {
          isAgain = false;
          try {
            await run();
          } on SocketCallError catch (e) {
            _logGap(name, e);
          } on StateError catch (e) {
            _logGap(name, e);
          } catch (e, st) {
            AppLog.e('socket_service', e, st, 'online listener');
          }
        } while (isAgain && isOnline);
      } finally {
        isRunning = false;
      }
    }, onError: streamOnError('socket_service'));
  }

  void _logGap(String name, Object error) {
    if (kDebugMode) debugPrint('connectflow: $name aborted ($error)');
  }

  Future<bool> sendCommand(String line) async {
    if (!isOnline) return false;
    final pause = _pausedUntil.difference(DateTime.now());
    if (!pause.isNegative) await Future<void>.delayed(pause);
    final now = DateTime.now();
    final wait = _nextSlot.difference(now);
    _nextSlot = (wait.isNegative ? now : _nextSlot).add(_pace);
    if (!wait.isNegative) await Future<void>.delayed(wait);
    final channel = _channel;
    if (!isOnline || channel == null) return false;
    final words = line.split(' ');
    _log(
      '-> ${words.take(line.startsWith('${WsCommands.cid} ') ? 3 : 1).join(' ')}',
    );
    if (kDebugMode && line.startsWith('${WsCommands.react} ')) {
      final emoji = line.split(' ').last;
      debugPrint(
        'REACT frame: $line  codepoints=${emoji.runes.map((r) => 'U+${r.toRadixString(16).toUpperCase()}').join(' ')}',
      );
    }
    channel.sink.add(line);
    if (!kReleaseMode) FrameCapture.sent(line);
    return true;
  }

  Future<Map<String, dynamic>> sdCall(
    String action,
    Map<String, dynamic> args, {
    Duration timeout = const Duration(seconds: 12),
  }) {
    final id = 'm-${++_callSeq}';
    final watch = Stopwatch()..start();
    return _call(
      id,
      '${WsCommands.sd} $action ${jsonEncode({...args, 'reqId': id})}',
      timeout,
      action: action,
      request: args,
    ).then(
      (data) {
        AppLog.i('sd_call', '$action ok ${watch.elapsedMilliseconds} ms');
        return data;
      },
      onError: (Object e, StackTrace st) {
        final code = e is SocketCallError ? e.code : e.runtimeType;
        AppLog.w(
          'sd_call',
          '$action failed code=$code ${watch.elapsedMilliseconds} ms',
        );
        Error.throwWithStackTrace(e, st);
      },
    );
  }

  /// Sends a raw `#command` line whose answer is an `sd` envelope. The server
  /// sets its `reqId` to `#<canonical command name>`.
  Future<Map<String, dynamic>> hashCall(
    String line,
    String name, {
    Duration timeout = const Duration(seconds: 12),
  }) => _call('#$name', line, timeout, action: '#$name', request: line);

  /// The one place every socket API call passes: logs it (file only, redacted)
  /// while the log is on.
  Future<Map<String, dynamic>> _call(
    String id,
    String line,
    Duration timeout, {
    required String action,
    Object? request,
  }) {
    final log = ApiLog.begin(action, request);
    final answer = _send(id, line, timeout);
    if (log == null) return answer;
    return answer.then(
      (data) {
        log.ok(data);
        return data;
      },
      onError: (Object e, StackTrace st) {
        if (e is SocketCallError && !e.isConnectionGap) {
          log.failed(e.code, e.message, body: e.details);
        } else {
          log.noResponse(
            e.runtimeType.toString(),
            e is SocketCallError ? e.code : null,
          );
        }
        Error.throwWithStackTrace(e, st);
      },
    );
  }

  Future<Map<String, dynamic>> _send(
    String id,
    String line,
    Duration timeout,
  ) async {
    if (!isOnline) throw const SocketCallError('not_connected');
    final completer = Completer<Map<String, dynamic>>();
    _calls[id] = completer;
    // Listened to before the send waits for its slot: a drop meanwhile
    // completes the call with an error nobody would otherwise receive.
    final answer = completer.future.timeout(
      timeout,
      onTimeout: () {
        _calls.remove(id);
        throw const SocketCallError('timeout');
      },
    );
    final sent = await sendCommand(line);
    if (!sent) {
      _calls.remove(id);
      answer.ignore();
      throw const SocketCallError('not_connected');
    }
    return answer;
  }

  void _log(String line) {
    if (!kDebugMode) return;
    eventLog.insert(0, line);
    if (eventLog.length > 20) eventLog.removeRange(20, eventLog.length);
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    _retryTimer?.cancel();
    _drop(SocketState.offline);
    _events.close();
    _onlineSignal.close();
    super.onClose();
  }
}
