import 'dart:async';
import 'dart:collection';
import 'dart:math';

import 'package:connectum/data/models/models.dart';

/// Whether a list field's choices could be had for a scan. [waiting]: a field
/// it depends on is still empty, which is nothing wrong.
enum OcrOptionsState { ready, failed, waiting }

/// The choices of one list field for one scan: the value the form stores and
/// the words shown for it. The automatic match, the review and the apply all
/// read the same ones.
class OcrOptions {
  const OcrOptions(this.state, [this.choices = const []]);

  const OcrOptions.ready(List<FormChoice> choices)
    : this(OcrOptionsState.ready, choices);

  static const failed = OcrOptions(OcrOptionsState.failed);
  static const waiting = OcrOptions(OcrOptionsState.waiting);

  final OcrOptionsState state;
  final List<FormChoice> choices;
}

/// Where a list's choices come from, as a code for the diagnostics.
String ocrSourceKind(FormFieldDef f) {
  if (f.raw['peopleQuery'] is Map &&
      ((f.raw['peopleQuery'] as Map)['params'] is Map)) {
    return 'people_query';
  }
  final hasOwn = f.raw['options'] is List;
  if (f.source.isNotEmpty) return hasOwn ? 'source_carried' : 'source_asked';
  if (!hasOwn) return 'none';
  return f.raw['optionLabels'] is Map ? 'static_labels' : 'static';
}

/// The choices a definition carries itself.
OcrOptions ocrOptionsOfDefinition(FormFieldDef f) {
  final labels = f.raw['optionLabels'];
  return OcrOptions.ready([
    for (final o in f.options)
      FormChoice(
        o,
        labels is Map && idText(labels[o]).isNotEmpty ? idText(labels[o]) : o,
      ),
  ]);
}

/// The choices of every list field of [fields], a few at a time (the server
/// takes four slow asks per connection). What is not there after [timeout] is
/// failed; nothing is asked again here.
Future<Map<String, OcrOptions>> loadOcrOptions(
  List<FormFieldDef> fields,
  Future<OcrOptions> Function(FormFieldDef f) one, {
  int atOnce = 3,
  Duration timeout = const Duration(seconds: 4),
}) async {
  final lists = [
    for (final f in fields)
      if (f.type == 'list') f,
  ];
  if (lists.isEmpty) return const {};
  final out = <String, OcrOptions>{};
  final queue = Queue.of(lists);
  var isOver = false;
  Future<void> worker() async {
    while (queue.isNotEmpty && !isOver) {
      final f = queue.removeFirst();
      OcrOptions got;
      try {
        got = await one(f);
      } on Object {
        // The caller logged it; a field without choices is only that.
        got = OcrOptions.failed;
      }
      if (!isOver) out[f.name] = got;
    }
  }

  final all = Future.wait([
    for (var i = 0; i < min(atOnce, lists.length); i++) worker(),
  ]);
  final done = Completer<void>();
  final timer = Timer(timeout, () {
    if (!done.isCompleted) done.complete();
  });
  unawaited(
    all.whenComplete(() {
      if (!done.isCompleted) done.complete();
    }),
  );
  await done.future;
  timer.cancel();
  isOver = true;
  for (final f in lists) {
    out.putIfAbsent(f.name, () => OcrOptions.failed);
  }
  return out;
}
