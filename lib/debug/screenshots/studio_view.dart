import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'studio_controller.dart';
import 'studio_marker.dart';
import 'studio_scene.dart';
import 'widgets/studio_frame.dart';
import 'widgets/studio_toolbar.dart';

/// `/debug/screenshots`: the list of scenes, and a scene frozen in an
/// exact-size frame with a floating toolbar. Debug only.
class StudioView extends GetView<StudioController> {
  const StudioView({super.key});

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Semantics(
      identifier: kScreenshotStudioMarker,
      child: Obx(() {
        final scene = c.scene;
        return scene == null
            ? _Gallery(controller: c)
            : _Stage(controller: c, scene: scene);
      }),
    );
  }
}

class _Gallery extends StatelessWidget {
  const _Gallery({required this.controller});

  final StudioController controller;

  @override
  Widget build(BuildContext context) {
    final groups = <String, List<StudioScene>>{};
    for (final s in controller.scenes) {
      groups.putIfAbsent(s.group, () => []).add(s);
    }
    return AppScaffold(
      isScrollable: false,
      body: ListView(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
        children: [
          const Text('Screenshot Studio', style: AppText.title),
          const SizedBox(height: AppSpacing.xxs),
          const Text(
            'Real widgets on fake data. Debug builds only. Open a scene, pick a size, then Export PNG.',
            style: AppText.caption,
          ),
          for (final e in groups.entries) ...[
            const SizedBox(height: AppSpacing.lg),
            Text(e.key, style: AppText.label),
            const SizedBox(height: AppSpacing.xs),
            for (final s in e.value)
              _SceneRow(scene: s, onTap: () => controller.open(s.id)),
          ],
        ],
      ),
    );
  }
}

class _SceneRow extends StatelessWidget {
  const _SceneRow({required this.scene, required this.onTap});

  final StudioScene scene;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => InkWell(
    onTap: onTap,
    borderRadius: AppRadius.controlAll,
    child: Container(
      constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget + 8),
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: AppColors.line)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(scene.title, style: AppText.bodyStrong),
                Text(scene.id, style: AppText.caption),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.rowChevron),
        ],
      ),
    ),
  );
}

class _Stage extends StatelessWidget {
  const _Stage({required this.controller, required this.scene});

  final StudioController controller;
  final StudioScene scene;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    final media = MediaQuery.of(context);
    return Scaffold(
      backgroundColor: AppColors.fill,
      body: SafeArea(
        child: Column(
          children: [
            Expanded(
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onLongPress: c.toggleClean,
                child: LayoutBuilder(
                  builder: (context, box) => Obx(() {
                    final p = c.preset.value;
                    final frame = StudioFrame(
                      frameKey: c.frameKey,
                      size: p.isDeviceSize ? box.biggest : p.size,
                      pixelRatio: p.isDeviceSize
                          ? media.devicePixelRatio
                          : p.pixelRatio,
                      insets: p.isDeviceSize ? media.padding : p.insets,
                      hasMockStatus: c.hasMockStatus.value,
                      child: Builder(builder: scene.builder),
                    );
                    return Center(
                      child: p.isDeviceSize
                          ? frame
                          : FittedBox(fit: BoxFit.contain, child: frame),
                    );
                  }),
                ),
              ),
            ),
            Obx(
              () => c.isClean.value
                  ? const SizedBox.shrink()
                  : Padding(
                      padding: const EdgeInsets.all(AppSpacing.xs),
                      child: StudioToolbar(
                        controller: c,
                        deviceRatio: media.devicePixelRatio,
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}
