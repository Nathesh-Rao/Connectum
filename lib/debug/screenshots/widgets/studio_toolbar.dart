import 'package:flutter/material.dart';
import 'package:get/get.dart';

import 'package:connectum/core/theme/theme.dart';
import 'package:connectum/core/widgets/widgets.dart';
import '../studio_controller.dart';
import '../studio_preset.dart';

/// The floating toolbar of the studio: preset, mock status bar, export, next
/// scene, clean. It sits outside the captured frame.
class StudioToolbar extends StatelessWidget {
  const StudioToolbar({
    super.key,
    required this.controller,
    required this.deviceRatio,
  });

  final StudioController controller;
  final double deviceRatio;

  @override
  Widget build(BuildContext context) {
    final c = controller;
    return Material(
      color: AppColors.surface,
      elevation: 6,
      shadowColor: AppColors.scrim,
      borderRadius: AppRadius.cardAll,
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.xs),
        child: Obx(
          () => Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xxs,
                children: [
                  for (final p in StudioPreset.all)
                    _Choice(
                      label: p.label,
                      isOn: c.preset.value.id == p.id,
                      onTap: () => c.preset.value = p,
                    ),
                ],
              ),
              Padding(
                padding: const EdgeInsets.only(top: AppSpacing.xxs),
                child: Text(
                  c.notice.value ?? c.preset.value.detail,
                  style: c.notice.value == null
                      ? AppText.caption
                      : AppText.error,
                ),
              ),
              Wrap(
                spacing: AppSpacing.xs,
                runSpacing: AppSpacing.xxs,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  _Choice(
                    label: 'Mock status bar',
                    isOn: c.hasMockStatus.value,
                    onTap: () => c.hasMockStatus.toggle(),
                  ),
                  _Choice(label: 'Clean', isOn: false, onTap: c.toggleClean),
                  AppButton.text(
                    label: c.isExporting.value ? 'Exporting...' : 'Export PNG',
                    tone: AppTextButtonTone.accent,
                    isLoading: c.isExporting.value,
                    onPressed: () => c.export(deviceRatio: deviceRatio),
                  ),
                  AppButton.text(label: 'Next scene', onPressed: c.next),
                  AppButton.text(label: 'All scenes', onPressed: c.close),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Choice extends StatelessWidget {
  const _Choice({required this.label, required this.isOn, required this.onTap});

  final String label;
  final bool isOn;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Semantics(
    button: true,
    selected: isOn,
    label: label,
    excludeSemantics: true,
    child: GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        constraints: const BoxConstraints(
          minHeight: AppSpacing.minTapTarget - 8,
        ),
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: isOn ? AppColors.primaryTint : AppColors.cardChip,
          borderRadius: AppRadius.controlAll,
          border: Border.all(
            color: isOn ? AppColors.primaryBorder : AppColors.line,
          ),
        ),
        child: Text(
          label,
          style: AppText.label.copyWith(
            color: isOn ? AppColors.primaryStrong : AppColors.ink,
          ),
        ),
      ),
    ),
  );
}
