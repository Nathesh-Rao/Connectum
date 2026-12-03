import 'dart:convert';

import 'package:connectum/core/network/ws_actions.dart';

/// One request may be at most 256 KB (the server refuses a bigger one, and a
/// connection may be closed instead of answering). A record with several very
/// large texts can reach that, so the phone measures the request it is about
/// to send and never sends one that is over.
class RecordSize {
  RecordSize._();

  static const limit = 256 * 1024;

  /// The request id the socket adds, at its longest.
  static const _reqIdSlack = 'm-999999999';

  /// The bytes of the text frame `/sd <action> <json>` the socket sends:
  /// the action, the arguments and the `reqId`, in UTF-8.
  static int requestBytes(String action, Map<String, dynamic> args) => utf8
      .encode(
        '${WsCommands.sd} $action ${jsonEncode({...args, 'reqId': _reqIdSlack})}',
      )
      .length;

  static bool isOver(String action, Map<String, dynamic> args) =>
      requestBytes(action, args) > limit;

  /// The [count] biggest values of a record, biggest first: the field key and
  /// the UTF-8 bytes of its value.
  static List<({String key, int bytes})> largest(
    Map<String, dynamic> values, {
    int count = 3,
  }) {
    final sized = [
      for (final e in values.entries)
        (key: e.key, bytes: utf8.encode(jsonEncode(e.value)).length),
    ]..sort((a, b) => b.bytes.compareTo(a.bytes));
    return sized.take(count).toList();
  }

  /// "312 KB".
  static String kb(int bytes) => '${(bytes / 1024).ceil()} KB';

  /// The plain sentence: how big the request is, the limit, and the largest
  /// fields by their captions ([captionOf] gives a field's caption).
  static String message(
    int bytes,
    Map<String, dynamic> values,
    String Function(String key) captionOf,
  ) {
    final top = largest(values);
    final fields = top.isEmpty
        ? ''
        : ' The largest: ${[for (final t in top) '${captionOf(t.key)} (${kb(t.bytes)})'].join(', ')}.';
    return 'This record is too large to send: ${kb(bytes)}, and one save can be '
        '${kb(limit)} at most.$fields Shorten them and save again.';
  }
}
