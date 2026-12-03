import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'package:connectum/data/models/models.dart';
import 'debug_form_json_controller.dart';

/// Debug only (see "Before release" in CLAUDE.md): the cached form
/// definitions, each to copy or share as JSON.
class DebugFormJsonView extends GetView<DebugFormJsonController> {
  const DebugFormJsonView({super.key});

  @override
  Widget build(BuildContext context) => AppScaffold(
    body: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: AppSpacing.xl),
        const Text('Form definitions', style: AppText.display),
        const SizedBox(height: AppSpacing.xs),
        const Text(
          'The forms kept on this phone. Definitions only: no answers, no '
          'tokens; people and organisation lists are replaced.',
          style: AppText.readable,
        ),
        const SizedBox(height: AppSpacing.md),
        Obx(() {
          final forms = controller.forms;
          if (forms.isEmpty) {
            return const Text(
              'None yet. Open a form once while online, then come back.',
              style: AppText.readable,
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final f in forms) _row(f)],
          );
        }),
        const SizedBox(height: AppSpacing.xl),
        Row(
          children: [
            const Expanded(
              child: Text('Last socket frames', style: AppText.bodyStrong),
            ),
            AppCircleIconButton(
              icon: Icons.refresh,
              label: 'Read the frames again',
              onPressed: controller.reloadCaptured,
            ),
          ],
        ),
        const Text(
          'The last request and reply of each action and push, with every '
          'value replaced by its type.',
          style: AppText.readable,
        ),
        const SizedBox(height: AppSpacing.xs),
        Obx(() {
          final names = controller.captured;
          if (names.isEmpty) {
            return const Text(
              'Nothing yet. Use the app, then come back.',
              style: AppText.readable,
            );
          }
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [for (final n in names) _frameRow(n)],
          );
        }),
      ],
    ),
  );

  Widget _frameRow(String name) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: Row(
      children: [
        Expanded(child: Text(name, style: AppText.readable)),
        AppCircleIconButton(
          icon: Icons.copy_outlined,
          label: 'Copy the frames of $name',
          onPressed: () => controller.copyFrames(name),
        ),
      ],
    ),
  );

  Widget _row(FormDefinition f) => Padding(
    padding: const EdgeInsets.only(bottom: AppSpacing.xs),
    child: Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                f.caption.isEmpty ? f.name : f.caption,
                style: AppText.bodyStrong,
              ),
              Text(
                '${f.name} · ${f.scope} · ${f.fields.length} fields',
                style: AppText.caption,
              ),
            ],
          ),
        ),
        AppCircleIconButton(
          icon: Icons.copy_outlined,
          label: 'Copy ${f.name} as JSON',
          onPressed: () => controller.copy(f),
        ),
        AppCircleIconButton(
          icon: Icons.ios_share,
          label: 'Share ${f.name} as JSON',
          onPressed: () => controller.share(f),
        ),
      ],
    ),
  );
}
