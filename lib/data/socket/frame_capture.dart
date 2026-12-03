import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../core/log/app_log.dart';
import '../../core/network/ws_actions.dart';

/// The last frames of one action, already masked. [reply] is a push when
/// nothing was sent under this name.
class CapturedFrames {
  String? request;
  String? reply;

  String get text => [
    if (request != null) 'request:\n$request',
    if (reply != null) 'reply:\n$reply',
  ].join('\n\n');
}

/// Debug and profile builds only: the shape of the last request and reply of
/// each action (and of each push), to copy from `/debug/form-json`. Every
/// value is replaced by its type before it is kept, so no token, text or id is
/// held; in a release build nothing is recorded at all.
abstract final class FrameCapture {
  static const isOn = !kReleaseMode;

  static const _listShown = 5;
  static const _maxPending = 100;

  static final frames = <String, CapturedFrames>{};
  static final _pending = <String, String>{};

  /// Maps under these keys are keyed by data (people, files, forms), so their
  /// keys are masked too.
  static const _dataKeyed = {
    'users',
    'people',
    'members',
    'names',
    'structures',
    'files',
    'formCounts',
    'profiles',
    'links',
    'optionLabels',
    'optionData',
    'optionProps',
  };

  /// The second word of these lines is a protocol word, not data.
  static const _scoped = {
    WsCommands.delete,
    WsCommands.react,
    WsCommands.edit,
    WsCommands.typing,
    WsCommands.history,
  };
  static const _scopes = {'dm', 'group', 'host', 'global', 'self'};

  static final _plainKey = RegExp(r'^[A-Za-z_][A-Za-z0-9_]{0,39}$');
  static final _day = RegExp(r'^\d{4}-\d{2}-\d{2}$');
  static final _time = RegExp(r'^\d{2}:\d{2}$');
  static final _dayTime = RegExp(r'^\d{4}-\d{2}-\d{2} \d{2}:\d{2}$');

  static void clear() {
    frames.clear();
    _pending.clear();
  }

  /// A line that went on the socket.
  static void sent(String line) {
    if (!isOn) return;
    try {
      if (line.startsWith('${WsCommands.sd} ')) {
        _sentSd(line);
      } else if (line.startsWith('#')) {
        final name = line.split(' ').first;
        _pending[name] = name;
        _request(name, '$name <args>');
      } else {
        final words = line.split(' ');
        final isWrapped = words.first == WsCommands.cid && words.length > 2;
        final rest = isWrapped ? words.sublist(2) : words;
        final verb = rest.first;
        _request(
          verb,
          [
            if (isWrapped) '${WsCommands.cid} <cid>',
            verb,
            if (verb == WsCommands.cmdComplete)
              _maskedJson(rest.sublist(1).join(' '))
            else if (rest.length > 1) ...[
              if (_scoped.contains(verb) && _scopes.contains(rest[1])) rest[1],
              '<args>',
            ],
          ].join(' '),
        );
      }
    } catch (e, st) {
      AppLog.e('frame_capture', e.runtimeType, st, 'sent');
    }
  }

  static void _sentSd(String line) {
    final from = WsCommands.sd.length + 1;
    final space = line.indexOf(' ', from);
    if (space < 0) return;
    final action = line.substring(from, space);
    final json = line.substring(space + 1);
    final args = jsonDecode(json);
    if (args is Map) {
      while (_pending.length >= _maxPending) {
        _pending.remove(_pending.keys.first);
      }
      _pending['${args['reqId']}'] = action;
    }
    _request(action, '${WsCommands.sd} $action ${_maskedJson(json)}');
  }

  static void _request(String name, String text) {
    (frames[name] ??= CapturedFrames())
      ..request = text
      ..reply = null;
  }

  /// A decoded frame that came in.
  static void received(Map<String, dynamic> frame) {
    if (!isOn) return;
    try {
      final type = '${frame['type']}';
      final String name;
      if (type == 'sd') {
        final reqId = '${frame['reqId']}';
        name = _pending.remove(reqId) ?? '${frame['action']}';
      } else if (type == 'sd_event') {
        name = 'push ${frame['event']}';
      } else {
        name = 'push $type';
      }
      (frames[name] ??= CapturedFrames()).reply = const JsonEncoder.withIndent(
        '  ',
      ).convert(maskFrame(frame));
    } catch (e, st) {
      AppLog.e('frame_capture', e.runtimeType, st, 'received');
    }
  }

  /// The envelope's own words (`type`, `action`, `event`, `ok`, the error's
  /// `code`) stay; every other value becomes its type.
  static Map<String, Object?> maskFrame(Map<String, dynamic> frame) {
    final out = mask(frame) as Map<String, Object?>;
    for (final k in const ['type', 'action', 'event', 'ok']) {
      if (frame.containsKey(k)) out[k] = frame[k];
    }
    final error = frame['error'];
    final masked = out['error'];
    if (error is Map && masked is Map) masked['code'] = error['code'];
    return out;
  }

  static String _maskedJson(String json) {
    try {
      return jsonEncode(mask(jsonDecode(json)));
    } on FormatException {
      return '<args>';
    }
  }

  static Object? mask(
    Object? v, {
    bool isDataKeyed = false,
    String under = '',
  }) {
    if (v == null) return null;
    if (v is bool) return '<bool>';
    if (v is num) return '<number>';
    if (v is String) return _maskText(v);
    if (v is List) {
      return [
        for (final e in v.take(_listShown))
          mask(e, isDataKeyed: isDataKeyed, under: under),
        if (v.length > _listShown) '<${v.length - _listShown} more>',
      ];
    }
    if (v is Map) {
      final out = <String, Object?>{};
      var hidden = 0;
      for (final e in v.entries) {
        final key = '${e.key}';
        final isKept = !isDataKeyed && _plainKey.hasMatch(key);
        out[isKept ? key : '<key${++hidden}>'] = mask(
          e.value,
          // `labels` is keyed by field, and each field's map by value.
          isDataKeyed: _dataKeyed.contains(key) || under == 'labels',
          under: key,
        );
      }
      return out;
    }
    return '<value>';
  }

  static String _maskText(String v) {
    if (v.isEmpty) return '<string:empty>';
    if (_day.hasMatch(v)) return '<string:yyyy-mm-dd>';
    if (_time.hasMatch(v)) return '<string:HH:MM>';
    if (_dayTime.hasMatch(v)) return '<string:yyyy-mm-dd HH:MM>';
    if (v == 'Yes' || v == 'No') return '<string:Yes|No>';
    return '<string>';
  }
}
