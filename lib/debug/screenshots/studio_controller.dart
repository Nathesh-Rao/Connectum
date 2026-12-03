import 'package:flutter/widgets.dart';
import 'package:get/get.dart';

import 'package:connectum/core/log/log.dart';
import 'studio_exporter.dart';
import 'studio_preset.dart';
import 'studio_registry.dart';
import 'studio_scene.dart';

/// State of the screenshot studio: which scene is open, the capture preset,
/// the toolbar toggles and the export. No repository, socket or database.
class StudioController extends GetxController {
  StudioController({String? initialSceneId}) : _initial = initialSceneId;

  final String? _initial;

  final preset = StudioPreset.iphone69.obs;
  final hasMockStatus = true.obs;
  final isClean = false.obs;
  final isExporting = false.obs;
  final sceneId = RxnString();
  final notice = RxnString();

  /// The frame that is captured (inside the preset's exact size).
  final frameKey = GlobalKey();

  List<StudioScene> get scenes => StudioRegistry.scenes;

  StudioScene? get scene => StudioRegistry.byId(sceneId.value);

  @override
  void onInit() {
    super.onInit();
    if (StudioRegistry.byId(_initial) != null) sceneId.value = _initial;
  }

  void open(String id) {
    if (StudioRegistry.byId(id) == null) return;
    sceneId.value = id;
    isClean.value = false;
  }

  void close() {
    sceneId.value = null;
    isClean.value = false;
  }

  /// The next scene of the same section (Chat, Notifications, Inbox, Smart
  /// View); after the last one it goes back to the first of that section.
  void next() {
    final current = scene;
    if (current == null) return;
    final section = [
      for (final s in scenes)
        if (s.group == current.group) s,
    ];
    final i = section.indexWhere((s) => s.id == current.id);
    sceneId.value = section[(i + 1) % section.length].id;
  }

  void toggleClean() => isClean.toggle();

  /// Captures the open scene at the preset's pixel ratio (the screen's own
  /// for "Device size"), saves it in the temp folder and opens the share
  /// sheet. Never throws: a failure becomes [notice].
  Future<void> export({required double deviceRatio}) async {
    final current = scene;
    if (current == null || isExporting.value) return;
    isExporting.value = true;
    notice.value = null;
    try {
      final p = preset.value;
      final bytes = await StudioExporter.capturePng(
        frameKey,
        p.isDeviceSize ? deviceRatio : p.pixelRatio,
      );
      final file = await StudioExporter.saveTemp(
        bytes,
        StudioExporter.fileName(current.id, p.id),
      );
      await StudioExporter.share(file);
    } on Object catch (e, st) {
      AppLog.e('studio', e, st);
      notice.value = 'Export failed. Try again.';
    } finally {
      isExporting.value = false;
    }
  }
}
