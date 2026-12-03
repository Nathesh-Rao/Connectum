import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'models/photo_edit_tool.dart';
import 'photo_edit_controller.dart';
import 'photo_edit_style.dart';
import 'widgets/crop_frame_handles.dart';

/// "Edit photo": a staged photo on a soft neutral stage with a top bar
/// (Cancel, title, Done), the tool's own controls, and a toolbar of tools.
class PhotoEditView extends GetView<PhotoEditController> {
  const PhotoEditView({super.key});

  static const discardTitle = 'Discard your edits?';
  static const discardMessage = 'The changes you made to this photo are lost.';

  Future<void> _cancel(BuildContext context) async {
    final c = controller;
    if (c.isRendering.value) return;
    final ok = await AppDiscardGuard.confirmLeave(
      context,
      isDirty: c.isDirty.value,
      title: discardTitle,
      message: discardMessage,
      discardLabel: 'Discard',
      keepLabel: 'Keep editing',
    );
    if (ok) c.cancel();
  }

  @override
  Widget build(BuildContext context) {
    final c = controller;
    c.isReducedMotion = MediaQuery.disableAnimationsOf(context);
    return AppDiscardGuard(
      isDirty: c.isDirty,
      title: discardTitle,
      message: discardMessage,
      discardLabel: 'Discard',
      keepLabel: 'Keep editing',
      child: AppScaffold(
        isScrollable: false,
        padding: EdgeInsets.zero,
        body: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: PhotoEditStyle.maxTextScale,
              child: _TopBar(controller: c, onCancel: () => _cancel(context)),
            ),
            Expanded(
              child: _Stage(controller: c, onCancel: c.cancel),
            ),
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: PhotoEditStyle.maxTextScale,
              child: Obx(() {
                return switch (c.tool.value) {
                  PhotoEditTool.crop => _CropPanel(controller: c),
                };
              }),
            ),
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: PhotoEditStyle.maxTextScale,
              child: _Toolbar(controller: c),
            ),
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const _TopBar({required this.controller, required this.onCancel});

  final PhotoEditController controller;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.symmetric(
      horizontal: AppSpacing.sm,
      vertical: AppSpacing.xs,
    ),
    child: Row(
      children: [
        AppButton.text(
          label: 'Cancel',
          tone: AppTextButtonTone.ink,
          onPressed: onCancel,
        ),
        const Expanded(
          child: Text(
            'Edit photo',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: AppText.subtitle,
          ),
        ),
        Obx(
          () => AppButton.primary(
            label: 'Done',
            isCompact: true,
            isCentered: true,
            isLoading: controller.isRendering.value,
            onPressed: controller.crop.value == null || controller.isBusy
                ? null
                : controller.done,
          ),
        ),
      ],
    ),
  );
}

class _Stage extends StatelessWidget {
  const _Stage({required this.controller, required this.onCancel});

  final PhotoEditController controller;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return ColoredBox(
      color: PhotoEditStyle.stageColor,
      child: Obx(() {
        if (c.hasLoadFailed.value && c.photo.value == null) {
          return _LoadFailed(onRetry: c.load, onCancel: onCancel);
        }
        final photo = c.photo.value;
        final crop = c.crop.value;
        if (photo == null || crop == null) {
          return const Center(
            child: AppSpinner(size: AppSpinnerSize.lg, isStandalone: true),
          );
        }
        return LayoutBuilder(
          builder: (context, box) {
            final size = box.biggest;
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (!c.isClosed) c.layout(size);
            });
            return Stack(
              fit: StackFit.expand,
              children: [
                IgnorePointer(
                  ignoring: c.isBusy,
                  child: GestureCropView(
                    controller: crop,
                    image: photo.image,
                    scrimColor: AppColors.white.withValues(
                      alpha: PhotoEditStyle.scrimAlpha,
                    ),
                    lineColor: PhotoEditStyle.lineColor,
                    semanticLabel:
                        'Photo crop area. Drag to move the photo, pinch to '
                        'zoom, twist to rotate. Zoom and move are also '
                        'available as actions. The handles resize the frame; '
                        'the buttons below set its shape, turn the photo and '
                        'reset it.',
                  ),
                ),
                CropFrameHandles(controller: c),
                Obx(
                  () => c.isRendering.value
                      ? const _Rendering()
                      : const SizedBox.shrink(),
                ),
              ],
            );
          },
        );
      }),
    );
  }
}

class _Rendering extends StatelessWidget {
  const _Rendering();

  @override
  Widget build(BuildContext context) => Semantics(
    liveRegion: true,
    label: 'Preparing your photo',
    child: ColoredBox(
      color: AppColors.white.withValues(alpha: PhotoEditStyle.scrimAlpha),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const AppSpinner(size: AppSpinnerSize.lg, isStandalone: true),
            const SizedBox(height: AppSpacing.xs),
            Text(
              'Preparing your photo…',
              style: AppText.readableStrong.copyWith(color: AppColors.ink),
            ),
          ],
        ),
      ),
    ),
  );
}

class _CropPanel extends StatelessWidget {
  const _CropPanel({required this.controller});

  final PhotoEditController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const SizedBox(height: AppSpacing.xs),
        SizedBox(
          height: AppSpacing.chipHeight,
          child: Obx(() {
            final selected = c.preset.value;
            final isEnabled = !c.isBusy && c.crop.value != null;
            return ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
              itemCount: CropPreset.values.length,
              separatorBuilder: (_, _) => const SizedBox(width: AppSpacing.xs),
              itemBuilder: (context, i) {
                final preset = CropPreset.values[i];
                return _PresetChip(
                  preset: preset,
                  isSelected: selected == preset,
                  isEnabled: isEnabled,
                  onTap: () => c.selectPreset(preset),
                );
              },
            );
          }),
        ),
        Obx(() {
          final isReady = c.crop.value != null && !c.isBusy;
          return Row(
            children: [
              Expanded(
                child: _ActionButton(
                  icon: Icons.rotate_90_degrees_ccw_outlined,
                  label: 'Rotate left',
                  onPressed: isReady ? () => c.rotate(-1) : null,
                ),
              ),
              Expanded(
                child: _ActionButton(
                  icon: Icons.rotate_90_degrees_cw_outlined,
                  label: 'Rotate right',
                  onPressed: isReady ? () => c.rotate(1) : null,
                ),
              ),
              Expanded(
                child: _ActionButton(
                  icon: Icons.restart_alt,
                  label: 'Reset',
                  onPressed:
                      isReady && (c.isDirty.value || !c.preset.value.isFree)
                      ? c.reset
                      : null,
                ),
              ),
            ],
          );
        }),
      ],
    );
  }
}

class _PresetChip extends StatelessWidget {
  const _PresetChip({
    required this.preset,
    required this.isSelected,
    required this.isEnabled,
    required this.onTap,
  });

  final CropPreset preset;
  final bool isSelected;
  final bool isEnabled;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: isSelected,
    enabled: isEnabled,
    label: preset.label,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: isEnabled ? onTap : null,
      child: AnimatedContainer(
        duration: AppDurations.fast,
        curve: AppCurves.out,
        alignment: Alignment.center,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
        decoration: BoxDecoration(
          color: isSelected ? AppColors.primaryTint : AppColors.white,
          borderRadius: AppRadius.pillAll,
          border: Border.all(
            color: isSelected ? AppColors.primary : AppColors.inputBorder,
          ),
        ),
        child: Text(
          preset.label,
          maxLines: 1,
          style: AppText.readableStrong.copyWith(
            color: isSelected ? AppColors.primaryStrong : AppColors.ink,
          ),
        ),
      ),
    ),
  );
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final color = onPressed == null ? AppColors.disabledInk : AppColors.ink;
    return Semantics(
      button: true,
      enabled: onPressed != null,
      label: label,
      excludeSemantics: true,
      onTap: onPressed,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onPressed,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox.square(
                  dimension: AppSpacing.xl + AppSpacing.xs,
                  child: Icon(icon, color: color),
                ),
                Text(
                  label,
                  maxLines: 2,
                  textAlign: TextAlign.center,
                  style: AppText.caption.copyWith(color: color),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The tools along the bottom, the selected one highlighted. Built from the
/// controller's list, so a tool added there shows up here.
class _Toolbar extends StatelessWidget {
  const _Toolbar({required this.controller});

  final PhotoEditController controller;

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: const BoxDecoration(
      color: AppColors.white,
      border: Border(top: BorderSide(color: AppColors.line)),
    ),
    child: Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: AppSpacing.xs,
      ),
      child: Obx(
        () => Row(
          children: [
            for (final t in controller.tools)
              Expanded(
                child: _ToolTab(
                  tool: t,
                  isSelected: controller.tool.value == t,
                  onTap: () => controller.selectTool(t),
                ),
              ),
          ],
        ),
      ),
    ),
  );
}

class _ToolTab extends StatelessWidget {
  const _ToolTab({
    required this.tool,
    required this.isSelected,
    required this.onTap,
  });

  final PhotoEditTool tool;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final color = isSelected ? AppColors.primaryStrong : AppColors.muted;
    return Semantics(
      button: true,
      selected: isSelected,
      label: tool.label,
      excludeSemantics: true,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSpacing.minTapTarget),
          child: AnimatedContainer(
            duration: AppDurations.fast,
            curve: AppCurves.out,
            padding: const EdgeInsets.symmetric(vertical: AppSpacing.xxs),
            decoration: BoxDecoration(
              color: isSelected ? AppColors.primaryTint : Colors.transparent,
              borderRadius: AppRadius.mdAll,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(tool.icon, color: color),
                Text(
                  tool.label,
                  maxLines: 1,
                  style: AppText.caption.copyWith(
                    color: color,
                    fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.onRetry, required this.onCancel});

  final VoidCallback onRetry;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.all(AppSpacing.page),
    child: Column(
      mainAxisAlignment: MainAxisAlignment.center,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          "This photo couldn't be opened.",
          textAlign: TextAlign.center,
          style: AppText.body.copyWith(color: AppColors.muted),
        ),
        const SizedBox(height: AppSpacing.lg),
        AppButton.secondary(label: 'Try again', onPressed: onRetry),
        const SizedBox(height: AppSpacing.xs),
        AppButton.text(
          label: 'Cancel',
          tone: AppTextButtonTone.ink,
          onPressed: onCancel,
        ),
      ],
    ),
  );
}
