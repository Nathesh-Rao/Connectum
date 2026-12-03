import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';

import 'package:connectum/core/log/log.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'package:connectum/data/repositories/repositories.dart';
import 'package:connectum/data/socket/socket.dart';
import 'form_definition_export.dart';

/// The form definitions this phone holds, to copy or share as JSON. Nothing
/// of it is written to a log.
class DebugFormJsonController extends GetxController {
  DebugFormJsonController(this._submissions);

  final SubmissionRepository _submissions;

  /// The actions and pushes seen since the app started, by name.
  final captured = <String>[].obs;

  @override
  void onInit() {
    super.onInit();
    reloadCaptured();
  }

  void reloadCaptured() =>
      captured.assignAll(FrameCapture.frames.keys.toList()..sort());

  /// The last request and reply of [name], values already masked.
  Future<void> copyFrames(String name) async {
    final frames = FrameCapture.frames[name];
    if (frames == null) return;
    try {
      await Clipboard.setData(ClipboardData(text: frames.text));
      AppNotices.info('Frames copied.');
    } catch (e, st) {
      AppLog.e('debug_form_json', e.runtimeType, st, 'copy frames');
      AppNotices.warning("Couldn't copy the frames.");
    }
  }

  /// The full definitions (captions-only copies are not `tstruct.get`
  /// replies), by caption.
  List<FormDefinition> get forms => [
    for (final d in _submissions.definitions.values)
      if (d.isFull) d,
  ]..sort((a, b) => a.caption.toLowerCase().compareTo(b.caption.toLowerCase()));

  Future<void> copy(FormDefinition def) async {
    try {
      await Clipboard.setData(
        ClipboardData(text: FormDefinitionExport.json(def)),
      );
      AppNotices.info('Definition copied.');
    } catch (e, st) {
      AppLog.e('debug_form_json', e.runtimeType, st, 'copy');
      AppNotices.warning("Couldn't copy the definition.");
    }
  }

  Future<void> share(FormDefinition def) async {
    try {
      await SharePlus.instance.share(
        ShareParams(
          text: FormDefinitionExport.json(def),
          subject: '${def.name}.json',
        ),
      );
    } catch (e, st) {
      AppLog.e('debug_form_json', e.runtimeType, st, 'share');
      AppNotices.warning("Couldn't share the definition.");
    }
  }
}
