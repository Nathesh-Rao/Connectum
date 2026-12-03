import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import 'profile_photo_crop_controller.dart';

class ProfilePhotoCropView extends GetView<ProfilePhotoCropController> {
  const ProfilePhotoCropView({super.key});

  /// Large text grows the title, hint and tool labels only this far, so the
  /// stage keeps the room it needs to be worked with a thumb.
  static const _maxTextScale = 1.2;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return AppScaffold(
      isScrollable: false,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const SizedBox(height: AppSpacing.lg),
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: _maxTextScale,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Adjust your photo',
                    maxLines: 2,
                    style: AppText.heading,
                  ),
                  const SizedBox(height: AppSpacing.xxs),
                  Obx(
                    () => AnimatedOpacity(
                      opacity: c.hasInteracted.value ? 0 : 1,
                      duration: AppDurations.base,
                      child: Text(
                        'Drag to move. Pinch to zoom. Twist to rotate.',
                        style: AppText.readable.copyWith(
                          color: AppColors.muted,
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: AppSpacing.md),
            Expanded(
              child: Obx(() {
                if (c.hasLoadFailed.value && c.photo.value == null) {
                  return _LoadFailed(onRetry: c.load, onCancel: c.cancel);
                }
                return _Stage(controller: c);
              }),
            ),
            const SizedBox(height: AppSpacing.sm),
            MediaQuery.withClampedTextScaling(
              maxScaleFactor: _maxTextScale,
              child: _Tools(controller: c),
            ),
            const SizedBox(height: AppSpacing.sm),
            _Actions(controller: c),
            const SizedBox(height: AppSpacing.md),
          ],
        ),
      ),
    );
  }
}

class _Stage extends StatelessWidget {
  const _Stage({required this.controller});

  final ProfilePhotoCropController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return ClipRRect(
      borderRadius: AppRadius.cardAll,
      child: ColoredBox(
        color: AppColors.ink,
        child: Obx(() {
          final photo = c.photo.value;
          final crop = c.crop.value;
          if (photo == null || crop == null) {
            return const Center(
              child: AppSpinner(
                size: AppSpinnerSize.lg,
                color: AppColors.white,
                isStandalone: true,
              ),
            );
          }
          return IgnorePointer(
            ignoring: c.isRendering.value,
            child: GestureCropView(
              controller: crop,
              image: photo.image,
              semanticLabel:
                  'Photo crop area. Drag to move, pinch to zoom, twist to '
                  'rotate. Zoom and move are also available as actions. The '
                  'buttons below turn the photo and reset it.',
            ),
          );
        }),
      ),
    );
  }
}

class _Tools extends StatelessWidget {
  const _Tools({required this.controller});

  final ProfilePhotoCropController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Obx(() {
      final isReady = c.crop.value != null && !c.isRendering.value;
      return Row(
        children: [
          Expanded(
            child: _ToolButton(
              icon: Icons.rotate_90_degrees_ccw_outlined,
              label: 'Rotate left',
              onPressed: isReady ? () => c.rotate(-1) : null,
            ),
          ),
          Expanded(
            child: _ToolButton(
              icon: Icons.rotate_90_degrees_cw_outlined,
              label: 'Rotate right',
              onPressed: isReady ? () => c.rotate(1) : null,
            ),
          ),
          Expanded(
            child: _ToolButton(
              icon: Icons.restart_alt,
              label: 'Reset',
              onPressed: isReady && c.canReset.value ? c.reset : null,
            ),
          ),
        ],
      );
    });
  }
}

class _ToolButton extends StatelessWidget {
  const _ToolButton({
    required this.icon,
    required this.label,
    required this.onPressed,
  });

  final IconData icon;
  final String label;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    final color = onPressed == null ? AppColors.muted : AppColors.ink;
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
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              SizedBox.square(
                dimension: AppSpacing.minTapTarget,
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
    );
  }
}

class _Actions extends StatelessWidget {
  const _Actions({required this.controller});

  final ProfilePhotoCropController controller;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Row(
      children: [
        Expanded(
          child: AppButton.secondary(label: 'Cancel', onPressed: c.cancel),
        ),
        const SizedBox(width: AppSpacing.xs),
        Expanded(
          child: Obx(
            () => AppButton.primary(
              label: 'Done',
              isCentered: true,
              isLoading: c.isRendering.value,
              onPressed: c.crop.value == null ? null : c.done,
            ),
          ),
        ),
      ],
    );
  }
}

class _LoadFailed extends StatelessWidget {
  const _LoadFailed({required this.onRetry, required this.onCancel});

  final VoidCallback onRetry;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Column(
    mainAxisAlignment: MainAxisAlignment.center,
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Text(
        "This photo couldn't be opened. Try another one.",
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
  );
}
